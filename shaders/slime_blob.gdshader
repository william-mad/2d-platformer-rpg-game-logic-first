shader_type canvas_item;

// Procedural pixel-art gelatinous blob shader for Slime.
// Godot 4.6.2 GL Compatibility safe (no hint_screen_texture).
// Features:
// - Virtual pixel-grid snapping before all SDF, shading, and outline math
// - Grounded flat-bottomed dome morphing into a rounder floating circular blob mid-air
// - Concentric ((CCc gelatinous waves passing through the blob along its flight/lunge direction
// - Strict 1-virtual-pixel darkened outline via 4-neighbor virtual-grid check
// - Translucent outer gel rim, lagging dense inner core, floating pixel bubbles,
//   soft bottom contact shading, quantized glossy highlight, and eyed/faceless toggle
// - Analytical dome NORMAL_MAP + stepped pixel-art jelly light() for PointLight2D

uniform vec2 pixel_grid_size = vec2(44.0, 36.0);

uniform vec4 base_color : source_color = vec4(0.32, 0.82, 0.46, 0.89);
uniform vec4 outline_color : source_color = vec4(0.08, 0.24, 0.14, 1.0);

uniform vec2 squash_stretch = vec2(1.0, 1.0);
uniform float lean_x : hint_range(-0.6, 0.6) = 0.0;
uniform float wobble_amplitude : hint_range(0.0, 1.5) = 0.0;
uniform float wobble_phase = 0.0;
uniform float impact_dir : hint_range(-1.0, 1.0) = 0.0;
uniform float melt_amount : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;

uniform float airborne_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 flight_dir = vec2(1.0, 0.0);
uniform float air_wave_strength : hint_range(0.0, 1.0) = 0.0;
uniform float air_wave_phase = 0.0;

uniform bool show_eyes = true;
uniform float facing_dir : hint_range(-1.0, 1.0) = 1.0;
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


void compute_effective_scale(out float sx, out float sy) {
	float m = clamp(melt_amount, 0.0, 1.0);
	float melt_curve = smoothstep(0.0, 1.0, m);
	sx = max(squash_stretch.x, 0.35) * mix(1.0, 1.34, melt_curve);
	sy = max(squash_stretch.y, 0.22) * mix(1.0, 0.22, melt_curve);
}


vec2 resolve_shader_flight_dir() {
	// Convert Godot screen-space flight_dir (+y down) into shader +y up coordinates.
	vec2 up_dir = vec2(flight_dir.x, -flight_dir.y);
	float len = length(up_dir);
	if (len > 0.001) {
		return up_dir / len;
	}
	float fallback_x = abs(facing_dir) > 0.05 ? sign(facing_dir) : 1.0;
	return vec2(fallback_x, 0.0);
}


float slime_sdf(vec2 p, float t, float unit) {
	float m = clamp(melt_amount, 0.0, 1.0);
	float air = smoothstep(0.0, 1.0, clamp(airborne_amount, 0.0, 1.0)) * (1.0 - m);
	float sx;
	float sy;
	compute_effective_scale(sx, sy);

	// Normalized height above grounded floor (0 at floor, ~1 near top of dome).
	float h_norm = clamp(max(p.y, 0.0) / max(18.0 * unit * sy, 2.0), 0.0, 1.45);
	float alive_factor = 1.0 - m * 0.85;

	// Horizontal shear anchored strictly to the ground plane (zero shift at p.y == 0).
	float shear = lean_x * 16.5 * unit * pow(h_norm, 1.25) * alive_factor;

	// Damped surface ripple / jiggle wave traveling up the jelly body.
	float wave_env = smoothstep(0.02, 0.45, h_norm) * alive_factor;
	float x_ripple = sin(wobble_phase - h_norm * 4.4) * wobble_amplitude * 1.55 * unit * wave_env;
	float y_ripple = cos(wobble_phase - abs(p.x) * 0.20) * wobble_amplitude * 0.72 * unit * wave_env;

	// Directional hit bias: briefly shifts & ripples the struck flank away from impact_dir.
	float impact_push = impact_dir * sin(wobble_phase * 0.65 + 0.5) * wobble_amplitude * 1.15 * unit * wave_env;

	// --- Grounded plump flat-bottomed dome SDF ---
	vec2 q = vec2(
		(p.x - shear - x_ripple - impact_push) / sx,
		(p.y - y_ripple) / sy
	);

	float d_dome = sd_oval(q - vec2(0.0, 7.6 * unit), vec2(12.6 * unit, 9.6 * unit));
	float d_base = sd_round_box(q - vec2(0.0, 3.0 * unit), vec2(13.4 * unit, 3.2 * unit), 2.6 * unit);
	float d_grounded = smin(d_dome, d_base, 3.2 * unit);

	float lobe_amp = alive_factor * (0.42 + wobble_amplitude * 0.55);
	vec2 left_lobe_c = vec2(-8.8 + sin(t * 2.05) * lobe_amp, 4.6 + cos(t * 2.45) * lobe_amp * 0.72) * unit;
	vec2 right_lobe_c = vec2(8.8 + cos(t * 2.25) * lobe_amp, 4.6 + sin(t * 2.35) * lobe_amp * 0.72) * unit;
	vec2 crown_lobe_c = vec2(sin(t * 1.65) * lobe_amp * 1.05, 11.8 + sin(t * 2.55) * lobe_amp * 0.80) * unit;

	float d_lobe_l = sd_oval(q - left_lobe_c, vec2(4.9 * unit, 4.0 * unit));
	float d_lobe_r = sd_oval(q - right_lobe_c, vec2(4.9 * unit, 4.0 * unit));
	float d_lobe_top = sd_oval(q - crown_lobe_c, vec2(6.5 * unit, 5.2 * unit));

	d_grounded = smin(d_grounded, d_lobe_l, 3.8 * unit);
	d_grounded = smin(d_grounded, d_lobe_r, 3.8 * unit);
	d_grounded = smin(d_grounded, d_lobe_top, 4.1 * unit);

	if (abs(impact_dir) > 0.01 && wobble_amplitude > 0.01) {
		float struck_side = -sign(impact_dir);
		vec2 dent_c = vec2(struck_side * 12.2 * unit, 8.6 * unit);
		float dent_r = (3.0 + wobble_amplitude * 2.1) * unit * alive_factor;
		float d_dent = dent_r - length(q - dent_c);
		d_grounded = smax(d_grounded, d_dent * 0.48, 2.6 * unit);
	}

	float d_ground = -p.y;
	d_grounded = smax(d_grounded, d_ground, 1.35 * unit);

	// --- Airborne circular floating blob SDF with ((CCc ripple waves ---
	float d = d_grounded;
	if (air > 0.001) {
		vec2 dir_v = resolve_shader_flight_dir();
		vec2 perp_v = vec2(-dir_v.y, dir_v.x);
		vec2 air_center = vec2(lean_x * 3.8 * unit, 12.4 * unit);
		vec2 q_air = p - air_center - vec2((x_ripple + impact_push) * 0.72, y_ripple * 0.72);

		float along = dot(q_air, dir_v);
		float perp = dot(q_air, perp_v);

		// Keep the flying blob noticeably rounder/more circular while retaining juicy elasticity.
		float air_sx = mix(1.0, sx, 0.36);
		float air_sy = mix(1.0, sy, 0.42);
		float flight_stretch = 1.0 + air_wave_strength * 0.07;
		float flight_pinch = 1.0 - air_wave_strength * 0.04;
		vec2 air_local = vec2(
			along / max(flight_stretch, 0.8),
			perp / max(flight_pinch, 0.8)
		);

		// Apply softened squash/stretch while staying predominantly circular.
		vec2 orb_q = vec2(q_air.x / air_sx, q_air.y / air_sy);
		float d_orb_world = sd_oval(orb_q, vec2(10.6 * unit, 10.2 * unit));
		float d_orb_dir = sd_oval(air_local, vec2(10.8 * unit, 9.9 * unit));
		float d_air = mix(d_orb_world, d_orb_dir, 0.55);

		// Gentle floating jelly lobes orbiting softly around the circular orb.
		float air_lobe_amp = 0.45 + wobble_amplitude * 0.40;
		vec2 air_lobe1 = dir_v * (-4.4 * unit) + perp_v * (sin(t * 3.2) * air_lobe_amp * unit);
		vec2 air_lobe2 = perp_v * (3.6 * unit) + dir_v * (cos(t * 2.8) * air_lobe_amp * unit);
		vec2 air_lobe3 = perp_v * (-3.6 * unit) - dir_v * (sin(t * 2.9) * air_lobe_amp * unit);
		d_air = smin(d_air, sd_oval(q_air - air_lobe1, vec2(6.8 * unit, 6.4 * unit)), 3.6 * unit);
		d_air = smin(d_air, sd_oval(q_air - air_lobe2, vec2(5.6 * unit, 5.4 * unit)), 3.6 * unit);
		d_air = smin(d_air, sd_oval(q_air - air_lobe3, vec2(5.6 * unit, 5.4 * unit)), 3.6 * unit);

		// Gentle fluid ((CCc contour swell passing smoothly toward the trailing edge (no spiky ribs).
		float arc_coord = along + (perp * perp) * 0.045 / max(unit, 0.25);
		float trail_bias = smoothstep(4.0 * unit, -8.0 * unit, along);
		float sil_ripple = sin(arc_coord * 0.56 / unit + air_wave_phase) * air_wave_strength * 0.38 * unit * (0.25 + 0.75 * trail_bias);
		d_air -= sil_ripple;

		d = mix(d_grounded, d_air, air);
	}

	// Hard floor clamp so no texel ever leaks into buffer row cell.y == grid.y - 1 (p.y < 0).
	d = max(d, d_ground);
	return d;
}


void fragment() {
	vec2 grid = max(pixel_grid_size, vec2(8.0, 8.0));
	float unit = grid.y / 36.0;

	// Snap UV strictly to integer virtual pixel coordinates before any SDF or shading math.
	vec2 cell = floor(UV * grid);
	vec2 px_pos = cell + vec2(0.5);

	// Bottom-anchored virtual pixel coordinates:
	// x = 0 at horizontal center; y = 0 at ground plane (1 virtual px above bottom edge
	// so cell.y == grid.y - 1 acts as an empty floor buffer for the 4-neighbor outline).
	float center_x = floor(grid.x * 0.5);
	float base_y = grid.y - 1.0;
	vec2 p = vec2(px_pos.x - center_x, base_y - px_pos.y);
	vec2 p_i = vec2(cell.x - center_x, (base_y - 1.0) - cell.y);

	float t = TIME + time_offset;
	float d_center = slime_sdf(p, t, unit);

	if (d_center > 0.0) {
		discard;
	}

	// 4-neighbor orthogonal virtual-pixel SDF check:
	// guarantees a crisp 1-virtual-pixel dark outline with zero anti-aliasing or 2px corners.
	float d_r = slime_sdf(p + vec2(1.0, 0.0), t, unit);
	float d_l = slime_sdf(p - vec2(1.0, 0.0), t, unit);
	float d_u = slime_sdf(p + vec2(0.0, 1.0), t, unit);
	float d_d = slime_sdf(p - vec2(0.0, 1.0), t, unit);
	bool is_outline = (d_r > 0.0) || (d_l > 0.0) || (d_u > 0.0) || (d_d > 0.0);

	float sx;
	float sy;
	compute_effective_scale(sx, sy);
	float m = clamp(melt_amount, 0.0, 1.0);
	float air = smoothstep(0.0, 1.0, clamp(airborne_amount, 0.0, 1.0)) * (1.0 - m);
	float wave_amt = clamp(air_wave_strength, 0.0, 1.0) * (1.0 - m);
	float depth_px = max(-d_center, 0.0);

	vec2 dir_v = resolve_shader_flight_dir();
	vec2 perp_v = vec2(-dir_v.y, dir_v.x);
	vec2 blob_center = mix(vec2(lean_x * 5.0 * unit, 7.6 * sy * unit), vec2(lean_x * 3.8 * unit, 12.4 * unit), air);
	vec2 rel_wave = p - blob_center;
	float wave_along = dot(rel_wave, dir_v);
	float wave_perp = dot(rel_wave, perp_v);
	// Concentric ((CCc crescent contour curving cleanly behind the leading nose.
	float wave_arc = wave_along + (wave_perp * wave_perp) * 0.048 / max(unit, 0.25);
	float wave_signal = sin(wave_arc * 0.58 / unit + air_wave_phase);
	float wave_slope = cos(wave_arc * 0.58 / unit + air_wave_phase);

	// Analytical 3D rounded dome normal from SDF gradient + spherical height z.
	// Matches Godot 4 2D OpenGL normal-map convention (+X right, +Y up, +Z out of screen).
	vec2 sdf_grad = vec2(d_r - d_l, d_u - d_d);
	float grad_len = length(sdf_grad);
	vec2 grad_dir = grad_len > 0.0005 ? (sdf_grad / grad_len) : vec2(0.0, 0.25);
	float max_depth = max(mix(9.5, 3.2, m) * unit * min(sx, sy), 1.5);
	float radial_t = clamp(1.0 - depth_px / max_depth, 0.0, 1.0);
	float slope_r = pow(radial_t, 0.82) * mix(0.84, 0.58, m);
	vec2 n_xy = grad_dir * slope_r
		+ vec2(lean_x * 0.14, 0.10 * (1.0 - m))
		+ dir_v * (wave_slope * 0.08 * wave_amt);
	float n_xy_len2 = dot(n_xy, n_xy);
	if (n_xy_len2 > 0.90) {
		n_xy *= sqrt(0.90 / n_xy_len2);
		n_xy_len2 = 0.90;
	}
	vec3 dome_normal = normalize(vec3(n_xy, sqrt(max(0.05, 1.0 - n_xy_len2))));
	NORMAL_MAP = dome_normal * 0.5 + vec3(0.5);

	// Derived palette ramp anchored to base_color for clean pixel-art gelatinous layering.
	vec3 col_mid = base_color.rgb;
	vec3 col_rim = clamp(mix(col_mid, vec3(1.0), 0.16), 0.0, 1.0);
	vec3 col_core = clamp(col_mid * vec3(0.70, 0.75, 0.78), 0.0, 1.0);
	vec3 col_core_deep = clamp(col_mid * vec3(0.56, 0.62, 0.68), 0.0, 1.0);
	vec3 col_bottom_shade = clamp(col_mid * vec3(0.72, 0.76, 0.84), 0.0, 1.0);
	vec3 col_spec = clamp(mix(col_mid, vec3(1.0, 1.0, 0.96), 0.80), 0.0, 1.0);
	vec3 col_wave = clamp(mix(col_mid, vec3(1.0, 1.0, 0.96), 0.54), 0.0, 1.0);
	vec3 col_bubble = clamp(mix(col_mid, vec3(1.0, 1.0, 0.98), show_eyes ? 0.56 : 0.72), 0.0, 1.0);
	vec3 col_outline = outline_color.rgb;

	vec3 final_rgb;
	float final_alpha;

	if (is_outline) {
		// Guaranteed solid 1px border tinted to the slime's color.
		final_rgb = col_outline;
		final_alpha = 1.0;
	} else {
		float air_lift = air * 4.2 * unit;

		// 1. Translucent outer gel rim vs mid-jelly body.
		bool is_outer_rim = depth_px < 2.2 * unit;
		final_rgb = is_outer_rim ? col_rim : col_mid;
		final_alpha = is_outer_rim ? clamp(base_color.a - 0.04, 0.84, 0.92) : clamp(base_color.a, 0.86, 0.94);

		// 2. Denser, slightly darker inner nucleus/core lagging behind lean_x and wobble.
		float lag_x = lean_x * mix(6.5, 3.2, air) * unit + sin(wobble_phase - 1.35) * wobble_amplitude * 0.85 * unit;
		float lag_y = mix(6.2 * sy * unit + air_lift, 1.8 * unit, m) + sin(t * 2.1 - 0.8) * 0.35 * unit * (1.0 - m);
		vec2 core_p = p - vec2(lag_x, lag_y);
		vec2 core_rad = mix(
			vec2(7.0 * sx, max(4.4 * sy, 1.3)),
			vec2(5.6, 5.4),
			air
		) * unit;
		float d_core = sd_oval(core_p, core_rad);
		if (d_core < 0.0 && depth_px > 1.35 * unit) {
			float core_mix = show_eyes ? 0.74 : 0.96;
			final_rgb = mix(final_rgb, col_core, core_mix);
			final_alpha = min(final_alpha + 0.04, 0.96);

			// Deeper jewel-like inner heart in faceless elemental blob mode.
			if (!show_eyes) {
				float d_heart = sd_oval(core_p - vec2(0.0, 0.4 * unit), core_rad * 0.56);
				if (d_heart < 0.0) {
					final_rgb = mix(final_rgb, col_core_deep, 0.78);
				}
			}
		}

		// 3. Soft bottom contact shading (fades out cleanly while airborne).
		float bottom_band_h = max(3.6 * sy * unit, 1.5 * unit);
		bool in_bottom_shade = (p.y < bottom_band_h) && (p.x > -10.5 * sx * unit) && (air < 0.65);
		if (in_bottom_shade) {
			final_rgb = mix(final_rgb, col_bottom_shade, 0.52 * (1.0 - air * 1.4));
		}

		// 4. Delicate 1px translucent ((CCc gelatinous waves passing through the blob mid-air.
		if (wave_amt > 0.05 && depth_px > 1.65 * unit && abs(wave_perp) < 7.8 * unit) {
			bool is_wave_crest = wave_signal > 0.78;
			bool is_wave_trough = wave_signal < -0.84;
			if (is_wave_crest) {
				float crest_w = wave_amt * 0.42;
				final_rgb = mix(final_rgb, col_wave, crest_w);
				final_alpha = min(final_alpha + 0.03 * wave_amt, 0.96);
			} else if (is_wave_trough) {
				final_rgb = mix(final_rgb, col_core, wave_amt * 0.22);
			}
		}

		// 5. Three tiny floating internal pixel bubbles (1-2 texels each) drifting slowly.
		if (depth_px > 1.4 * unit && m < 0.82) {
			float drift_scale = (1.0 - m * 0.85) * unit;
			float b_sx = mix(sx, 0.85, air);
			float b_sy = mix(sy, 0.95, air);
			vec2 b1_pos = vec2(
				lag_x - 3.6 * b_sx * unit + sin(t * 0.95 + 0.4) * 1.1 * drift_scale,
				mix(5.4 * b_sy * unit + air_lift, 1.8 * unit, m) + fract(t * 0.14 + 0.15) * 4.4 * b_sy * drift_scale
			);
			vec2 b2_pos = vec2(
				lag_x + 4.0 * b_sx * unit + cos(t * 1.10 + 1.9) * 1.0 * drift_scale,
				mix(4.2 * b_sy * unit + air_lift, 1.6 * unit, m) + fract(t * 0.11 + 0.62) * 4.8 * b_sy * drift_scale
			);
			vec2 b3_pos = vec2(
				lag_x + 0.5 * b_sx * unit + sin(t * 0.82 + 3.1) * 1.2 * drift_scale,
				mix(3.2 * b_sy * unit + air_lift, 1.4 * unit, m) + fract(t * 0.16 + 0.37) * 3.8 * b_sy * drift_scale
			);

			vec2 b1_i = floor(b1_pos);
			vec2 b2_i = floor(b2_pos);
			vec2 b3_i = floor(b3_pos);

			vec2 d_b1 = p_i - b1_i;
			bool in_b1 = (d_b1.x >= 0.0 && d_b1.x <= 1.0 && d_b1.y >= 0.0 && d_b1.y <= 1.0);
			bool in_b2 = (p_i.x == b2_i.x && p_i.y == b2_i.y);
			bool in_b3 = (p_i.x == b3_i.x && p_i.y == b3_i.y);

			float b_strength = (1.0 - smoothstep(0.45, 0.82, m)) * (show_eyes ? 0.68 : 0.92);
			if (in_b1) {
				float bright = (d_b1.x == 0.0 && d_b1.y == 1.0) ? 1.0 : 0.45;
				final_rgb = mix(final_rgb, col_bubble, b_strength * bright);
			} else if (in_b2 || in_b3) {
				final_rgb = mix(final_rgb, col_bubble, b_strength * 0.85);
			}
		}

		// 6. Crisp quantized upper-left glossy specular highlight (shifts subtly with wobble/lean).
		if (depth_px > 1.25 * unit && m < 0.78) {
			float spec_shift_x = lean_x * mix(11.5, 5.2, air) * unit + sin(wobble_phase - 0.6) * wobble_amplitude * 1.0 * unit;
			float spec_shift_y = -cos(wobble_phase) * wobble_amplitude * 0.45 * unit;
			vec2 spec_c = vec2(
				mix(-4.8 * sx, -4.0, air) * unit + spec_shift_x,
				mix(12.2 * sy, 16.6, air) * unit + spec_shift_y
			);
			vec2 sp = p - spec_c;
			vec2 sp_rot = vec2(sp.x * 0.86 + sp.y * 0.50, -sp.x * 0.50 + sp.y * 0.86);
			float d_spec_main = sd_oval(sp_rot, vec2(2.6 * unit, 1.10 * unit));
			vec2 dot_c = floor(spec_c + vec2(-3.2 * unit, -2.3 * unit));
			bool in_spec_dot = (p_i.x == dot_c.x && p_i.y == dot_c.y);
			if (d_spec_main <= 0.0 || in_spec_dot) {
				float spec_vis = 1.0 - smoothstep(0.42, 0.78, m);
				final_rgb = mix(final_rgb, col_spec, 0.85 * spec_vis);
				final_alpha = mix(final_alpha, 0.98, 0.65 * spec_vis);
			}
		}

		// 7. Optional suspended pixel-art eyes (dual mode toggle: show_eyes).
		if (show_eyes && depth_px > 0.85 * unit && m < 0.86) {
			float dir = clamp(facing_dir, -1.0, 1.0);
			float eye_lag_x = lean_x * mix(9.5, 4.5, air) * unit + sin(wobble_phase - 1.1) * wobble_amplitude * 0.9 * unit;
			float eye_group_x = dir * 2.5 * unit + eye_lag_x;
			float eye_group_i = floor(eye_group_x + 0.5);
			float half_gap = max(2.0, floor(mix(3.6 * mix(1.0, sx, 0.55), 3.1, air) * unit + 0.5));

			// Exact symmetric integer anchors for 2-pixel-wide eyes.
			float left_ex = eye_group_i - half_gap - 1.0;
			float right_ex = eye_group_i + half_gap - 1.0;

			float sy_lag = mix(1.0, sy, 0.74);
			float eye_bob = sin(t * 2.35 - 0.55) * 0.35 * unit - cos(wobble_phase) * wobble_amplitude * 0.45 * unit;
			float base_eye_y = mix(8.2 * sy_lag * unit, 12.6 * unit, air);
			float eye_y = mix(base_eye_y + eye_bob, 1.8 * unit, smoothstep(0.0, 0.85, m));
			float eye_row = floor(eye_y + 0.5);

			// Eye height narrows smoothly in integer virtual pixels with eye_squint:
			// normal: 2x3 (dy in -1..1), squint: 2x2 (dy in 0..1), hard squint: 2x1 (dy == 0).
			float sq = clamp(eye_squint, 0.0, 1.0);
			float dy_min = sq < 0.35 ? -1.0 : 0.0;
			float dy_max = sq < 0.72 ? 1.0 : 0.0;

			vec2 dl = p_i - vec2(left_ex, eye_row);
			vec2 dr = p_i - vec2(right_ex, eye_row);
			bool in_left_eye = (dl.x >= 0.0 && dl.x <= 1.0 && dl.y >= dy_min && dl.y <= dy_max);
			bool in_right_eye = (dr.x >= 0.0 && dr.x <= 1.0 && dr.y >= dy_min && dr.y <= dy_max);

			if (in_left_eye || in_right_eye) {
				float eye_fade = 1.0 - smoothstep(0.38, 0.86, m);
				vec2 de = in_left_eye ? dl : dr;
				bool is_glint = (sq < 0.65) && (de.x == 0.0) && (de.y == dy_max);
				vec3 eye_dark = mix(col_outline * 0.55, vec3(0.04, 0.06, 0.08), 0.72);
				vec3 eye_rgb = is_glint ? vec3(0.96, 1.0, 0.98) : eye_dark;
				final_rgb = mix(final_rgb, eye_rgb, eye_fade);
				final_alpha = mix(final_alpha, 0.98, eye_fade);
			}
		}
	}

	COLOR = vec4(final_rgb * v_canvas_tint.rgb, final_alpha * v_canvas_tint.a);
}


void light() {
	// Stepped pixel-art diffuse lighting with subtle subsurface jelly wrap so
	// PointLight2Ds wrap naturally across the translucent dome without washing out color.
	float ndl = dot(NORMAL, LIGHT_DIRECTION);
	float wrapped_ndl = clamp(ndl * 0.72 + 0.28, 0.0, 1.0);
	float stepped_diffuse = (floor(wrapped_ndl * 3.99) + 0.5) / 4.0;
	stepped_diffuse = mix(0.24, 0.92, stepped_diffuse);

	// Crisp glossy wet specular glint from LIGHT_DIRECTION (suppressed on dark outline/eyes).
	vec3 half_vec = normalize(LIGHT_DIRECTION + vec3(0.0, 0.0, 1.0));
	float spec_pow = pow(max(dot(NORMAL, half_vec), 0.0), 28.0);
	float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float spec_mask = smoothstep(0.16, 0.36, luma);
	float spec_step = (step(0.54, spec_pow) * 0.26 + step(0.82, spec_pow) * 0.28) * spec_mask;

	vec3 lit_rgb = (COLOR.rgb * stepped_diffuse + vec3(spec_step)) * LIGHT_COLOR.rgb * LIGHT_ENERGY;
	LIGHT = vec4(lit_rgb, LIGHT_COLOR.a);
}
