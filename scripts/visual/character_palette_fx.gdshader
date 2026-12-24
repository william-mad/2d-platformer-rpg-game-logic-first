shader_type canvas_item;

// Unified Lit Pixel-Art Palette Customization, Monotonic Ramp & Outline Shadow
// Harmony, & Animated Color-FX Shader.
// Compatible with Godot 4.6.2 GL Compatibility (gles3) and preserves
// CanvasTexture normal-map 2D lighting (intentionally shaded; no `unshaded`).

// Up to 4 customizable color zones per character.
// Source colors are organized Light -> Mid -> Shadow (active when .a > 0.5).
// zoneX_ref: canonical base/midtone RGB for target recoloring.
// zoneX_luma: x = shadow_luma (min), y = light_luma (max), z = ref_luma, w = active.
// zoneX_hsv: x = hue_shift [-0.5..0.5], y = sat_shift [-1..1], z = val_shift [-1..1],
//            w = mode (0 = off, 1 = hsv_shift, 2 = target_recolor + hsv_offset).
// zoneX_target: rgb = target swatch color (mode 2), a = blend strength [0..1].
uniform vec4 zone_tolerances = vec4(0.068, 0.068, 0.068, 0.058);

uniform vec4 zone0_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_ref : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 zone0_luma = vec4(0.2, 0.85, 0.5, 0.0);
uniform vec4 zone0_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

uniform vec4 zone1_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_ref : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 zone1_luma = vec4(0.2, 0.85, 0.5, 0.0);
uniform vec4 zone1_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

uniform vec4 zone2_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_ref : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 zone2_luma = vec4(0.2, 0.85, 0.5, 0.0);
uniform vec4 zone2_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

uniform vec4 zone3_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_ref : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 zone3_luma = vec4(0.2, 0.85, 0.5, 0.0);
uniform vec4 zone3_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

// Unified Light-Consistent & Player-Controlled Shadow Harmony.
// shadow_mode: 0 = off (raw per-zone), 1 = light-synced consistent shadow across all zones & outlines,
//              2 = player-chosen custom shadow color across all zones & outlines.
uniform float shadow_mode : hint_range(0.0, 2.0) = 1.0;
uniform vec4 shadow_color : source_color = vec4(0.176, 0.153, 0.298, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.54;
// shadow_tuning: x = hue_offset [-0.5..0.5], y = sat_offset [-1..1]
uniform vec2 shadow_tuning = vec2(0.0, 0.0);
// Scene or preview key light color (auto-synced to WorldTime day/dusk/night).
uniform vec4 light_key_color : source_color = vec4(1.0, 0.965, 0.886, 1.0);

// Unified Damage Flash (replaces standalone character_damage_flash.gdshader).
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.14, 0.08, 1.0);

// Special-Effect uniforms animatable by gameplay states or AnimationPlayer.
uniform float fx_aura_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fx_aura_color : source_color = vec4(0.14, 0.92, 0.72, 1.0);

uniform float fx_element_tint_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fx_element_color : source_color = vec4(1.0, 0.56, 0.16, 1.0);

uniform float fx_shimmer_amount : hint_range(0.0, 1.0) = 0.0;
uniform float fx_shimmer_speed : hint_range(0.1, 12.0) = 3.2;

uniform float fx_ghost_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fx_ghost_color : source_color = vec4(0.46, 0.88, 1.0, 1.0);

varying vec4 v_canvas_tint;


void vertex() {
	v_canvas_tint = COLOR;
}


vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-5;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}


vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}


vec3 derive_light_consistent_shadow(vec3 key_light_rgb, float hue_offset, float sat_offset) {
	vec3 lh = rgb_to_hsv(key_light_rgb);
	float warmth = clamp((key_light_rgb.r - key_light_rgb.b) * 0.5 + 0.5, 0.0, 1.0);
	float base_h = fract(mix(0.68, 0.72, warmth) + (lh.x - 0.11) * 0.12 * lh.y);
	float out_h = fract(base_h + hue_offset);
	float base_s = clamp(mix(0.36, 0.52, warmth) + lh.y * 0.14, 0.24, 0.76);
	float out_s = clamp(base_s + sat_offset * 0.55, 0.0, 0.92);
	float out_v = clamp(mix(0.24, 0.34, warmth), 0.18, 0.42);
	return hsv_to_rgb(vec3(out_h, out_s, out_v));
}


vec3 resolve_shadow_color(vec3 key_light_rgb) {
	if (shadow_mode > 1.5) {
		vec3 sh = rgb_to_hsv(shadow_color.rgb);
		float out_h = fract(sh.x + shadow_tuning.x);
		float out_s = clamp(sh.y + shadow_tuning.y * 0.65, 0.0, 0.96);
		float out_v = clamp(sh.z, 0.12, 0.52);
		return hsv_to_rgb(vec3(out_h, out_s, out_v));
	}
	return derive_light_consistent_shadow(key_light_rgb, shadow_tuning.x, shadow_tuning.y);
}


float zone_min_dist(vec3 rgb, vec4 s0, vec4 s1, vec4 s2, vec4 s3) {
	float d = 10.0;
	if (s0.a > 0.5) {
		d = min(d, length(rgb - s0.rgb));
	}
	if (s1.a > 0.5) {
		d = min(d, length(rgb - s1.rgb));
	}
	if (s2.a > 0.5) {
		d = min(d, length(rgb - s2.rgb));
	}
	if (s3.a > 0.5) {
		d = min(d, length(rgb - s3.rgb));
	}
	return d;
}


vec3 apply_zone_transform(
	vec3 src_rgb,
	vec4 luma_bounds,
	float light_t,
	vec4 hsv_ctrl,
	vec4 target_col
) {
	float mode = hsv_ctrl.w;
	if (mode < 0.5) {
		return src_rgb;
	}

	vec3 src_hsv = rgb_to_hsv(src_rgb);
	float h_shift = hsv_ctrl.x;
	float s_shift = hsv_ctrl.y;
	float v_shift = hsv_ctrl.z;
	float clamped_t = clamp(light_t, 0.0, 1.0);
	float min_luma = luma_bounds.x;
	float max_luma = luma_bounds.y;
	float ref_luma = luma_bounds.z;
	float ref_t = clamp((ref_luma - min_luma) / max(max_luma - min_luma, 0.06), 0.0, 1.0);

	if (mode > 1.5 && target_col.a > 0.001) {
		// Perceptually monotonic target-color replacement: guarantees strict
		// Highlight > Midtone > Shadow > Zone Outline darkness ordering within
		// the same area regardless of target brightness or hue.
		vec3 tgt_hsv = rgb_to_hsv(target_col.rgb);
		float out_h = fract(tgt_hsv.x + h_shift);
		float base_s = tgt_hsv.y;
		float base_v = tgt_hsv.z;
		float out_s;
		float out_v;

		if (clamped_t > ref_t + 0.001) {
			// Highlight steps above the zone's base midtone stay visibly brighter & crisper.
			float hi_t = clamp((clamped_t - ref_t) / max(1.0 - ref_t, 0.08), 0.0, 1.0);
			float hi_cap = min(max(base_v + 0.20, mix(base_v, 1.0, 0.60)), 1.0);
			out_v = mix(base_v, hi_cap, hi_t);
			out_s = base_s * mix(1.0, 0.56, hi_t);
		} else {
			// Shadow & zone-outline steps below the base midtone descend cleanly and monotonically.
			float lo_t = clamp(clamped_t / max(ref_t, 0.08), 0.0, 1.0);
			float natural_floor = clamp(min_luma / max(ref_luma, 0.08), 0.16, 0.62);
			out_v = base_v * mix(natural_floor, 1.0, pow(lo_t, 0.92));
			out_s = clamp(base_s * mix(1.16, 1.0, lo_t), 0.0, 1.0);
		}

		// Optional fine-tune HSV sliders on top of target color (preserve monotonicity).
		if (s_shift >= 0.0) {
			out_s = clamp(out_s + s_shift * (1.0 - out_s * 0.4), 0.0, 1.0);
		} else {
			out_s = out_s * clamp(1.0 + s_shift, 0.0, 1.0);
		}
		if (v_shift >= 0.0) {
			out_v = clamp(out_v * (1.0 + v_shift * 0.72) + v_shift * 0.18 * (0.35 + 0.65 * clamped_t), 0.03, 1.0);
		} else {
			out_v = clamp(out_v * clamp(1.0 + v_shift * 0.80, 0.14, 1.0), 0.02, 1.0);
		}

		vec3 replaced = hsv_to_rgb(vec3(out_h, out_s, out_v));
		return mix(src_rgb, replaced, clamp(target_col.a, 0.0, 1.0));
	}

	// Mode 1: Contrast-preserving HSV shift (handles both chromatic and achromatic ramps).
	float out_h = fract(src_hsv.x + h_shift);
	float out_s = src_hsv.y;
	if (src_hsv.y < 0.08) {
		out_h = fract(h_shift);
		float auto_sat = (abs(h_shift) > 0.005 && s_shift >= -0.01) ? 0.44 : 0.0;
		out_s = clamp(max(auto_sat, 0.0) + s_shift * 0.85, 0.0, 1.0);
	} else {
		if (s_shift >= 0.0) {
			out_s = clamp(src_hsv.y + s_shift * (1.0 - src_hsv.y * 0.35), 0.0, 1.0);
		} else {
			out_s = src_hsv.y * clamp(1.0 + s_shift, 0.0, 1.0);
		}
	}

	float out_v;
	if (v_shift >= 0.0) {
		out_v = clamp(src_hsv.z * (1.0 + v_shift * 0.85) + v_shift * 0.20 * (0.35 + 0.65 * clamped_t), 0.03, 1.0);
	} else {
		out_v = clamp(src_hsv.z * clamp(1.0 + v_shift * 0.85, 0.14, 1.0), 0.02, 1.0);
	}

	return hsv_to_rgb(vec3(out_h, out_s, out_v));
}


vec3 apply_consistent_shadow(vec3 rgb, float light_t, vec3 eff_shadow, float strength, float mask) {
	// Strictly monotonic shadow harmonization: shifts shadow hue/saturation cleanly
	// along the shortest arc toward eff_shadow and ONLY darkens shadows (never lifts
	// dark pixels brighter than lighter steps in the same area).
	float clamped_t = clamp(light_t, 0.0, 1.0);
	float s_amt = clamp(strength, 0.0, 1.0) * clamp(mask, 0.0, 1.0);
	if (s_amt <= 0.001) {
		return rgb;
	}
	vec3 col_hsv = rgb_to_hsv(rgb);
	vec3 shd_hsv = rgb_to_hsv(eff_shadow);
	vec3 lgt_hsv = rgb_to_hsv(light_key_color.rgb);

	float shadow_w = pow(1.0 - clamped_t, 1.25) * s_amt;
	float light_w = pow(clamped_t, 1.35) * s_amt;

	float shd_dh = fract(shd_hsv.x - col_hsv.x + 0.5) - 0.5;
	float lgt_dh = fract(lgt_hsv.x - col_hsv.x + 0.5) - 0.5;
	float hue_pull = shadow_w * mix(0.68, 0.92, clamp(1.0 - col_hsv.y, 0.0, 1.0));
	float out_h = fract(col_hsv.x + shd_dh * hue_pull + lgt_dh * (light_w * 0.14 * lgt_hsv.y));

	float target_shd_s = clamp(mix(col_hsv.y, max(shd_hsv.y, col_hsv.y * 0.85), 0.72), 0.0, 0.96);
	float out_s = mix(col_hsv.y, target_shd_s, shadow_w);

	float darken_factor = mix(1.0, mix(0.76, 0.90, clamp(shd_hsv.z * 2.0, 0.0, 1.0)), shadow_w);
	float lift_factor = mix(1.0, 1.06, light_w * 0.45);
	float out_v = clamp(col_hsv.z * darken_factor * lift_factor, 0.02, 1.0);

	return hsv_to_rgb(vec3(out_h, out_s, out_v));
}


vec3 apply_outline_shadow_rule(vec3 rgb, float src_luma, vec3 eff_shadow, float strength) {
	// Maintains the consistent shadow color rule on dark ink & silhouette outlines
	// (#000000, #0E0B0B, #1B1B1B, #0E100E, #121412) while capping brightness strictly
	// darker than every zone's shadow so crisp pixel-art outlines never wash out.
	vec3 shd_hsv = rgb_to_hsv(eff_shadow);
	float outline_v = clamp(max(src_luma * 1.12, 0.055), 0.055, 0.165);
	float outline_s = clamp(shd_hsv.y * 0.85, 0.14, 0.74);
	vec3 harmonized_ink = hsv_to_rgb(vec3(shd_hsv.x, outline_s, outline_v));
	float ink_mix = clamp(strength * (shadow_mode > 1.5 ? 0.88 : 0.68), 0.0, 0.90);
	return mix(rgb, harmonized_ink, ink_mix);
}


void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	NORMAL_MAP = texture(NORMAL_TEXTURE, UV).rgb;

	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 uv_l = UV + vec2(-px.x, 0.0);
	vec2 uv_r = UV + vec2(px.x, 0.0);
	vec2 uv_u = UV + vec2(0.0, -px.y);
	vec2 uv_d = UV + vec2(0.0, px.y);

	if (tex.a < 0.1) {
		// Crisp 1px outer pixel-art mana aura on sides & crown (never peeks upward
		// into an upper sprite-sheet row's feet at y=0).
		if (fx_aura_amount > 0.001) {
			float a_left = (uv_l.x >= 0.0 && uv_l.x <= 1.0 && uv_l.y >= 0.0 && uv_l.y <= 1.0) ? texture(TEXTURE, uv_l).a : 0.0;
			float a_right = (uv_r.x >= 0.0 && uv_r.x <= 1.0 && uv_r.y >= 0.0 && uv_r.y <= 1.0) ? texture(TEXTURE, uv_r).a : 0.0;
			float a_down = (uv_d.x >= 0.0 && uv_d.x <= 1.0 && uv_d.y >= 0.0 && uv_d.y <= 1.0) ? texture(TEXTURE, uv_d).a : 0.0;
			float neighbor_opaque = max(max(a_left, a_right), a_down);
			if (neighbor_opaque > 0.5) {
				float pulse = 0.78 + 0.22 * sin(TIME * 7.5 + UV.y * 16.0);
				float aura_alpha = clamp(fx_aura_amount * pulse, 0.0, 1.0) * v_canvas_tint.a;
				vec3 aura_rgb = fx_aura_color.rgb * 1.24 * v_canvas_tint.rgb;
				COLOR = vec4(aura_rgb, aura_alpha);
			} else {
				COLOR = vec4(0.0);
			}
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		// 1. Closest-match zone detection across organized Light -> Mid -> Shadow ramps (0..3).
		vec3 work_rgb = tex.rgb;
		float src_luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		float best_dist = 10.0;
		int matched_zone = -1;
		bool shadows_enabled = shadow_mode > 0.5 && shadow_strength > 0.001;

		if (zone0_hsv.w > 0.5 || (shadows_enabled && zone0_luma.w > 0.5)) {
			float d0 = zone_min_dist(tex.rgb, zone0_src0, zone0_src1, zone0_src2, zone0_src3);
			if (d0 <= zone_tolerances.x && d0 < best_dist) {
				best_dist = d0;
				matched_zone = 0;
			}
		}
		if (zone1_hsv.w > 0.5 || (shadows_enabled && zone1_luma.w > 0.5)) {
			float d1 = zone_min_dist(tex.rgb, zone1_src0, zone1_src1, zone1_src2, zone1_src3);
			if (d1 <= zone_tolerances.y && d1 < best_dist) {
				best_dist = d1;
				matched_zone = 1;
			}
		}
		if (zone2_hsv.w > 0.5 || (shadows_enabled && zone2_luma.w > 0.5)) {
			float d2 = zone_min_dist(tex.rgb, zone2_src0, zone2_src1, zone2_src2, zone2_src3);
			if (d2 <= zone_tolerances.z && d2 < best_dist) {
				best_dist = d2;
				matched_zone = 2;
			}
		}
		if (zone3_hsv.w > 0.5 || (shadows_enabled && zone3_luma.w > 0.5)) {
			float d3 = zone_min_dist(tex.rgb, zone3_src0, zone3_src1, zone3_src2, zone3_src3);
			if (d3 <= zone_tolerances.w && d3 < best_dist) {
				best_dist = d3;
				matched_zone = 3;
			}
		}

		vec4 matched_luma = vec4(0.15, 0.85, 0.5, 0.0);
		float matched_light_t = 0.5;
		bool zone_was_recolored = false;
		if (matched_zone == 0) {
			matched_luma = zone0_luma;
			matched_light_t = clamp((src_luma - matched_luma.x) / max(matched_luma.y - matched_luma.x, 0.06), 0.0, 1.0);
			zone_was_recolored = zone0_hsv.w > 0.5;
			work_rgb = apply_zone_transform(tex.rgb, matched_luma, matched_light_t, zone0_hsv, zone0_target);
		} else if (matched_zone == 1) {
			matched_luma = zone1_luma;
			matched_light_t = clamp((src_luma - matched_luma.x) / max(matched_luma.y - matched_luma.x, 0.06), 0.0, 1.0);
			zone_was_recolored = zone1_hsv.w > 0.5;
			work_rgb = apply_zone_transform(tex.rgb, matched_luma, matched_light_t, zone1_hsv, zone1_target);
		} else if (matched_zone == 2) {
			matched_luma = zone2_luma;
			matched_light_t = clamp((src_luma - matched_luma.x) / max(matched_luma.y - matched_luma.x, 0.06), 0.0, 1.0);
			zone_was_recolored = zone2_hsv.w > 0.5;
			work_rgb = apply_zone_transform(tex.rgb, matched_luma, matched_light_t, zone2_hsv, zone2_target);
		} else if (matched_zone == 3) {
			matched_luma = zone3_luma;
			matched_light_t = clamp((src_luma - matched_luma.x) / max(matched_luma.y - matched_luma.x, 0.06), 0.0, 1.0);
			zone_was_recolored = zone3_hsv.w > 0.5;
			work_rgb = apply_zone_transform(tex.rgb, matched_luma, matched_light_t, zone3_hsv, zone3_target);
		}

		// 1b. Unified Shadow Harmony across ALL areas AND outlines (both zone sel-out
		//     outlines, outer silhouette borders, and dark ink outlines #000000/#0E0B0B/#1B1B1B/#0E100E).
		if (shadows_enabled) {
			vec3 eff_shadow = resolve_shadow_color(light_key_color.rgb);
			float edge_a_l = (uv_l.x >= 0.0 && uv_l.x <= 1.0 && uv_l.y >= 0.0 && uv_l.y <= 1.0) ? texture(TEXTURE, uv_l).a : 0.0;
			float edge_a_r = (uv_r.x >= 0.0 && uv_r.x <= 1.0 && uv_r.y >= 0.0 && uv_r.y <= 1.0) ? texture(TEXTURE, uv_r).a : 0.0;
			float edge_a_u = (uv_u.x >= 0.0 && uv_u.x <= 1.0 && uv_u.y >= 0.0 && uv_u.y <= 1.0) ? texture(TEXTURE, uv_u).a : 0.0;
			float edge_a_d = (uv_d.x >= 0.0 && uv_d.x <= 1.0 && uv_d.y >= 0.0 && uv_d.y <= 1.0) ? texture(TEXTURE, uv_d).a : 0.0;
			bool is_silhouette_edge = min(min(edge_a_l, edge_a_r), min(edge_a_u, edge_a_d)) < 0.5;

			if (is_silhouette_edge && src_luma < 0.32 && matched_zone >= 0 && matched_light_t > 0.75) {
				// Dark silhouette-border pixel that shares a hex with another area's lit fill
				// (e.g. #794100 hair outline on player_walk): keep it as a crisp dark outline
				// following the consistent shadow rule rather than taking bright fill colors.
				work_rgb = apply_outline_shadow_rule(tex.rgb * 0.42, min(src_luma * 0.42, 0.12), eff_shadow, shadow_strength);
			} else if (matched_zone >= 0) {
				// Apply consistent shadow harmony to recolored zones, dark zone outlines,
				// or all zones when player explicitly controls Custom Shadow.
				if (zone_was_recolored || shadow_mode > 1.5 || matched_light_t < 0.28) {
					float zone_mask = (zone_was_recolored || shadow_mode > 1.5) ? 1.0 : 0.72;
					work_rgb = apply_consistent_shadow(work_rgb, matched_light_t, eff_shadow, shadow_strength, zone_mask);
				}
			} else if (src_luma < 0.145) {
				// Dark ink & border outlines (#000000, #0E0B0B, #1B1B1B, #0E100E, #121412):
				// maintain the consistent shadow color rule while staying strictly darkest.
				work_rgb = apply_outline_shadow_rule(work_rgb, src_luma, eff_shadow, shadow_strength);
			} else if (src_luma < 0.50) {
				// Unmapped colored sel-out outlines & mid-dark shadows (e.g. #735C38 skin outline):
				// harmonize cleanly into the shadow family without brightening or affecting sunlit skin.
				float sel_t = clamp((src_luma - 0.145) / 0.355, 0.0, 1.0);
				float sel_mask = (shadow_mode > 1.5 ? 0.85 : 0.65) * (1.0 - smoothstep(0.32, 0.50, src_luma));
				work_rgb = apply_consistent_shadow(work_rgb, sel_t * 0.35, eff_shadow, shadow_strength, sel_mask);
			}
		}

		float luma = dot(work_rgb, vec3(0.299, 0.587, 0.114));
		float non_outline = smoothstep(0.05, 0.24, luma);
		float out_alpha = tex.a;

		// 2. Elemental Spell Cast highlight-ramp tint (Earth / Fire / Arcane).
		if (fx_element_tint_amount > 0.001) {
			vec3 elem_ramp = fx_element_color.rgb * mix(0.62, 1.38, luma);
			vec3 elem_mix = mix(work_rgb, elem_ramp, 0.72 * non_outline);
			work_rgb = mix(work_rgb, elem_mix, clamp(fx_element_tint_amount, 0.0, 1.0));
		}

		// 3. Animated Shimmer / Sheen Sweep (Awakening, Level-Up, Special Release).
		if (fx_shimmer_amount > 0.001) {
			float wave_phase = (UV.x * 3.4 - UV.y * 4.8) + TIME * fx_shimmer_speed;
			float sheen_band = pow(0.5 + 0.5 * sin(wave_phase * 3.14159265), 4.0);
			vec3 prismatic = hsv_to_rgb(vec3(fract(TIME * 0.42 + UV.y * 1.4 - UV.x * 0.8), 0.42, 1.0));
			vec3 sheen_tint = mix(vec3(1.0, 0.96, 0.82), prismatic, 0.45);
			vec3 shimmered = work_rgb + sheen_tint * (0.24 + 0.68 * sheen_band);
			work_rgb = mix(work_rgb, shimmered, clamp(fx_shimmer_amount, 0.0, 1.0) * non_outline);
		}

		// 4. Crisp 1px Inner Rim Mana Aura & Energy Pulse.
		if (fx_aura_amount > 0.001) {
			float a_l = (uv_l.x >= 0.0 && uv_l.x <= 1.0 && uv_l.y >= 0.0 && uv_l.y <= 1.0) ? texture(TEXTURE, uv_l).a : 0.0;
			float a_r = (uv_r.x >= 0.0 && uv_r.x <= 1.0 && uv_r.y >= 0.0 && uv_r.y <= 1.0) ? texture(TEXTURE, uv_r).a : 0.0;
			float a_u = (uv_u.x >= 0.0 && uv_u.x <= 1.0 && uv_u.y >= 0.0 && uv_u.y <= 1.0) ? texture(TEXTURE, uv_u).a : 0.0;
			float a_d = (uv_d.x >= 0.0 && uv_d.x <= 1.0 && uv_d.y >= 0.0 && uv_d.y <= 1.0) ? texture(TEXTURE, uv_d).a : 0.0;
			float min_neighbor = min(min(a_l, a_r), min(a_u, a_d));
			float is_rim = 1.0 - step(0.5, min_neighbor);
			float pulse = 0.82 + 0.18 * sin(TIME * 7.5);
			work_rgb = mix(work_rgb, fx_aura_color.rgb * 1.22, is_rim * fx_aura_amount * 0.88 * pulse);
			work_rgb += fx_aura_color.rgb * (fx_aura_amount * 0.14 * pulse * smoothstep(0.14, 0.86, luma));
		}

		// 5. Translucent Arcane Ghost Tint (Mana Clones / Phantom States).
		if (fx_ghost_amount > 0.001) {
			float ghost_pulse = 0.86 + 0.14 * sin(TIME * 4.2 + UV.y * 22.0);
			vec3 ghost_rgb = mix(work_rgb, fx_ghost_color.rgb * mix(0.55, 1.20, luma), 0.44)
				+ fx_ghost_color.rgb * (0.12 * ghost_pulse * non_outline);
			work_rgb = mix(work_rgb, ghost_rgb, clamp(fx_ghost_amount, 0.0, 1.0));
			out_alpha *= mix(1.0, 0.80 * ghost_pulse, clamp(fx_ghost_amount, 0.0, 1.0));
		}

		// 6. Preserve scene/room modulate (e.g. dark room silhouettes).
		vec3 base_lit = work_rgb * v_canvas_tint.rgb;
		out_alpha *= v_canvas_tint.a;

		// 7. Folded Damage Flash (overrides dark-room tint cleanly just like legacy damage flash).
		if (flash_amount > 0.001) {
			float tex_luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			vec3 flash_detail = flash_color.rgb * mix(0.78, 1.18, tex_luma);
			vec3 flash_rgb = flash_detail * tex.a;
			base_lit = mix(base_lit, flash_rgb, clamp(flash_amount, 0.0, 1.0));
		}

		COLOR = vec4(base_lit, out_alpha);
	}
}


void light() {
	float ndl = max(dot(NORMAL, LIGHT_DIRECTION), 0.0);
	vec3 direct_lit = LIGHT_COLOR.rgb * COLOR.rgb * LIGHT_ENERGY * ndl;
	if (shadow_mode > 0.5 && shadow_strength > 0.001 && flash_amount < 0.5) {
		// Consistent shadow wrap on the normal-mapped shadow side of any 2D light,
		// harmonized directly with LIGHT_COLOR (Light Sync) or player shadow_color (Custom).
		float light_luma = dot(LIGHT_COLOR.rgb, vec3(0.299, 0.587, 0.114));
		float max_chan = max(max(LIGHT_COLOR.r, LIGHT_COLOR.g), LIGHT_COLOR.b);
		vec3 norm_light = max_chan > 0.001 ? clamp(LIGHT_COLOR.rgb / max_chan, 0.0, 1.0) : light_key_color.rgb;
		vec3 light_shadow = resolve_shadow_color(norm_light);
		float shadow_side = (1.0 - ndl) * smoothstep(0.0, 0.35, light_luma);
		vec3 wrap_shadow = COLOR.rgb * light_shadow * LIGHT_ENERGY * shadow_side * (0.28 * shadow_strength);
		LIGHT = vec4(direct_lit + wrap_shadow, LIGHT_COLOR.a);
	} else {
		LIGHT = vec4(direct_lit, LIGHT_COLOR.a);
	}
}
