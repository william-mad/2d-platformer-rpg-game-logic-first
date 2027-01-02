shader_type canvas_item;

// Pixel-snapped anchored soft-tissue / blob deformation shader.
// Godot 4.6 GL Compatibility & headless compiler safe (no hint_screen_texture,
// no built-in TEXTURE passed as sampler2D function parameters).
//
// Features:
// - At 1.0x rest, reproduces the authored pixel-art sprite 1:1.
// - On expansion, shrink, or strong pulls/impacts, smoothly morphs into a two-segment
//   analytic uneven-capsule balloon silhouette (locked top/back base -> main belly ->
//   smoothly tapered rounded tip):
//   * The anchored upper/back base stays strictly fixed and un-squashed even at 2.5x
//     super-squish so it never detaches from the collarbone or torso wall.
//   * Round at rest; under big pulls / high squishiness, roundness smoothly breaks into
//     a tapered, rounded teardrop point (never a sharp corner or edge).
//   * On Front (modes 2 & 3), the center divider bends smoothly with both lobes' motion
//     and releases cleanly into a rounded inner contour when lobes pull apart or vertically offset.
// - Preserves constant 1-pixel dark outlines across all size_scale values (0.5x-2.0x)
//   while keeping torso-merge seams soft and alignment shading clean.

uniform vec2 offset_px = vec2(0.0, 0.0);
uniform vec2 squash_stretch = vec2(1.0, 1.0);
uniform float size_scale : hint_range(0.35, 2.5) = 1.0;
uniform float squishiness : hint_range(0.0, 2.5) = 1.0;
uniform float pull_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec2 partner_offset_px = vec2(0.0, 0.0);
uniform vec2 anchor_uv = vec2(0.270833, 0.270833);
uniform vec2 bend_shear_px = vec2(0.0, 0.0);
uniform float horizontal_shear_px = 0.0;
uniform vec2 shade_shift_px = vec2(0.0, 0.0);

uniform float anchor_pin_radius_px : hint_range(0.0, 12.0) = 1.5;
uniform float free_span_px : hint_range(1.0, 64.0) = 12.0;
uniform bool top_edge_pin = false;
uniform bool back_edge_pin = false;
uniform bool snap_to_pixels = true;
uniform bool preserve_1px_outline = true;
// 0 = Legacy texture warp, 1 = Side, 2 = FrontLeft, 3 = FrontRight, 4 = 3/4 Near, 5 = 3/4 Far, 6 = Clothed Side
uniform int balloon_shape_mode = 0;

uniform float shade_shift_strength : hint_range(0.0, 1.0) = 0.0;
uniform float outline_luma_threshold : hint_range(0.0, 0.5) = 0.24;

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hit_flash_color : source_color = vec4(1.0, 0.94, 0.86, 1.0);

varying vec4 v_canvas_tint;


void vertex() {
	v_canvas_tint = COLOR;
}


float calc_luma(vec3 rgb) {
	return dot(rgb, vec3(0.299, 0.587, 0.114));
}


bool is_dark_outline(vec4 col) {
	return col.a >= 0.5 && calc_luma(col.rgb) < outline_luma_threshold;
}


bool is_tan_shadow_color(vec3 rgb) {
	return rgb.r < 0.91 && (rgb.g > rgb.b + 0.12) && calc_luma(rgb) >= outline_luma_threshold;
}


// Smooth polynomial min/max (C1 continuous, never creates sharp edges or corners).
float smin_poly(float a, float b, float k) {
	if (k <= 0.0001) {
		return min(a, b);
	}
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}


float smax_poly(float a, float b, float k) {
	return -smin_poly(-a, -b, k);
}


// Exact 2D uneven capsule SDF: smooth geometric convex hull of circle (pa, r1)
// and circle (pb, r2) joined by seamless straight-to-curved tangents.
float sd_uneven_capsule(vec2 p, vec2 pa, vec2 pb, float r1, float r2) {
	vec2 ba = pb - pa;
	float h = dot(ba, ba);
	if (h < 0.0001) {
		return length(p - pa) - max(r1, r2);
	}
	float l = sqrt(h);
	if (r2 >= r1 + l) {
		return length(p - pb) - r2;
	}
	if (r1 >= r2 + l) {
		return length(p - pa) - r1;
	}
	vec2 e = ba / l;
	vec2 d = p - pa;
	vec2 q = vec2(abs(d.x * e.y - d.y * e.x), d.x * e.x + d.y * e.y);
	float b = clamp((r1 - r2) / l, -0.98, 0.98);
	float a = sqrt(max(1.0 - b * b, 0.0001));
	float k = dot(q, vec2(-b, a));
	if (k < 0.0) {
		return length(q) - r1;
	}
	if (k > a * l) {
		return length(q - vec2(0.0, l)) - r2;
	}
	return dot(q, vec2(a, b)) - r1;
}


// Computes base (pa_s, ra_s), resting ball (pb_rest, rb_rest), deformed bulk ball
// (pb_bulk, rb_bulk), and smoothly tapered pull/whip tip (pc_tip, rc_tip).
// Note: (pa_s, ra_s) is strictly constant with respect to bounce/pull/squish so the
// upper/back attachment edge stays permanently connected to the torso.
void get_balloon_geometry(
	int mode,
	float safe_size,
	vec2 bounce_disp,
	vec2 safe_scale,
	out vec2 pa_0,
	out vec2 pb_0,
	out float ra_0,
	out float rb_0,
	out vec2 pa_s,
	out vec2 pb_rest,
	out float ra_s,
	out float rb_rest,
	out vec2 pb_bulk,
	out float rb_bulk,
	out vec2 pc_tip,
	out float rc_tip
) {
	float g = safe_size - 1.0;
	float g_pos = max(g, 0.0);
	float g_neg = min(g, 0.0);

	if (mode == 1) {
		// Side profile: solid collarbone + upper chest-wall base (pa_s, ra_s) locked at torso wall.
		pa_0 = vec2(0.0, 1.5);
		ra_0 = 1.5;
		pb_0 = vec2(4.0, 12.0);
		rb_0 = 6.0;

		pa_s = pa_0;
		ra_s = max(ra_0 * (1.0 + g_neg * 0.35), 0.9);
		rb_rest = max(rb_0 * (1.0 + g_pos * 1.08 + g_neg * 0.92), 2.5);
		pb_rest = vec2(
			pb_0.x * (1.0 + g_pos * 1.05 + g_neg * 0.85),
			pb_0.y * (1.0 + g_pos * 0.88 + g_neg * 0.82)
		);
	} else if (mode == 2 || mode == 3) {
		// Front Left (-1) / Front Right (+1): narrow collarbone base stays inside shoulder width.
		float s_dir = (mode == 2) ? -1.0 : 1.0;
		pa_0 = vec2(s_dir * 5.0, 2.5);
		ra_0 = 4.0;
		pb_0 = vec2(s_dir * 6.4, 9.6);
		rb_0 = 6.4;

		pa_s = vec2(s_dir * (5.0 + g_pos * 0.75 + g_neg * 1.6), 2.5 + g_neg * 0.4);
		ra_s = max(ra_0 * (1.0 + g_pos * 0.14 + g_neg * 0.65), 1.8);
		rb_rest = max(rb_0 * (1.0 + g_pos * 0.92 + g_neg * 0.88), 2.8);
		float ball_cx = rb_rest - 0.65 * g_pos;
		pb_rest = vec2(
			s_dir * ball_cx,
			pb_0.y * (1.0 + g_pos * 1.08 + g_neg * 0.80)
		);
	} else if (mode == 4) {
		// 3/4 Near: slim teardrop top locked to 3/4 chest wall.
		pa_0 = vec2(1.0, 0.8);
		ra_0 = 2.6;
		pb_0 = vec2(1.6, 10.0);
		rb_0 = 6.2;

		pa_s = pa_0;
		ra_s = max(ra_0 * (1.0 + g_pos * 0.18 + g_neg * 0.60), 1.4);
		rb_rest = max(rb_0 * (1.0 + g_pos * 0.94 + g_neg * 0.88), 2.8);
		pb_rest = vec2(
			pb_0.x + g_pos * 0.8 + g_neg * 0.6,
			pb_0.y * (1.0 + g_pos * 1.06 + g_neg * 0.82)
		);
	} else if (mode == 6) {
		// Clothed Side: anchored at top dress neckline (1.0, 0.5) AND lower dress waist (0.0, 20.0),
		// covering the exact same underlying soft-body mass with +0.5px fabric allowance.
		pa_0 = vec2(1.0, 0.8);
		ra_0 = 1.0;
		pb_0 = vec2(3.8, 12.2);
		rb_0 = 6.3;

		pa_s = pa_0;
		ra_s = max(ra_0 * (1.0 + g_neg * 0.30), 0.75);
		rb_rest = max(rb_0 * (1.0 + g_pos * 1.08 + g_neg * 0.90), 2.8);
		pb_rest = vec2(
			pb_0.x * (1.0 + g_pos * 1.05 + g_neg * 0.85),
			pb_0.y * (1.0 + g_pos * 0.88 + g_neg * 0.82)
		);
	} else {
		// 3/4 Far (mode 5): upper-back attachment locked behind Near.
		pa_0 = vec2(0.0, 1.2);
		ra_0 = 2.6;
		pb_0 = vec2(2.8, 10.0);
		rb_0 = 6.0;

		pa_s = pa_0;
		ra_s = max(ra_0 * (1.0 + g_pos * 0.18 + g_neg * 0.60), 1.4);
		rb_rest = max(rb_0 * (1.0 + g_pos * 0.94 + g_neg * 0.88), 2.7);
		pb_rest = vec2(
			pb_0.x + g_pos * 2.8 + g_neg * 1.2,
			pb_0.y * (1.0 + g_pos * 1.06 + g_neg * 0.82)
		);
	}

	// Break roundness smoothly into a tapered, rounded teardrop point under big pulls
	// (especially at high squishiness), while staying plump & round at rest/mild hits.
	float disp_len = length(bounce_disp);
	float sq_norm = clamp(squishiness, 0.25, 2.5);
	float pull_drive = clamp((disp_len - 1.0) / max(rb_rest * 0.65, 2.5), 0.0, 1.0);
	// Strongest pointing when actively pulled or on high-squishiness heavy stretch; never sharp (rc_tip >= 2.2px).
	float pointiness = clamp(
		pull_drive * (0.20 + 0.50 * pull_factor) * (0.55 + 0.35 * sq_norm),
		0.0,
		0.88
	);

	// Keep bulk anchored closer to the torso while the tapered smooth tip reaches outward along bounce_disp.
	float bulk_follow = mix(0.92, 0.38, pointiness);
	float tip_reach = mix(0.92, 1.28, pointiness);
	pb_bulk = pb_rest + bounce_disp * bulk_follow;
	pc_tip = pb_rest + bounce_disp * tip_reach;

	// Conserve visual volume smoothly as mass stretches into the tapered rounded point:
	// main belly slims slightly and tip radius tapers down while staying strictly rounded (never an edge).
	rb_bulk = max(rb_rest * (1.0 - 0.20 * pointiness), 2.2);
	float min_tip_r = max(rb_rest * 0.32, 2.1);
	rc_tip = max(rb_rest * (1.0 - 0.66 * pointiness), min_tip_r);

	// On non-pull push impacts, apply gentle axis squash into bulk/tip displacement without touching pa_s.
	if (pull_factor < 0.5) {
		float push_w = 1.0 - pull_factor;
		float squash_x = (safe_scale.x - 1.0) * push_w;
		float squash_y = (safe_scale.y - 1.0) * push_w;
		rb_bulk = max(rb_bulk * (1.0 + squash_x * 0.22 - squash_y * 0.10), 2.2);
		rc_tip = max(rc_tip * (1.0 + squash_x * 0.22 - squash_y * 0.10), min_tip_r);
	}
}


// Computes the curved Front center divider X position and vertical contact relaxation
// so the middle divider bends organically with both lobes instead of staying a rigid vertical wall.
void eval_front_divider(
	int mode,
	vec2 rel_px,
	vec2 pb_rest,
	float rb_rest,
	vec2 my_off,
	vec2 other_off,
	out float div_x,
	out float div_relax,
	out float sep_gap
) {
	// Zero bend at the collarbone (y <= 1.5), smoothly curving down through the belly.
	float bend_t = smoothstep(1.5, max(pb_rest.y + rb_rest * 0.35, 6.0), rel_px.y);
	float mid_x = 0.5 * (my_off.x + other_off.x);
	// Curve gently toward the midpoint of both lobes' horizontal motion.
	div_x = mid_x * bend_t;
	// Positive sep_gap = lobes pulled apart; negative = pressed together.
	sep_gap = (mode == 2) ? (other_off.x - my_off.x) : (my_off.x - other_off.x);

	// Relax the divider cleanly below the partner lobe's bottom edge or when lobes pull far apart,
	// so pulling one lobe down/out lets its inner contour curve freely instead of getting guillotined.
	float partner_bottom_y = pb_rest.y + rb_rest + other_off.y;
	float vert_release = smoothstep(partner_bottom_y - 3.5, partner_bottom_y + 2.5, rel_px.y);
	float horiz_release = smoothstep(2.5, 6.5, sep_gap);
	div_relax = max(vert_release, horiz_release) * 20.0;
}


// Computes the continuous fabric fold factor [0.0 = taut drape anchored down to waist,
// 1.0 = fabric folded back underneath a heavy/low-hanging bust] for Clothed Side (mode 6).
float eval_clothed_fold_amount(
	vec2 pb_bulk,
	float rb_bulk,
	vec2 pc_tip,
	float rc_tip,
	vec2 disp_px
) {
	float lowest_bust_y = max(pb_bulk.y + rb_bulk, pc_tip.y + rc_tip);
	// Below ~1.30x rest (lowest_bust_y <= 23.8), dress drapes tautly down to the waist.
	// Past ~1.30x -> ~1.75x+ (lowest_bust_y 23.8 -> 32.0), fabric bends and folds under the overhang.
	float overhang = (lowest_bust_y - 23.8) / 8.2;
	// Lifting the bust up or stretching forward pulls slack out of the fold (dynamic unfolding);
	// pulling/bouncing downward deepens the fold.
	float lift_unfold = clamp(-disp_px.y / 6.5, 0.0, 0.78) + clamp(disp_px.x / 20.0, 0.0, 0.28);
	float down_deepen = clamp(disp_px.y / 14.0, 0.0, 0.42);
	return clamp(overhang - lift_unfold * 0.85 + down_deepen, 0.0, 1.0);
}


// Evaluates the base-locked two-segment balloon SDF (negative inside, positive outside).
// Because pa_s and ra_s are evaluated directly in real destination space (never squashed),
// the upper/back base remains 100% locked and connected at all squishiness and pull levels.
float eval_balloon_sdf(
	int mode,
	vec2 rel_px,
	float safe_size,
	vec2 pa_s,
	vec2 pb_rest,
	float ra_s,
	float rb_rest,
	vec2 pb_bulk,
	float rb_bulk,
	vec2 pc_tip,
	float rc_tip,
	vec2 safe_scale,
	vec2 my_off,
	vec2 other_off
) {
	// Weight elastic squash strictly to the free lower mass (0.0 at base pa_s -> 1.0 at belly/tip)
	// so the upper/back base NEVER pinches, spikes, or detaches under super squish.
	float base_span = max(length(pb_rest - pa_s), 3.0);
	float along_t = clamp(dot(rel_px - pa_s, (pb_rest - pa_s) / base_span) / base_span, 0.0, 1.0);
	float local_sw = smoothstep(0.18, 0.92, along_t) * (1.0 - 0.55 * pull_factor);
	vec2 eff_sq = mix(vec2(1.0), clamp(safe_scale, vec2(0.76), vec2(1.32)), local_sw);
	vec2 q_ball = pb_bulk + (rel_px - pb_bulk) / eff_sq;

	// Segment 1: Locked upper/back base -> main belly (evaluated with pa_s fixed in dest space).
	float d_upper = sd_uneven_capsule(rel_px, pa_s, pb_bulk, ra_s, rb_bulk);
	// Segment 2: Main belly -> smoothly tapered rounded pull tip.
	float d_lower = sd_uneven_capsule(q_ball, pb_bulk, pc_tip, rb_bulk, rc_tip);
	// Smooth union joins upper sling and stretched/squashed lower mass with zero creases/edges.
	float d = smin_poly(d_upper, d_lower, max(rb_rest * 0.28, 1.8));

	float g_pos = max(safe_size - 1.0, 0.0);

	if (mode == 6) {
		// Clothed Side fabric drape over the underlying moving soft-body mass:
		// - Graphic top anchor: locked at dress neckline pa_s = (1.0, 0.8) (back edge at rel_x >= +0.55 on upper chest
		//   so red fabric never bleeds onto bare shoulder skin left of the diagonal strap).
		// - Graphic bottom anchor: locked to the lower dress bodice/waist front p_bot = (0.5, 25..31).
		// - Below fold size (fold_amount ~ 0, <= ~1.30x or lifted taut): continuous cloth tent drapes smoothly
		//   from neckline over both bust bulk & pulled tip down into the waist anchor p_bot.
		// - Past fold size (fold_amount -> 1, ~1.4x-2.0x or pulled down): fabric bends & folds smoothly
		//   underneath the heavy overhanging mass while staying continuous with the torso dress.
		float lowest_bust_y = max(pb_bulk.y + rb_bulk, pc_tip.y + rc_tip);
		float fold_amount = eval_clothed_fold_amount(pb_bulk, rb_bulk, pc_tip, rc_tip, my_off);
		float drape_w = 1.0 - smoothstep(0.06, 0.76, fold_amount);
		vec2 p_bot = vec2(0.5, clamp(max(25.0, lowest_bust_y + 2.5), 25.0, 31.0));

		if (drape_w > 0.01) {
			float r_drape_b = rb_bulk * (0.86 + 0.10 * drape_w);
			float r_drape_t = rc_tip * (0.84 + 0.10 * drape_w);
			float d_drape_b = sd_uneven_capsule(rel_px, pb_bulk, p_bot, r_drape_b, 0.85);
			float d_drape_t = sd_uneven_capsule(rel_px, pc_tip, p_bot, r_drape_t, 0.85);
			float d_drape = smin_poly(d_drape_b, d_drape_t, 1.8);
			float d_taut = smin_poly(d, d_drape, 2.4);
			d = mix(d, d_taut, drape_w);
		}

		// Follow walkclothed.png's diagonal neckline on the upper chest (x=+1 for y<10 -> x=0 for y>=13),
		// keeping swinging bare arms untouched on mid-torso and curving smoothly inward at the bottom
		// folded underside so the fabric crease tucks cleanly into the dress bodice.
		float neck_t = smoothstep(7.5, 13.5, rel_px.y);
		float crease_t = smoothstep(pb_bulk.y + rb_bulk * 0.42, pb_bulk.y + rb_bulk * 0.82, rel_px.y);
		float fold_tuck = crease_t * (1.45 * fold_amount);
		float back_clip_x = mix(0.55, -0.35, neck_t) - fold_tuck;
		d = max(d, back_clip_x - rel_px.x);
		d = max(d, -0.25 - rel_px.y);
		return d;
	}

	if (mode == 1) {
		// Side: vertical torso chest-wall merge along x = -0.35 on the upper chest, gently
		// curving back under at the bottom of the ball so the ribcage base stays smooth & connected.
		float lower_t = smoothstep(pb_bulk.y - rb_bulk * 0.15, pb_bulk.y + rb_bulk * 0.55, rel_px.y);
		float back_clip_x = -0.35 - lower_t * (1.25 * g_pos);
		d = max(d, back_clip_x - rel_px.x);
		// Keep collarbone ceiling strictly anchored at y >= -0.25.
		d = max(d, -0.25 - rel_px.y);
	} else if (mode == 2) {
		// Front Left: locked collarbone top (y >= -0.35) + smoothly bending center divider!
		d = max(d, -0.35 - rel_px.y);
		float div_x; float div_relax; float sep_gap;
		eval_front_divider(mode, rel_px, pb_rest, rb_rest, my_off, other_off, div_x, div_relax, sep_gap);
		float clip_div = rel_px.x - (div_x + 0.45 + div_relax);
		d = smax_poly(d, clip_div, 1.15);
	} else if (mode == 3) {
		// Front Right: locked collarbone top (y >= -0.35) + smoothly bending center divider!
		d = max(d, -0.35 - rel_px.y);
		float div_x; float div_relax; float sep_gap;
		eval_front_divider(mode, rel_px, pb_rest, rb_rest, my_off, other_off, div_x, div_relax, sep_gap);
		float clip_div = (div_x - 0.45 - div_relax) - rel_px.x;
		d = smax_poly(d, clip_div, 1.15);
	} else if (mode == 4) {
		// 3/4 Near: clean upper collarbone ceiling.
		d = max(d, -2.2 - rel_px.y);
	} else if (mode == 5) {
		// 3/4 Far: clean upper collarbone ceiling.
		d = max(d, -1.5 - rel_px.y);
	}
	return d;
}


// Maps a destination pixel inside the base-locked two-segment balloon back to the 1.0x source
// pixel coordinate so skin, underside shadow crescent, highlight, and nipple follow the tip cleanly.
vec2 map_balloon_to_src_px(
	vec2 rel_px,
	vec2 anchor_px,
	vec2 pa_0,
	vec2 pb_0,
	float ra_0,
	float rb_0,
	vec2 pa_s,
	vec2 pb_bulk,
	float ra_s,
	float rb_bulk,
	vec2 pc_tip,
	float rc_tip
) {
	// Project along the two-segment spine (pa_s -> pb_bulk -> pc_tip) parameterized by u in [0, 1].
	vec2 s1 = pb_bulk - pa_s;
	vec2 s2 = pc_tip - pb_bulk;
	float l1 = length(s1);
	float l2 = length(s2);

	float t1 = (l1 > 0.001) ? clamp(dot(rel_px - pa_s, s1) / (l1 * l1), 0.0, 1.0) : 1.0;
	vec2 p1 = pa_s + s1 * t1;
	float d1 = length(rel_px - p1);

	float t2 = (l2 > 0.001) ? clamp(dot(rel_px - pb_bulk, s2) / (l2 * l2), 0.0, 1.0) : 0.0;
	vec2 p2 = pb_bulk + s2 * t2;
	float d2 = length(rel_px - p2);

	vec2 c_s = p1;
	float r_s = mix(ra_s, rb_bulk, t1);
	float u = t1 * 0.72;
	if (l2 > 0.25 && d2 < d1) {
		c_s = p2;
		r_s = mix(rb_bulk, rc_tip, t2);
		u = 0.72 + t2 * 0.28;
	} else if (l2 <= 0.25) {
		u = t1;
	}

	vec2 c_0 = mix(pa_0, pb_0, u);
	float r_0 = mix(ra_0, rb_0, u);
	vec2 src_rel = c_0 + (rel_px - c_s) * (r_0 / max(r_s, 0.5));
	return anchor_px + src_rel;
}


// Legacy texture-only warp used at 1.0x rest (or when balloon_shape_mode == 0).
vec3 map_legacy_dst_to_src(vec2 dst_px, vec2 tex_dims) {
	float safe_size = clamp(size_scale, 0.35, 2.5);
	vec2 anchor_px = anchor_uv * tex_dims;
	vec2 rel_px = dst_px - anchor_px;

	float pin_r = max(anchor_pin_radius_px, 0.0) * safe_size;
	float span = max(free_span_px, 1.0) * safe_size;

	vec2 axis_w = vec2(0.0);
	float scalar_w = 0.0;
	if (top_edge_pin) {
		scalar_w = clamp((max(rel_px.y, 0.0) - pin_r) / span, 0.0, 1.0);
		axis_w = vec2(scalar_w, scalar_w);
	} else if (back_edge_pin) {
		float wx = clamp((max(rel_px.x, 0.0) - pin_r) / span, 0.0, 1.0);
		float wy_dist = max(rel_px.x, 0.0) * 0.55 + max(rel_px.y, 0.0) * 0.45;
		float wy = clamp((wy_dist - pin_r) / (span * 1.15), 0.0, 1.0);
		axis_w = vec2(wx, wy);
		scalar_w = max(wx, wy);
	} else {
		scalar_w = clamp((length(rel_px) - pin_r) / span, 0.0, 1.0);
		axis_w = vec2(scalar_w, scalar_w);
	}

	vec2 safe_scale = clamp(squash_stretch, vec2(0.76), vec2(1.32));
	vec2 eff_scale = safe_scale * safe_size;
	vec2 total_disp_px = offset_px * axis_w
		+ bend_shear_px * (axis_w * axis_w * 0.18)
		+ vec2(horizontal_shear_px * axis_w.y * 0.30, 0.0);

	vec2 src_px = anchor_px + (rel_px - total_disp_px) / eff_scale;
	return vec3(src_px, scalar_w);
}


void fragment() {
	vec2 px_size = TEXTURE_PIXEL_SIZE;
	vec2 tex_dims = vec2(1.0) / max(px_size, vec2(0.00001));
	float safe_size = clamp(size_scale, 0.35, 2.5);
	vec2 anchor_px = anchor_uv * tex_dims;
	vec2 frag_px = floor(UV * tex_dims) + vec2(0.5);
	vec2 safe_scale = clamp(squash_stretch, vec2(0.72), vec2(1.38));

	// Determine smooth balloon-ball blend weight:
	// - Strictly 0.0 at 1.0x rest so the artist's 1.0x pixels remain 100% untouched.
	// - Smoothly ramps to 1.0 on expansion (>1.04x), shrink (<0.96x), or strong elastic
	//   pull/squish deformation so high-squishiness pulls stay smooth & base-locked even at 1.0x.
	float size_dev = abs(safe_size - 1.0);
	float deform_mag = length(offset_px) + length(safe_scale - vec2(1.0)) * 9.0 + pull_factor * 2.2;
	float balloon_w = (balloon_shape_mode > 0)
		? max(smoothstep(0.03, 0.18, size_dev), smoothstep(1.25, 2.40, deform_mag))
		: 0.0;
	bool is_unit_rest_tex = (balloon_w < 0.01) && (size_dev < 0.04);

	vec2 bounce_disp = offset_px * 0.92
		+ bend_shear_px * 0.22
		+ vec2(horizontal_shear_px * 0.35, 0.0);

	vec2 pa_0; vec2 pb_0; float ra_0; float rb_0;
	vec2 pa_s; vec2 pb_rest; float ra_s; float rb_rest;
	vec2 pb_bulk; float rb_bulk; vec2 pc_tip; float rc_tip;
	get_balloon_geometry(
		balloon_shape_mode, safe_size, bounce_disp, safe_scale,
		pa_0, pb_0, ra_0, rb_0,
		pa_s, pb_rest, ra_s, rb_rest,
		pb_bulk, rb_bulk, pc_tip, rc_tip
	);

	vec2 dst_offsets[5] = vec2[5](
		vec2(0.0, 0.0),
		vec2(-1.0, 0.0),
		vec2(1.0, 0.0),
		vec2(0.0, -1.0),
		vec2(0.0, 1.0)
	);
	bool occ[5];
	vec2 center_src_px = vec2(0.0);
	float weight = 0.0;

	for (int k = 0; k < 5; k++) {
		vec2 d_px = frag_px + dst_offsets[k];
		vec2 rel_px = d_px - anchor_px;

		if (balloon_w >= 0.99) {
			float d_cap = eval_balloon_sdf(
				balloon_shape_mode, rel_px, safe_size,
				pa_s, pb_rest, ra_s, rb_rest,
				pb_bulk, rb_bulk, pc_tip, rc_tip,
				safe_scale, offset_px, partner_offset_px
			);
			occ[k] = (d_cap <= 0.0);
			if (k == 0) {
				center_src_px = map_balloon_to_src_px(
					rel_px, anchor_px, pa_0, pb_0, ra_0, rb_0,
					pa_s, pb_bulk, ra_s, rb_bulk, pc_tip, rc_tip
				);
				weight = clamp(length(rel_px) / max(rb_rest * 1.6, 1.0), 0.0, 1.0);
			}
		} else {
			vec3 m = map_legacy_dst_to_src(d_px, tex_dims);
			vec2 s_px = m.xy;
			if (snap_to_pixels && is_unit_rest_tex) {
				s_px = d_px + floor((s_px - d_px) + vec2(0.5));
			}
			float alpha_tex = 0.0;
			if (s_px.x >= 0.0 && s_px.y >= 0.0 && s_px.x < tex_dims.x && s_px.y < tex_dims.y) {
				if (is_unit_rest_tex) {
					vec2 idx = floor(s_px);
					alpha_tex = step(0.5, texture(TEXTURE, (idx + vec2(0.5)) * px_size).a);
				} else {
					vec2 base_i = floor(s_px - vec2(0.5));
					vec2 f = clamp((s_px - vec2(0.5)) - base_i, vec2(0.0), vec2(1.0));
					float a00 = 0.0; float a10 = 0.0; float a01 = 0.0; float a11 = 0.0;
					vec2 i00 = base_i;
					vec2 i10 = base_i + vec2(1.0, 0.0);
					vec2 i01 = base_i + vec2(0.0, 1.0);
					vec2 i11 = base_i + vec2(1.0, 1.0);
					if (i00.x >= 0.0 && i00.y >= 0.0 && i00.x < tex_dims.x && i00.y < tex_dims.y) {
						a00 = step(0.5, texture(TEXTURE, (i00 + vec2(0.5)) * px_size).a);
					}
					if (i10.x >= 0.0 && i10.y >= 0.0 && i10.x < tex_dims.x && i10.y < tex_dims.y) {
						a10 = step(0.5, texture(TEXTURE, (i10 + vec2(0.5)) * px_size).a);
					}
					if (i01.x >= 0.0 && i01.y >= 0.0 && i01.x < tex_dims.x && i01.y < tex_dims.y) {
						a01 = step(0.5, texture(TEXTURE, (i01 + vec2(0.5)) * px_size).a);
					}
					if (i11.x >= 0.0 && i11.y >= 0.0 && i11.x < tex_dims.x && i11.y < tex_dims.y) {
						a11 = step(0.5, texture(TEXTURE, (i11 + vec2(0.5)) * px_size).a);
					}
					alpha_tex = mix(mix(a00, a10, f.x), mix(a01, a11, f.x), f.y);
				}
			}

			if (balloon_w > 0.01) {
				float d_tex = (0.52 - alpha_tex) * 2.2;
				float d_cap = eval_balloon_sdf(
					balloon_shape_mode, rel_px, safe_size,
					pa_s, pb_rest, ra_s, rb_rest,
					pb_bulk, rb_bulk, pc_tip, rc_tip,
					safe_scale, offset_px, partner_offset_px
				);
				occ[k] = (mix(d_tex, d_cap, balloon_w) <= 0.0);
				if (k == 0) {
					vec2 b_src = map_balloon_to_src_px(
						rel_px, anchor_px, pa_0, pb_0, ra_0, rb_0,
						pa_s, pb_bulk, ra_s, rb_bulk, pc_tip, rc_tip
					);
					center_src_px = mix(s_px, b_src, balloon_w);
					weight = m.z;
				}
			} else {
				occ[k] = (alpha_tex >= 0.52);
				if (k == 0) {
					center_src_px = s_px;
					weight = m.z;
				}
			}
		}
	}

	if (!occ[0]) {
		COLOR = vec4(0.0);
	} else {
		bool op_l = occ[1];
		bool op_r = occ[2];
		bool op_u = occ[3];
		bool op_d = occ[4];
		bool is_dst_border = !(op_l && op_r && op_u && op_d);
		vec2 rel_c = frag_px - anchor_px;

		// Sample crisp nearest palette color from 1.0x source art.
		vec2 chosen_idx = floor(center_src_px);
		vec4 base_tex = vec4(0.0);
		if (chosen_idx.x >= 0.0 && chosen_idx.y >= 0.0 && chosen_idx.x < tex_dims.x && chosen_idx.y < tex_dims.y) {
			base_tex = texture(TEXTURE, (chosen_idx + vec2(0.5)) * px_size);
		}

		// Compute spine interior target for smooth non-outline infill.
		vec2 spine_0_center = anchor_px + pb_0;
		if (balloon_shape_mode > 0) {
			vec2 ba_s = pc_tip - pa_s;
			float h = dot(ba_s, ba_s);
			float t_c = (h > 0.0001) ? clamp(dot(rel_c - pa_s, ba_s) / h, 0.0, 1.0) : 1.0;
			spine_0_center = anchor_px + mix(pa_0, pb_0, t_c);
		}

		bool need_interior_fill = (base_tex.a < 0.5) || (preserve_1px_outline && is_dark_outline(base_tex) && !is_dst_border);
		if (need_interior_fill) {
			vec2 to_spine = spine_0_center - center_src_px;
			float ts_len = length(to_spine);
			vec2 march_dir = (ts_len > 0.05) ? (to_spine / ts_len) : vec2(0.0, -1.0);
			bool found_clean = false;

			for (int step_i = 1; step_i <= 6; step_i++) {
				vec2 probe_idx = floor(center_src_px + march_dir * (float(step_i) * 0.75));
				if (probe_idx.x >= 0.0 && probe_idx.y >= 0.0 && probe_idx.x < tex_dims.x && probe_idx.y < tex_dims.y) {
					vec4 pc = texture(TEXTURE, (probe_idx + vec2(0.5)) * px_size);
					if (pc.a >= 0.5 && calc_luma(pc.rgb) >= outline_luma_threshold) {
						base_tex = pc;
						chosen_idx = probe_idx;
						found_clean = true;
						break;
					}
				}
			}

			if (!found_clean) {
				float best_d2 = 999.0;
				for (int dy = -1; dy <= 1; dy++) {
					for (int dx = -1; dx <= 1; dx++) {
						vec2 ni = chosen_idx + vec2(float(dx), float(dy));
						if (ni.x >= 0.0 && ni.y >= 0.0 && ni.x < tex_dims.x && ni.y < tex_dims.y) {
							vec4 nc = texture(TEXTURE, (ni + vec2(0.5)) * px_size);
							if (nc.a >= 0.5 && calc_luma(nc.rgb) >= outline_luma_threshold) {
								vec2 diff = (ni + vec2(0.5)) - center_src_px;
								float d2 = dot(diff, diff);
								if (d2 < best_d2) {
									best_d2 = d2;
									base_tex = nc;
									chosen_idx = ni;
									found_clean = true;
								}
							}
						}
					}
				}
			}

			if (!found_clean) {
				vec2 fb_idx = floor(anchor_px + pb_0);
				base_tex = texture(TEXTURE, (fb_idx + vec2(0.5)) * px_size);
				chosen_idx = fb_idx;
			}
		}

		vec3 rgb = base_tex.rgb;
		bool src_outline = is_dark_outline(base_tex);

		// On expansion/pull, remove stray upper-half tan shadow pixels sampled from 1.0x upper
		// borders while keeping the curved underside shadow crescent in the lower belly intact.
		if (balloon_w > 0.25 && balloon_shape_mode > 0 && balloon_shape_mode != 6 && !src_outline) {
			float upper_shadow_cutoff = min(pb_bulk.y, pc_tip.y) + min(rb_bulk, rc_tip) * 0.20;
			if (rel_c.y < upper_shadow_cutoff && is_tan_shadow_color(rgb)) {
				rgb = vec3(1.0, 0.859, 0.635); // #FFDBA2 clean skin tone
			}
		}

		// Clothed Side (mode 6) clean dress fabric fill + folded underside shadow band + fold crease:
		// uses walkclothed.png's exact 2-color dress palette (#A23000 fabric, #800E25 outline & fold shadow).
		if (balloon_w > 0.25 && balloon_shape_mode == 6) {
			vec3 dress_fabric = vec3(0.635, 0.188, 0.0);   // #A23000
			vec3 dress_shadow = vec3(0.502, 0.055, 0.145); // #800E25
			rgb = dress_fabric;
			src_outline = false;

			float fold_amount = eval_clothed_fold_amount(pb_bulk, rb_bulk, pc_tip, rc_tip, offset_px);
			if (!is_dst_border) {
				float d_here = eval_balloon_sdf(
					6, rel_c, safe_size,
					pa_s, pb_rest, ra_s, rb_rest,
					pb_bulk, rb_bulk, pc_tip, rc_tip,
					safe_scale, offset_px, partner_offset_px
				);
				// Curved underside shadow band: subtle under taut drape, deeper 2-3px band past fold size.
				float under_y = pb_bulk.y + rb_bulk * mix(0.54, 0.34, fold_amount);
				float front_x = max(pb_bulk.x + rb_bulk * 0.65, pc_tip.x + rc_tip * 0.42);
				float x_taper = clamp((front_x - rel_c.x) / max(rb_bulk * 0.85, 3.0), 0.0, 1.0);
				float band_depth = (1.10 + 2.35 * fold_amount) * (0.45 + 0.55 * x_taper);
				if (rel_c.y >= under_y && rel_c.x <= front_x && d_here > -band_depth && rel_c.x > 0.25 - fold_amount * 1.4) {
					rgb = dress_shadow;
				}
				// Past fold size, grow a crisp 1px curved fabric fold crease inward from the tucked underside
				// by length (never sub-pixel thickness) so it reads cleanly on the pixel grid.
				if (fold_amount > 0.45) {
					float fold_k = smoothstep(0.45, 0.95, fold_amount);
					vec2 crease_start = vec2(-0.5 - 0.8 * fold_k, pb_bulk.y + rb_bulk * 0.82);
					vec2 crease_end = vec2(pb_bulk.x * 0.38 + 1.5, pb_bulk.y + rb_bulk * 0.56);
					vec2 ca = rel_c - crease_start;
					vec2 cb = crease_end - crease_start;
					float cl2 = max(dot(cb, cb), 0.001);
					float ct = clamp(dot(ca, cb) / cl2, 0.0, 1.0);
					float crease_dist = length(ca - cb * ct);
					if (crease_dist <= 0.54 && ct > 0.04 && ct <= 0.88 * fold_k) {
						rgb = dress_shadow;
					}
				}
			}
		}

		// Constant 1-pixel black outline along exterior borders of the smooth balloon-ball,
		// while keeping torso-merge attachment seams soft and aligning separation shading cleanly
		// along the curved black overlap/cleavage lines.
		if (preserve_1px_outline && is_dst_border) {
			if (balloon_w > 0.25 && balloon_shape_mode > 0) {
				bool draw_outline = false;
				bool draw_sep_tan = false;

				if (balloon_shape_mode == 1) {
					// Side: crisp 1px black outline everywhere EXCEPT the upper vertical chest-wall
					// merge seam (x near 0, above the lower ribcage ball base/crease).
					bool on_chest_wall_merge = !op_l && op_r && op_u && op_d && (rel_c.y > 0.6) && (rel_c.y < pb_bulk.y + rb_bulk * 0.52);
					bool on_upper_wall_top = !op_l && op_r && (rel_c.x < 0.8) && (rel_c.y > 0.8) && (rel_c.y < pb_bulk.y + rb_bulk * 0.52);
					draw_outline = !(on_chest_wall_merge || on_upper_wall_top);
				} else if (balloon_shape_mode == 2 || balloon_shape_mode == 3) {
					// Front Left/Right with smoothly bending center divider:
					bool on_outer_edge = (balloon_shape_mode == 2 && !op_l) || (balloon_shape_mode == 3 && !op_r);
					bool on_inner_edge = (balloon_shape_mode == 2 && !op_r) || (balloon_shape_mode == 3 && !op_l);
					bool on_top_merge = !op_u && !on_outer_edge && (rel_c.y < min(pb_bulk.y, pb_rest.y) - rb_bulk * 0.25);

					float div_x; float div_relax; float sep_gap;
					eval_front_divider(balloon_shape_mode, rel_c, pb_rest, rb_rest, offset_px, partner_offset_px, div_x, div_relax, sep_gap);
					bool on_bent_divider = on_inner_edge && (abs(rel_c.x - div_x) < 1.15) && (div_relax < 2.0);
					float cleavage_top_y = min(pb_bulk.y, pb_rest.y) - rb_bulk * 0.40;

					if (on_top_merge) {
						draw_outline = false;
					} else if (on_outer_edge) {
						draw_outline = (rel_c.y >= 1.5);
					} else if (on_bent_divider) {
						if (rel_c.y >= cleavage_top_y) {
							draw_outline = true;
						} else if (rel_c.y >= cleavage_top_y - 3.5) {
							draw_sep_tan = true;
						} else {
							draw_outline = false;
						}
					} else if (on_inner_edge && op_d) {
						// Separated inner edge (pulled apart or upper inner slope):
						// smooth skin above the equator, crisp 1px black outline below the equator!
						draw_outline = (rel_c.y >= pb_bulk.y - rb_bulk * 0.15);
					} else {
						draw_outline = true;
					}
				} else if (balloon_shape_mode == 4) {
					// 3/4 Near: locked upper collarbone skin; unbroken outer-left silhouette & bottom;
					// clean 1px tan separation cap aligned directly onto lower black overlap seam.
					bool on_top_collar = !op_u && op_l && op_r && (rel_c.y < 2.0);
					if (on_top_collar) {
						draw_outline = false;
					} else if (!op_d) {
						draw_outline = true;
					} else if (!op_l) {
						draw_outline = (rel_c.x <= -4.2) || (rel_c.y >= pb_bulk.y - rb_bulk * 0.42);
					} else if (!op_r) {
						if (rel_c.y >= pb_bulk.y - rb_bulk * 0.25) {
							draw_outline = true;
						} else if (rel_c.y >= pb_bulk.y - rb_bulk * 0.62) {
							draw_sep_tan = true;
						} else {
							draw_outline = false;
						}
					} else {
						draw_outline = (rel_c.y >= pb_bulk.y - rb_bulk * 0.25);
					}
				} else if (balloon_shape_mode == 6) {
					// Clothed Side: crisp 1px #800E25 crimson dress outline along the outer draped edge,
					// folded underside crease, and lower waist continuation, while leaving the vertical
					// back torso merge edge and taut lower-waist join un-outlined #A23000 so it stays
					// continuous with the dress bodice & skirt.
					float lowest_bust_y = max(pb_bulk.y + rb_bulk, pc_tip.y + rc_tip);
					float fold_amount = eval_clothed_fold_amount(pb_bulk, rb_bulk, pc_tip, rc_tip, offset_px);
					float neck_t = smoothstep(7.5, 13.5, rel_c.y);
					float back_merge_x = mix(1.4, 0.55, neck_t);
					float p_bot_y = clamp(max(25.0, lowest_bust_y + 2.5), 25.0, 31.0);
					float merge_bottom_y = mix(p_bot_y - 0.4, pb_bulk.y + rb_bulk * 0.62, smoothstep(0.15, 0.78, fold_amount));
					bool on_dress_body_merge = !op_l && op_r && op_u && op_d && (rel_c.y > 0.8) && (rel_c.y < merge_bottom_y);
					bool on_upper_bodice_seam = !op_l && op_r && (rel_c.x < back_merge_x) && (rel_c.y > 0.8) && (rel_c.y < merge_bottom_y);
					bool on_bottom_waist_merge = !op_d && (fold_amount < 0.55) && (rel_c.x < 1.05) && (rel_c.y >= p_bot_y - 1.5);
					draw_outline = !(on_dress_body_merge || on_upper_bodice_seam || on_bottom_waist_merge);
				} else if (balloon_shape_mode == 5) {
					// 3/4 Far: soft un-outlined inner-left edge tucked behind Near; crisp 1px black outline
					// along upper-right slope, outer-right curve, and rounded bottom.
					bool on_inner_tuck = !op_l && op_r && (rel_c.x < pb_bulk.x) && (rel_c.y < pb_bulk.y + rb_bulk * 0.40);
					bool on_top_tuck = !op_u && (rel_c.x < 1.2) && (rel_c.y < 1.5);
					draw_outline = !(on_inner_tuck || on_top_tuck);
				}

				if (draw_outline) {
					rgb = (balloon_shape_mode == 6) ? vec3(0.502, 0.055, 0.145) : vec3(0.0);
					src_outline = true;
				} else if (draw_sep_tan) {
					rgb = vec3(0.839, 0.675, 0.412); // #D6AC69 aligned directly to separation outline
					src_outline = false;
				} else if (src_outline) {
					rgb = (balloon_shape_mode == 6) ? vec3(0.635, 0.188, 0.0) : vec3(1.0, 0.859, 0.635);
					src_outline = false;
				}
			} else if (!src_outline && !is_unit_rest_tex) {
				vec4 out_col = vec4(0.0);
				if (!op_l && chosen_idx.x >= 1.0) {
					vec4 c = texture(TEXTURE, (chosen_idx + vec2(-0.5, 0.5)) * px_size);
					if (is_dark_outline(c)) out_col = c;
				}
				if (out_col.a < 0.5 && !op_r && chosen_idx.x + 1.0 < tex_dims.x) {
					vec4 c = texture(TEXTURE, (chosen_idx + vec2(1.5, 0.5)) * px_size);
					if (is_dark_outline(c)) out_col = c;
				}
				if (out_col.a < 0.5 && !op_u && chosen_idx.y >= 1.0) {
					vec4 c = texture(TEXTURE, (chosen_idx + vec2(0.5, -0.5)) * px_size);
					if (is_dark_outline(c)) out_col = c;
				}
				if (out_col.a < 0.5 && !op_d && chosen_idx.y + 1.0 < tex_dims.y) {
					vec4 c = texture(TEXTURE, (chosen_idx + vec2(0.5, 1.5)) * px_size);
					if (is_dark_outline(c)) out_col = c;
				}
				if (out_col.a >= 0.5) {
					rgb = out_col.rgb;
					src_outline = true;
				}
			}
		}

		// Optional 1px interior shading shift (off by default on multi-feature character art).
		vec2 shade_step = snap_to_pixels ? floor(shade_shift_px + vec2(0.5)) : shade_shift_px;
		if (shade_shift_strength > 0.001 && !src_outline && !is_dst_border && weight > 0.25 && length(shade_step) > 0.01) {
			vec2 si = chosen_idx - shade_step;
			if (si.x >= 0.0 && si.y >= 0.0 && si.x < tex_dims.x && si.y < tex_dims.y) {
				vec4 shifted_tex = texture(TEXTURE, (si + vec2(0.5)) * px_size);
				if (shifted_tex.a >= 0.5 && !is_dark_outline(shifted_tex)) {
					float mix_w = snap_to_pixels ? step(0.5, shade_shift_strength) : shade_shift_strength;
					rgb = mix(rgb, shifted_tex.rgb, mix_w);
				}
			}
		}

		if (hit_flash > 0.001) {
			rgb = mix(rgb, hit_flash_color.rgb, clamp(hit_flash, 0.0, 1.0) * 0.55);
		}

		COLOR = vec4(rgb * v_canvas_tint.rgb, v_canvas_tint.a);
	}
}
