shader_type canvas_item;

// Unified Lit Pixel-Art Palette Customization & Animated Color-FX Shader.
// Compatible with Godot 4.6.2 GL Compatibility (gles3) and preserves
// CanvasTexture normal-map 2D lighting (intentionally shaded; no `unshaded`).

// Up to 4 customizable color zones per character.
// Each zone matches up to 4 source ramp colors (active when .a > 0.5).
// zoneX_hsv: x = hue_shift [-0.5..0.5], y = sat_shift [-1..1], z = val_shift [-1..1],
//            w = mode (0 = off, 1 = hsv_shift, 2 = target_recolor + hsv_offset).
// zoneX_target: rgb = target swatch color (mode 2), a = blend strength [0..1].
uniform vec4 zone_tolerances = vec4(0.068, 0.068, 0.068, 0.058);

uniform vec4 zone0_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone0_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

uniform vec4 zone1_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone1_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

uniform vec4 zone2_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone2_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

uniform vec4 zone3_src0 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_src1 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_src2 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_src3 : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_hsv = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 zone3_target : source_color = vec4(1.0, 1.0, 1.0, 0.0);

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


vec3 apply_zone_transform(vec3 src_rgb, vec3 ref_rgb, vec4 hsv_ctrl, vec4 target_col) {
	float mode = hsv_ctrl.w;
	if (mode < 0.5) {
		return src_rgb;
	}

	vec3 src_hsv = rgb_to_hsv(src_rgb);
	vec3 ref_hsv = rgb_to_hsv(ref_rgb);
	float h_shift = hsv_ctrl.x;
	float s_shift = hsv_ctrl.y;
	float v_shift = hsv_ctrl.z;

	if (mode > 1.5 && target_col.a > 0.001) {
		// Direct target-color replacement preserving crisp pixel-art luminance & highlight ramp.
		vec3 tgt_hsv = rgb_to_hsv(target_col.rgb);
		float ref_v = max(ref_hsv.z, 0.10);
		float rel_v = src_hsv.z / ref_v;
		float out_h = fract(tgt_hsv.x + h_shift);

		float out_s;
		float out_v;
		if (ref_hsv.y > 0.22) {
			// Chromatic source ramp (e.g. hair, dress, shorts): preserve highlight desaturation sheen.
			float rel_s = clamp(src_hsv.y / max(ref_hsv.y, 0.08), 0.28, 1.22);
			out_s = clamp(tgt_hsv.y * rel_s, 0.0, 1.0);
			out_v = clamp(tgt_hsv.z * pow(clamp(rel_v, 0.08, 2.2), 0.92), 0.03, 1.0);
			if (src_hsv.y < ref_hsv.y * 0.68 && src_hsv.z >= ref_hsv.z * 0.92) {
				out_v = mix(out_v, 1.0, 0.42);
			}
		} else {
			// Achromatic source ramp (e.g. white shirt, grey vest, black dress, white apron).
			out_s = clamp(tgt_hsv.y * mix(1.08, 0.84, clamp(rel_v, 0.0, 1.0)), 0.0, 1.0);
			out_v = clamp(tgt_hsv.z * pow(clamp(rel_v, 0.08, 2.2), 0.88), 0.03, 1.0);
		}

		// Apply optional fine-tune HSV sliders on top of target color.
		if (s_shift >= 0.0) {
			out_s = clamp(out_s + s_shift * (1.0 - out_s * 0.4), 0.0, 1.0);
		} else {
			out_s = out_s * clamp(1.0 + s_shift, 0.0, 1.0);
		}
		if (v_shift >= 0.0) {
			out_v = clamp(out_v * (1.0 + v_shift * 0.85) + v_shift * 0.22, 0.03, 1.0);
		} else {
			out_v = clamp(out_v * clamp(1.0 + v_shift * 0.82, 0.14, 1.0), 0.02, 1.0);
		}

		vec3 replaced = hsv_to_rgb(vec3(out_h, out_s, out_v));
		return mix(src_rgb, replaced, clamp(target_col.a, 0.0, 1.0));
	}

	// Mode 1: Contrast-preserving HSV shift (handles both chromatic and achromatic source ramps).
	float out_h = fract(src_hsv.x + h_shift);
	float out_s = src_hsv.y;
	if (src_hsv.y < 0.08) {
		// Achromatic pixel (white/grey/charcoal): allow Hue/Sat sliders to tint cleanly.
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
		out_v = clamp(src_hsv.z * (1.0 + v_shift * 1.1) + v_shift * 0.26, 0.03, 1.0);
	} else {
		out_v = clamp(src_hsv.z * clamp(1.0 + v_shift * 0.85, 0.14, 1.0), 0.02, 1.0);
	}

	return hsv_to_rgb(vec3(out_h, out_s, out_v));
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
		// 1. Closest-match zone-based palette swap (0..3).
		vec3 work_rgb = tex.rgb;
		float best_dist = 10.0;
		int matched_zone = -1;

		if (zone0_hsv.w > 0.5) {
			float d0 = zone_min_dist(tex.rgb, zone0_src0, zone0_src1, zone0_src2, zone0_src3);
			if (d0 <= zone_tolerances.x && d0 < best_dist) {
				best_dist = d0;
				matched_zone = 0;
			}
		}
		if (zone1_hsv.w > 0.5) {
			float d1 = zone_min_dist(tex.rgb, zone1_src0, zone1_src1, zone1_src2, zone1_src3);
			if (d1 <= zone_tolerances.y && d1 < best_dist) {
				best_dist = d1;
				matched_zone = 1;
			}
		}
		if (zone2_hsv.w > 0.5) {
			float d2 = zone_min_dist(tex.rgb, zone2_src0, zone2_src1, zone2_src2, zone2_src3);
			if (d2 <= zone_tolerances.z && d2 < best_dist) {
				best_dist = d2;
				matched_zone = 2;
			}
		}
		if (zone3_hsv.w > 0.5) {
			float d3 = zone_min_dist(tex.rgb, zone3_src0, zone3_src1, zone3_src2, zone3_src3);
			if (d3 <= zone_tolerances.w && d3 < best_dist) {
				best_dist = d3;
				matched_zone = 3;
			}
		}

		if (matched_zone == 0) {
			work_rgb = apply_zone_transform(tex.rgb, zone0_src0.rgb, zone0_hsv, zone0_target);
		} else if (matched_zone == 1) {
			work_rgb = apply_zone_transform(tex.rgb, zone1_src0.rgb, zone1_hsv, zone1_target);
		} else if (matched_zone == 2) {
			work_rgb = apply_zone_transform(tex.rgb, zone2_src0.rgb, zone2_hsv, zone2_target);
		} else if (matched_zone == 3) {
			work_rgb = apply_zone_transform(tex.rgb, zone3_src0.rgb, zone3_hsv, zone3_target);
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
