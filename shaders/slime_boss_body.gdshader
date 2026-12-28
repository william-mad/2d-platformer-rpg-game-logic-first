shader_type canvas_item;

// Procedural pixel-art gelatinous body shader for Slime Boss.
// Shares the exact visual language of slime_blob.gdshader (2x2 world-pixel grid,
// crisp 1-virtual-pixel dark outline, translucent gel rim, darker inner core,
// floating bubbles, analytical 3D NORMAL_MAP, stepped wet specular light()),
// extended with:
// - Seamless smin-extruded aiming Slime Launcher cannon with internal swelling bolus & recoil
// - Seamless smin-extruded squishy gelatinous whip tentacle aimed toward the player,
//   with traveling kinetic bulge waves, glowing inner vein, and flying tip goo droplets
// - Procedural Bite Maw cavity lined with pixel-snapped translucent jelly fangs
// - Uncanny shifting abyssal core + multi-eye cluster (5 eyes tracking target)
// - Multicolor telegraph core/rim pulse & Phase 2 iridescent shimmer + core tremor
// Godot 4.6.2 GL Compatibility safe (no hint_screen_texture).

uniform vec2 pixel_grid_size = vec2(220.0, 130.0);

uniform vec4 base_color : source_color = vec4(0.22, 0.72, 0.44, 0.90);
uniform vec4 outline_color : source_color = vec4(0.05, 0.18, 0.11, 1.0);
uniform vec4 telegraph_color : source_color = vec4(0.35, 1.0, 0.42, 1.0);
uniform float telegraph_glow : hint_range(0.0, 1.0) = 0.0;

uniform vec2 squash_stretch = vec2(1.0, 1.0);
uniform float lean_x : hint_range(-0.6, 0.6) = 0.0;
uniform float wobble_amplitude : hint_range(0.0, 1.5) = 0.0;
uniform float wobble_phase = 0.0;
uniform float impact_dir : hint_range(-1.0, 1.0) = 0.0;
uniform float melt_amount : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;

uniform float airborne_amount : hint_range(0.0, 1.0) = 0.0;
uniform float spider_lift : hint_range(0.0, 1.0) = 0.0;
uniform float phase2_amount : hint_range(0.0, 1.0) = 0.0;
uniform float hurt_flash : hint_range(0.0, 1.0) = 0.0;

// Procedural Slime Launcher cannon (angle in BodyVisual local space, radians, 0 = +X, -PI/2 = UP).
uniform float cannon_extend : hint_range(0.0, 1.0) = 0.0;
uniform float cannon_angle = -0.6;
uniform float cannon_charge : hint_range(0.0, 1.0) = 0.0;
uniform float cannon_recoil : hint_range(0.0, 1.0) = 0.0;

// Seamless squishy gelatinous whip tentacle (coordinates in shader virtual-pixel space:
// x = 0 at center, y = 0 at ground plane, +y UP; 1 virtual px = 2 world px).
uniform float whip_active : hint_range(0.0, 1.0) = 0.0;
uniform float whip_wave_phase = 0.0;
uniform vec2 whip_pts[5];
uniform float whip_radii[5];
uniform vec4 whip_bounds = vec4(-100.0, 0.0, 100.0, 100.0);
uniform vec2 whip_drops[3];
uniform float whip_drop_r[3];

// Procedural Bite Maw on facing flank.
uniform float maw_open : hint_range(0.0, 1.0) = 0.0;
uniform float maw_chomp : hint_range(0.0, 1.0) = 0.0;

// Eye cluster tracking.
uniform float facing_dir : hint_range(-1.0, 1.0) = 1.0;
uniform vec2 look_offset = vec2(0.0, 0.0);
uniform float eye_squint : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_canvas_tint;


void vertex() {
	v_canvas_tint = COLOR;
}


float smin(float a, float b, float k) {
	float safe_k = max(k, 0.0001);
	float h = clamp(0.5 + 0.5 * (b - a) / safe_k, 0.0, 1.0);
	return mix(b, a, h) - safe_k * h * (1.0 - h);
}


float smax(float a, float b, float k) {
	return -smin(-a, -b, k);
}


float sd_oval(vec2 pos, vec2 rad) {
	vec2 safe_rad = max(rad, vec2(0.001));
	vec2 k0 = pos / safe_rad;
	float d0 = length(k0);
	float d1 = length(pos / (safe_rad * safe_rad));
	return d0 * (d0 - 1.0) / max(d1, 0.0001);
}


float sd_round_box(vec2 pos, vec2 half_ext, float radius) {
	vec2 q = abs(pos) - half_ext + vec2(radius);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}


float sd_tapered_capsule(vec2 p, vec2 a, vec2 b, float ra, float rb) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float baba = dot(ba, ba);
	float h = baba > 0.0001 ? clamp(dot(pa, ba) / baba, 0.0, 1.0) : 0.0;
	return length(pa - ba * h) - mix(ra, rb, h);
}


vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}


void compute_effective_scale(out float sx, out float sy) {
	float m = clamp(melt_amount, 0.0, 1.0);
	float melt_curve = smoothstep(0.0, 1.0, m);
	sx = max(squash_stretch.x, 0.40) * mix(1.0, 1.44, melt_curve);
	sy = max(squash_stretch.y, 0.20) * mix(1.0, 0.16, melt_curve);
}


void compute_cannon_endpoints(float sx, float sy, float lift_px, out vec2 c_base, out vec2 c_tip, out vec2 c_dir) {
	c_dir = vec2(cos(cannon_angle), -sin(cannon_angle));
	float dir_len = length(c_dir);
	c_dir = dir_len > 0.001 ? (c_dir / dir_len) : vec2(0.7, 0.7);

	float m = clamp(melt_amount, 0.0, 1.0);
	float ext = clamp(cannon_extend, 0.0, 1.0) * (1.0 - m);
	vec2 dome_anchor = vec2(lean_x * 10.0, 25.0 * sy + lift_px);
	c_base = dome_anchor + c_dir * 10.0;
	float barrel_len = mix(0.0, 36.0, smoothstep(0.0, 1.0, ext)) - cannon_recoil * 7.5;
	c_tip = c_base + c_dir * max(barrel_len, 2.0);
}


float eval_whip_sdf(vec2 p, float t, out float out_u) {
	out_u = 0.0;
	float d_whip = 1000.0;
	float best_u = 0.0;

	// Fast AABB reject outside the active whip envelope.
	if (
		p.x < whip_bounds.x || p.x > whip_bounds.z ||
		p.y < whip_bounds.y || p.y > whip_bounds.w
	) {
		return d_whip;
	}

	for (int i = 0; i < 4; i++) {
		vec2 a = whip_pts[i];
		vec2 b = whip_pts[i + 1];
		float ra = whip_radii[i];
		float rb = whip_radii[i + 1];
		if (ra <= 0.05 && rb <= 0.05) {
			continue;
		}
		vec2 pa = p - a;
		vec2 ba = b - a;
		float baba = dot(ba, ba);
		float h = baba > 0.0001 ? clamp(dot(pa, ba) / baba, 0.0, 1.0) : 0.0;
		float u = (float(i) + h) * 0.25;

		// Squishy kinetic jelly swell wave rippling down the whipping strand!
		float pulse_swell = sin(u * 10.5 - whip_wave_phase) * 0.95 * whip_active * smoothstep(0.05, 0.35, u);
		// Slight glossy bead undulation along the wet gel surface.
		float wet_ripple = sin(u * 20.0 + t * 9.0) * 0.35 * whip_active;
		float r = max(mix(ra, rb, h) + pulse_swell + wet_ripple, 0.45);
		float seg_d = length(pa - ba * h) - r;
		if (seg_d < d_whip) {
			best_u = u;
		}
		d_whip = smin(d_whip, seg_d, 5.2);
	}

	// Trailing slimy splash droplets pinching off the snapping whip tip!
	for (int di = 0; di < 3; di++) {
		float dr = whip_drop_r[di];
		if (dr <= 0.25) {
			continue;
		}
		float d_drop = length(p - whip_drops[di]) - dr;
		if (d_drop < d_whip) {
			best_u = 1.0;
		}
		d_whip = smin(d_whip, d_drop, 2.2);
	}

	out_u = best_u;
	return d_whip;
}


float boss_sdf(vec2 p, float t, out float out_cannon_mask, out float out_whip_mask, out float out_whip_u) {
	out_cannon_mask = 0.0;
	out_whip_mask = 0.0;
	out_whip_u = 0.0;
	float m = clamp(melt_amount, 0.0, 1.0);
	float air = smoothstep(0.0, 1.0, clamp(airborne_amount, 0.0, 1.0)) * (1.0 - m);
	float spider = smoothstep(0.0, 1.0, clamp(spider_lift, 0.0, 1.0)) * (1.0 - m);
	float lift_px = max(air * 11.0, spider * 10.0);
	float sx;
	float sy;
	compute_effective_scale(sx, sy);

	float alive = 1.0 - m * 0.90;
	float p2_tremor = phase2_amount * alive * sin(t * 26.0 + p.y * 0.45) * 0.55;
	float h_norm = clamp(max(p.y - lift_px, 0.0) / max(46.0 * sy, 5.0), 0.0, 1.4);

	float shear = lean_x * 28.0 * pow(h_norm, 1.2) * alive;
	float wave_env = smoothstep(0.02, 0.40, h_norm) * alive;
	float x_ripple = sin(wobble_phase - h_norm * 4.2) * wobble_amplitude * 3.0 * wave_env + p2_tremor;
	float y_ripple = cos(wobble_phase - abs(p.x) * 0.10) * wobble_amplitude * 1.4 * wave_env;
	float impact_push = impact_dir * sin(wobble_phase * 0.65 + 0.5) * wobble_amplitude * 2.2 * wave_env;

	vec2 p_rel = vec2(p.x - shear - x_ripple - impact_push, p.y - lift_px - y_ripple);
	vec2 q = vec2(p_rel.x / sx, p_rel.y / sy);

	// Massive settled gelatinous boss dome (~2.6x regular slime).
	float d_dome = sd_oval(q - vec2(0.0, 19.5), vec2(32.5, 25.0));
	float d_skirt = sd_round_box(q - vec2(0.0, 7.2), vec2(35.5, 7.6), 5.8);
	float d_grounded = smin(d_dome, d_skirt, 7.5);

	// Organic undulating shoulder & basal ooze lobes.
	float lobe_amp = alive * (1.05 + wobble_amplitude * 1.15 + phase2_amount * 0.55);
	vec2 l_cheek = vec2(-23.5 + sin(t * 1.85) * lobe_amp, 12.0 + cos(t * 2.15) * lobe_amp * 0.7);
	vec2 r_cheek = vec2(23.5 + cos(t * 2.05) * lobe_amp, 12.0 + sin(t * 2.10) * lobe_amp * 0.7);
	vec2 crown = vec2(sin(t * 1.45) * lobe_amp * 1.15, 31.5 + sin(t * 2.35) * lobe_amp * 0.85);
	vec2 l_ooze = vec2(-29.5 + sin(t * 2.5 + 1.2) * 1.2, 4.5);
	vec2 r_ooze = vec2(29.5 + cos(t * 2.4 + 0.6) * 1.2, 4.5);

	d_grounded = smin(d_grounded, sd_oval(q - l_cheek, vec2(12.2, 10.2)), 8.5);
	d_grounded = smin(d_grounded, sd_oval(q - r_cheek, vec2(12.2, 10.2)), 8.5);
	d_grounded = smin(d_grounded, sd_oval(q - crown, vec2(17.5, 13.5)), 9.5);
	d_grounded = smin(d_grounded, sd_oval(q - l_ooze, vec2(7.5, 5.2)), 5.0);
	d_grounded = smin(d_grounded, sd_oval(q - r_ooze, vec2(7.5, 5.2)), 5.0);

	float d_floor = -p.y;
	d_grounded = smax(d_grounded, d_floor, 2.8);

	// Rounder suspended body when spider-skittering or airborne.
	float round_blend = max(air, spider * 0.78);
	float d = d_grounded;
	if (round_blend > 0.001) {
		float orb_sx = mix(1.0, sx, 0.45);
		float orb_sy = mix(1.0, sy, 0.48);
		vec2 q_orb = vec2(p_rel.x / orb_sx, (p.y - (25.0 + lift_px * 0.55) - y_ripple) / orb_sy);
		float d_orb = sd_oval(q_orb, vec2(28.5, 24.0));
		d_orb = smin(d_orb, sd_oval(q_orb - vec2(-15.0, -4.0 + sin(t * 2.8) * 1.2), vec2(12.0, 10.5)), 8.0);
		d_orb = smin(d_orb, sd_oval(q_orb - vec2(15.0, -4.0 + cos(t * 2.6) * 1.2), vec2(12.0, 10.5)), 8.0);
		d_orb = smin(d_orb, sd_oval(q_orb - vec2(0.0, 12.0 + sin(t * 2.2) * 1.1), vec2(15.5, 11.5)), 8.5);
		d = mix(d_grounded, d_orb, round_blend);
	}

	// Directional impact dent on struck flank.
	if (abs(impact_dir) > 0.01 && wobble_amplitude > 0.01) {
		float struck_side = -sign(impact_dir);
		vec2 dent_c = vec2(struck_side * 31.0, 21.0 + lift_px);
		float dent_r = (7.0 + wobble_amplitude * 5.2) * alive;
		float d_dent = dent_r - length(p - dent_c);
		d = smax(d, d_dent * 0.48, 5.5);
	}

	// Procedural Slime Launcher Cannon smoothly fused out of upper dome.
	float ext = clamp(cannon_extend, 0.0, 1.0) * (1.0 - m);
	if (ext > 0.02) {
		vec2 c_base;
		vec2 c_tip;
		vec2 c_dir;
		compute_cannon_endpoints(sx, sy, lift_px, c_base, c_tip, c_dir);

		float base_rad = mix(4.0, 10.5, ext);
		float tip_rad = mix(3.2, 7.6 + cannon_recoil * 2.6, ext);
		float d_barrel = sd_tapered_capsule(p, c_base, c_tip, base_rad, tip_rad);

		float d_muzzle = sd_oval(p - c_tip, vec2(tip_rad * 1.18, tip_rad * 1.18));
		d_barrel = smin(d_barrel, d_muzzle, 3.2);

		if (cannon_charge > 0.02) {
			vec2 bolus_pos = mix(c_base, c_tip - c_dir * 3.5, smoothstep(0.0, 1.0, cannon_charge));
			float bolus_rad = (7.2 + sin(t * 18.0) * 0.8) * ext * smoothstep(0.0, 0.25, cannon_charge);
			float d_bolus = length(p - bolus_pos) - bolus_rad;
			d_barrel = smin(d_barrel, d_bolus, 4.2);
		}

		out_cannon_mask = smoothstep(2.5, -2.5, d_barrel - d);
		d = smin(d, d_barrel, 6.5 * ext);
	}

	// Seamless squishy gelatinous whip tentacle extruded directly from the boss's gel mass!
	float w_act = clamp(whip_active, 0.0, 1.0) * (1.0 - m);
	if (w_act > 0.02) {
		float w_u = 0.0;
		float d_whip = eval_whip_sdf(p, t, w_u);
		if (d_whip < 100.0) {
			out_whip_mask = smoothstep(3.0, -2.0, d_whip - d);
			out_whip_u = w_u;
			// Large organic liquid surface-tension fillet (10.5 virtual px) merges base seamlessly!
			d = smin(d, d_whip, 10.5 * smoothstep(0.0, 0.35, w_act));
		}
	}

	// Gentle jaw-stretch bulge on facing flank when Bite Maw opens wide.
	float maw = clamp(maw_open, 0.0, 1.0) * (1.0 - m);
	if (maw > 0.05) {
		float fdir = abs(facing_dir) > 0.05 ? sign(facing_dir) : 1.0;
		vec2 jaw_upper = vec2(fdir * (22.0 * sx + lean_x * 11.0), (22.0 * sy) + lift_px);
		vec2 jaw_lower = vec2(fdir * (24.0 * sx + lean_x * 11.0), (7.5 * sy) + lift_px);
		d = smin(d, sd_oval(p - jaw_upper, vec2(9.0 * maw, 6.5 * maw)), 4.5);
		d = smin(d, sd_oval(p - jaw_lower, vec2(9.5 * maw, 5.5 * maw)), 4.5);
	}

	// Hard floor clamp so bottom row (cell.y == grid.y - 1) is always empty buffer.
	d = max(d, d_floor);
	return d;
}


bool in_eye_box(vec2 p_i, vec2 center_i, float w, float h, float sq, out bool is_glint) {
	is_glint = false;
	float eff_h = sq >= 0.72 ? 1.0 : (sq >= 0.35 ? max(h - 1.0, 1.0) : h);
	vec2 d = p_i - center_i;
	float x0 = -floor(w * 0.5);
	float x1 = x0 + w - 1.0;
	float y0 = -floor(eff_h * 0.5);
	float y1 = y0 + eff_h - 1.0;
	if (d.x >= x0 && d.x <= x1 && d.y >= y0 && d.y <= y1) {
		is_glint = (sq < 0.65) && (d.x == x0) && (d.y == y1);
		return true;
	}
	return false;
}


void fragment() {
	vec2 grid = max(pixel_grid_size, vec2(32.0, 32.0));
	vec2 cell = floor(UV * grid);
	vec2 px_pos = cell + vec2(0.5);

	float center_x = floor(grid.x * 0.5);
	float base_y = grid.y - 1.0;
	vec2 p = vec2(px_pos.x - center_x, base_y - px_pos.y);
	vec2 p_i = vec2(cell.x - center_x, (base_y - 1.0) - cell.y);

	float t = TIME + time_offset;
	float cannon_mask = 0.0;
	float whip_mask = 0.0;
	float whip_u = 0.0;
	float d_center = boss_sdf(p, t, cannon_mask, whip_mask, whip_u);
	if (d_center > 0.0) {
		discard;
	}

	float dm1 = 0.0;
	float dm2 = 0.0;
	float dm3 = 0.0;
	float d_r = boss_sdf(p + vec2(1.0, 0.0), t, dm1, dm2, dm3);
	float d_l = boss_sdf(p - vec2(1.0, 0.0), t, dm1, dm2, dm3);
	float d_u = boss_sdf(p + vec2(0.0, 1.0), t, dm1, dm2, dm3);
	float d_d = boss_sdf(p - vec2(0.0, 1.0), t, dm1, dm2, dm3);
	bool is_outline = (d_r > 0.0) || (d_l > 0.0) || (d_u > 0.0) || (d_d > 0.0);

	float sx;
	float sy;
	compute_effective_scale(sx, sy);
	float m = clamp(melt_amount, 0.0, 1.0);
	float air = smoothstep(0.0, 1.0, clamp(airborne_amount, 0.0, 1.0)) * (1.0 - m);
	float spider = smoothstep(0.0, 1.0, clamp(spider_lift, 0.0, 1.0)) * (1.0 - m);
	float lift_px = max(air * 11.0, spider * 10.0);
	float depth_px = max(-d_center, 0.0);

	// Analytical 3D dome & tubular whip normal for real-time PointLight2D lighting.
	vec2 sdf_grad = vec2(d_r - d_l, d_u - d_d);
	float grad_len = length(sdf_grad);
	vec2 grad_dir = grad_len > 0.0005 ? (sdf_grad / grad_len) : vec2(0.0, 0.25);
	float max_depth = mix(max(mix(22.0, 6.0, m) * min(sx, sy), 3.0), 6.0, whip_mask);
	float radial_t = clamp(1.0 - depth_px / max_depth, 0.0, 1.0);
	float slope_r = pow(radial_t, 0.80) * mix(0.86, 0.56, m);
	vec2 n_xy = grad_dir * slope_r + vec2(lean_x * 0.14 * (1.0 - whip_mask), 0.10 * (1.0 - m));
	float n_len2 = dot(n_xy, n_xy);
	if (n_len2 > 0.90) {
		n_xy *= sqrt(0.90 / n_len2);
		n_len2 = 0.90;
	}
	vec3 dome_normal = normalize(vec3(n_xy, sqrt(max(0.05, 1.0 - n_len2))));
	NORMAL_MAP = dome_normal * 0.5 + vec3(0.5);

	// Gelatinous palette ramp matching regular slime, with telegraph + Phase 2 sheen.
	vec3 col_mid = base_color.rgb;
	vec3 col_rim = clamp(mix(col_mid, vec3(1.0), 0.18), 0.0, 1.0);
	vec3 col_core = clamp(col_mid * vec3(0.64, 0.70, 0.76), 0.0, 1.0);
	vec3 col_abyss = clamp(col_mid * vec3(0.32, 0.36, 0.44), 0.0, 1.0);
	vec3 col_bottom = clamp(col_mid * vec3(0.68, 0.73, 0.82), 0.0, 1.0);
	vec3 col_spec = clamp(mix(col_mid, vec3(1.0, 1.0, 0.96), 0.82), 0.0, 1.0);
	vec3 col_bubble = clamp(mix(col_mid, vec3(1.0, 1.0, 0.98), 0.62), 0.0, 1.0);
	vec3 col_outline = outline_color.rgb;

	vec3 final_rgb;
	float final_alpha;

	if (is_outline) {
		final_rgb = col_outline;
		final_alpha = 1.0;
	} else {
		// 1. Translucent outer gel rim vs inner body (thinner rim along sleek whip strand).
		float rim_thresh = mix(3.4, 1.85, whip_mask);
		bool is_outer_rim = depth_px < rim_thresh;
		final_rgb = is_outer_rim ? col_rim : col_mid;
		final_alpha = is_outer_rim ? clamp(base_color.a - 0.05, 0.82, 0.92) : clamp(base_color.a, 0.88, 0.95);

		// Slimy gelatinous whip internal vein, wet specular ribbon & traveling kinetic pulse!
		if (whip_mask > 0.35) {
			bool is_whip_core = depth_px > 2.8;
			if (is_whip_core) {
				final_rgb = mix(final_rgb, col_core, 0.72 * whip_mask);
			}
			// Traveling luminous wave shooting down the whip toward the bulbous tip.
			float energy_wave = sin(whip_u * 9.5 - whip_wave_phase);
			if (energy_wave > 0.42) {
				vec3 surge_col = mix(telegraph_color.rgb, vec3(1.0, 0.98, 0.86), 0.35);
				final_rgb = mix(final_rgb, surge_col, whip_mask * (0.45 + 0.35 * telegraph_glow));
			}
			// Crisp wet glossy upper-left highlight streak along the stretched slime whip.
			float spec_align = dot(grad_dir, normalize(vec2(-0.55, 0.83)));
			if (spec_align > 0.56 && depth_px > 0.85 && depth_px < 2.2) {
				final_rgb = mix(final_rgb, col_spec, 0.82 * whip_mask);
			}
		}

		// Telegraph rim pulse for crisp combat readability.
		if (telegraph_glow > 0.02) {
			float pulse = 0.62 + 0.38 * sin(t * 14.0);
			if (is_outer_rim) {
				final_rgb = mix(final_rgb, telegraph_color.rgb, telegraph_glow * 0.48 * pulse);
			}
		}

		// Phase 2 iridescent/prismatic shifting gel sheen along the outer rim & curves.
		if (phase2_amount > 0.02 && m < 0.75) {
			float irid_band = sin((p.x * 0.12 - p.y * 0.14) + t * 4.2);
			if (irid_band > 0.45 && depth_px < 7.5) {
				vec3 prism = hsv_to_rgb(vec3(fract(t * 0.35 + (p.x + p.y) * 0.012), 0.52, 1.0));
				final_rgb = mix(final_rgb, prism, phase2_amount * 0.34 * (1.0 - m));
			}
		}

		// 2. Dense abyssal inner core lagging behind motion + pulsing on telegraphs.
		float lag_x = lean_x * 13.0 + sin(wobble_phase - 1.3) * wobble_amplitude * 1.8;
		float lag_y = mix(17.5 * sy + lift_px, 4.0, m) + sin(t * 1.9 - 0.7) * 0.9 * (1.0 - m);
		vec2 core_p = p - vec2(lag_x, lag_y);
		vec2 core_rad = vec2(17.5 * sx, max(12.2 * sy, 2.8));
		float d_core = sd_oval(core_p, core_rad);
		if (d_core < 0.0 && depth_px > 2.2 && whip_mask < 0.5) {
			final_rgb = mix(final_rgb, col_core, 0.78);
			final_alpha = min(final_alpha + 0.04, 0.97);

			float heart_pulse = 1.0 + 0.09 * sin(t * (4.5 + phase2_amount * 9.0));
			float d_abyss = sd_oval(core_p - vec2(0.0, 1.0), core_rad * 0.56 * heart_pulse);
			if (d_abyss < 0.0) {
				vec3 abyss_col = col_abyss;
				if (telegraph_glow > 0.02) {
					float tg_pulse = 0.55 + 0.45 * sin(t * 16.0);
					abyss_col = mix(abyss_col, telegraph_color.rgb * 1.15, telegraph_glow * 0.72 * tg_pulse);
				} else if (phase2_amount > 0.02) {
					float p2_pulse = 0.5 + 0.5 * sin(t * 9.0);
					abyss_col = mix(abyss_col, vec3(0.88, 0.25, 0.95), phase2_amount * 0.32 * p2_pulse);
				}
				final_rgb = mix(final_rgb, abyss_col, 0.85);
			}
		}

		// 3. Soft grounded bottom contact shading (fades out when spider-lifted or airborne).
		if (air < 0.5 && spider < 0.5 && p.y < max(8.0 * sy, 3.0) && whip_mask < 0.5) {
			float floor_fade = 1.0 - max(air, spider) * 2.0;
			final_rgb = mix(final_rgb, col_bottom, 0.48 * floor_fade);
		}

		// 4. Slime Launcher cannon interior bore & glowing charging bolus!
		float ext = clamp(cannon_extend, 0.0, 1.0) * (1.0 - m);
		if (ext > 0.08 && cannon_mask > 0.25) {
			vec2 c_base;
			vec2 c_tip;
			vec2 c_dir;
			compute_cannon_endpoints(sx, sy, lift_px, c_base, c_tip, c_dir);
			float tip_rad = mix(3.2, 7.6 + cannon_recoil * 2.6, ext);

			float d_bore = length(p - (c_tip + c_dir * 0.4)) - (tip_rad * 0.62);
			if (d_bore < 0.0) {
				vec3 bore_col = mix(col_outline * 0.45, telegraph_color.rgb * 1.05, 0.22 + cannon_charge * 0.72);
				final_rgb = mix(final_rgb, bore_col, 0.96);
				final_alpha = 0.99;
			} else if (cannon_charge > 0.05) {
				vec2 bolus_pos = mix(c_base + c_dir * 4.0, c_tip - c_dir * 4.5, smoothstep(0.0, 1.0, cannon_charge));
				if (length(p - bolus_pos) < 5.0 * ext) {
					final_rgb = mix(final_rgb, mix(telegraph_color.rgb, vec3(1.0), 0.40), 0.84);
				}
			}
		}

		// 5. Internal floating pixel bubbles (6 bubbles drifting inside the massive gel).
		if (depth_px > 2.4 && m < 0.82 && whip_mask < 0.5) {
			float ds = 1.0 - m * 0.85;
			vec2 b_pos[6];
			b_pos[0] = vec2(lag_x - 14.0 * sx + sin(t * 0.9 + 0.2) * 2.2 * ds, mix(12.0 * sy + lift_px, 3.0, m) + fract(t * 0.11 + 0.12) * 14.0 * sy * ds);
			b_pos[1] = vec2(lag_x + 15.0 * sx + cos(t * 1.05 + 1.4) * 2.0 * ds, mix(10.0 * sy + lift_px, 3.0, m) + fract(t * 0.09 + 0.55) * 15.0 * sy * ds);
			b_pos[2] = vec2(lag_x - 5.0 * sx + sin(t * 0.75 + 2.8) * 2.5 * ds, mix(8.0 * sy + lift_px, 2.5, m) + fract(t * 0.13 + 0.33) * 12.0 * sy * ds);
			b_pos[3] = vec2(lag_x + 7.5 * sx + cos(t * 0.88 + 4.1) * 1.8 * ds, mix(15.0 * sy + lift_px, 3.5, m) + fract(t * 0.12 + 0.78) * 11.0 * sy * ds);
			b_pos[4] = vec2(lag_x - 20.0 * sx + sin(t * 1.2 + 0.9) * 1.5 * ds, mix(6.0 * sy + lift_px, 2.0, m) + fract(t * 0.14 + 0.44) * 9.0 * sy * ds);
			b_pos[5] = vec2(lag_x + 21.0 * sx + cos(t * 1.15 + 2.3) * 1.5 * ds, mix(7.0 * sy + lift_px, 2.0, m) + fract(t * 0.10 + 0.88) * 9.0 * sy * ds);

			float b_vis = 1.0 - smoothstep(0.45, 0.82, m);
			for (int bi = 0; bi < 6; bi++) {
				vec2 b_cell = floor(b_pos[bi]);
				vec2 db = p_i - b_cell;
				if (bi < 2) {
					if (db.x >= 0.0 && db.x <= 1.0 && db.y >= 0.0 && db.y <= 1.0) {
						float hi = (db.x == 0.0 && db.y == 1.0) ? 1.0 : 0.48;
						final_rgb = mix(final_rgb, col_bubble, b_vis * 0.72 * hi);
					}
				} else if (db.x == 0.0 && db.y == 0.0) {
					final_rgb = mix(final_rgb, col_bubble, b_vis * 0.78);
				}
			}
		}

		// 6. Crisp quantized upper-left glossy specular crescent & droplet highlight.
		if (depth_px > 2.4 && m < 0.78 && whip_mask < 0.5) {
			float sp_sx = lean_x * 16.0 + sin(wobble_phase - 0.6) * wobble_amplitude * 1.6;
			vec2 spec_c = vec2(-13.5 * sx + sp_sx, 31.0 * sy + lift_px - cos(wobble_phase) * wobble_amplitude * 0.8);
			vec2 sp = p - spec_c;
			vec2 sp_rot = vec2(sp.x * 0.85 + sp.y * 0.52, -sp.x * 0.52 + sp.y * 0.85);
			float d_sp = sd_oval(sp_rot, vec2(6.8, 2.3));
			vec2 sp_dot = floor(spec_c + vec2(-8.2, -5.8));
			bool in_dot = (abs(p_i.x - sp_dot.x) <= 0.5 && abs(p_i.y - sp_dot.y) <= 0.5);
			if (d_sp <= 0.0 || in_dot) {
				float sv = 1.0 - smoothstep(0.42, 0.78, m);
				final_rgb = mix(final_rgb, col_spec, 0.84 * sv);
				final_alpha = mix(final_alpha, 0.98, 0.60 * sv);
			}
		}

		// 7. Procedural Bite Maw (dark cavity lined with pixel-snapped translucent jelly fangs).
		float maw = clamp(maw_open, 0.0, 1.0) * (1.0 - m);
		float chomp = clamp(maw_chomp, 0.0, 1.0) * (1.0 - m);
		if ((maw > 0.04 || chomp > 0.04) && depth_px > 1.2) {
			float fdir = abs(facing_dir) > 0.05 ? sign(facing_dir) : 1.0;
			vec2 maw_c = vec2(fdir * (16.5 * sx) + lean_x * 11.0, (14.5 * sy) + lift_px);
			vec2 mp = p - maw_c;
			float maw_w = mix(11.0, 14.5, max(maw, chomp));
			float maw_h = max(maw * 10.5 * (1.0 - chomp * 0.82), chomp * 2.2);
			float d_maw = sd_oval(mp, vec2(maw_w, max(maw_h, 1.2)));

			if (d_maw < 0.0) {
				vec3 cavity_col = mix(vec3(0.08, 0.02, 0.05), vec3(0.24, 0.04, 0.08), clamp(mp.y / max(maw_h, 1.0) * 0.5 + 0.5, 0.0, 1.0));
				final_rgb = cavity_col;
				final_alpha = 0.98;

				if (maw > 0.15) {
					float fang_period = 5.0;
					float local_fx = mp.x + maw_w;
					float tooth_idx = floor(local_fx / fang_period);
					float tooth_u = fract(local_fx / fang_period) - 0.5;
					float fang_len = mix(3.8, 5.2, fract(tooth_idx * 0.37)) * smoothstep(0.15, 0.5, maw);
					float edge_env = 1.0 - clamp(abs(mp.x) / max(maw_w, 1.0), 0.0, 1.0);
					float upper_jaw_y = maw_h * sqrt(max(edge_env, 0.05));
					float lower_jaw_y = -upper_jaw_y;

					float upper_tip = upper_jaw_y - fang_len * max(0.0, 1.0 - abs(tooth_u) * 2.6);
					float lower_tip = lower_jaw_y + (fang_len * 0.82) * max(0.0, 1.0 - abs(fract((local_fx + 2.5) / fang_period) - 0.5) * 2.6);
					bool in_upper_fang = (mp.y >= upper_tip && mp.y <= upper_jaw_y + 0.8);
					bool in_lower_fang = (mp.y <= lower_tip && mp.y >= lower_jaw_y - 0.8);
					if (in_upper_fang || in_lower_fang) {
						vec3 fang_col = mix(col_spec, vec3(1.0, 0.94, 0.94), 0.65);
						final_rgb = fang_col;
						final_alpha = 0.96;
					}
				}
			} else if (d_maw < 1.35) {
				final_rgb = col_outline;
				final_alpha = 1.0;
			}
		}

		// 8. Uncanny Shifting Eye Cluster (1 larger central eye + 4 drifting satellite eyes).
		if (depth_px > 1.6 && m < 0.86 && whip_mask < 0.6) {
			float fdir = clamp(facing_dir, -1.0, 1.0);
			float eye_fade = 1.0 - smoothstep(0.40, 0.86, m);
			float sq = clamp(eye_squint, 0.0, 1.0);
			float jitter = phase2_amount * sin(t * 24.0) * 0.65;

			vec2 cluster_c = vec2(
				fdir * 6.5 + lean_x * 12.0 + look_offset.x * 4.5 + jitter,
				mix(22.5 * sy + lift_px, 4.2, smoothstep(0.0, 0.85, m)) - look_offset.y * 3.0
			);
			cluster_c.y += maw * 5.2;

			vec2 eye_centers[5];
			eye_centers[0] = floor(cluster_c + vec2(0.0, 1.5 + sin(t * 2.2) * 0.7) + vec2(0.5));
			eye_centers[1] = floor(cluster_c + vec2(-9.0 + sin(t * 1.7 + 0.5) * 1.1, -1.0 + cos(t * 2.0) * 0.9) + vec2(0.5));
			eye_centers[2] = floor(cluster_c + vec2(8.5 + cos(t * 1.9 + 1.2) * 1.1, -0.5 + sin(t * 2.3) * 0.8) + vec2(0.5));
			eye_centers[3] = floor(cluster_c + vec2(-4.5 + cos(t * 2.4 + 2.1) * 1.0, 7.2 + sin(t * 1.8) * 0.8) + vec2(0.5));
			eye_centers[4] = floor(cluster_c + vec2(5.2 + sin(t * 2.1 + 3.0) * 1.0, 6.5 + cos(t * 1.9) * 0.8) + vec2(0.5));

			bool hit_eye = false;
			bool hit_glint = false;
			bool is_main_eye = false;

			bool g0 = false;
			if (in_eye_box(p_i, eye_centers[0], 4.0, 4.0, sq, g0)) {
				hit_eye = true;
				hit_glint = g0;
				is_main_eye = true;
			}
			for (int ei = 1; ei < 5; ei++) {
				if (hit_eye) {
					break;
				}
				bool ge = false;
				float ew = (ei <= 2) ? 3.0 : 2.0;
				float eh = (ei <= 2) ? 3.0 : 2.0;
				if (in_eye_box(p_i, eye_centers[ei], ew, eh, sq, ge)) {
					hit_eye = true;
					hit_glint = ge;
				}
			}

			if (hit_eye) {
				vec3 eye_dark = mix(col_outline * 0.45, vec3(0.03, 0.04, 0.06), 0.78);
				vec3 glint_col = vec3(0.98, 1.0, 0.98);
				if (telegraph_glow > 0.25) {
					glint_col = mix(glint_col, telegraph_color.rgb * 1.2, telegraph_glow * 0.75);
				} else if (phase2_amount > 0.1 && is_main_eye) {
					glint_col = mix(glint_col, vec3(1.0, 0.55, 0.95), phase2_amount * 0.55);
				}
				vec3 eye_rgb = hit_glint ? glint_col : eye_dark;
				final_rgb = mix(final_rgb, eye_rgb, eye_fade);
				final_alpha = mix(final_alpha, 0.99, eye_fade);
			}
		}

		// Brief crisp hit flash.
		if (hurt_flash > 0.01) {
			final_rgb = mix(final_rgb, vec3(1.0, 0.96, 0.98), clamp(hurt_flash, 0.0, 1.0) * 0.72);
		}
	}

	COLOR = vec4(final_rgb * v_canvas_tint.rgb, final_alpha * v_canvas_tint.a);
}


void light() {
	float ndl = dot(NORMAL, LIGHT_DIRECTION);
	float wrapped_ndl = clamp(ndl * 0.72 + 0.28, 0.0, 1.0);
	float stepped_diffuse = (floor(wrapped_ndl * 3.99) + 0.5) / 4.0;
	stepped_diffuse = mix(0.24, 0.92, stepped_diffuse);

	vec3 half_vec = normalize(LIGHT_DIRECTION + vec3(0.0, 0.0, 1.0));
	float spec_pow = pow(max(dot(NORMAL, half_vec), 0.0), 28.0);
	float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float spec_mask = smoothstep(0.16, 0.36, luma);
	float spec_step = (step(0.54, spec_pow) * 0.26 + step(0.82, spec_pow) * 0.28) * spec_mask;

	vec3 lit_rgb = (COLOR.rgb * stepped_diffuse + vec3(spec_step)) * LIGHT_COLOR.rgb * LIGHT_ENERGY;
	LIGHT = vec4(lit_rgb, LIGHT_COLOR.a);
}
