shader_type canvas_item;

// Pixel-snapped gelatinous procedural appendage shader for Slime Boss.
// Renders articulated 2-joint spider legs and thick whip/slam tentacles as
// smooth-blended tapered capsules on the exact same 2x2 world-pixel grid as
// slime_boss_body.gdshader, with:
// - Guaranteed 1-virtual-pixel darkened outline via 4-neighbor SDF check
// - Translucent outer gel rim + denser inner core + glossy top-left highlight
// - Analytical cylindrical 3D NORMAL_MAP + stepped wet specular light()
// - Multicolor telegraph glow & Phase 2 iridescent shimmer
// Godot 4.6.2 GL Compatibility safe (no hint_screen_texture).

uniform vec2 pixel_grid_size = vec2(190.0, 160.0);

uniform vec4 base_color : source_color = vec4(0.22, 0.72, 0.44, 0.90);
uniform vec4 outline_color : source_color = vec4(0.05, 0.18, 0.11, 1.0);
uniform vec4 telegraph_color : source_color = vec4(1.0, 0.76, 0.18, 1.0);
uniform float telegraph_glow : hint_range(0.0, 1.0) = 0.0;
uniform float depth_tint : hint_range(0.5, 1.1) = 1.0;
uniform float phase2_amount : hint_range(0.0, 1.0) = 0.0;
uniform float hurt_flash : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;

// Up to 12 tapered capsule segments in virtual-pixel coordinates centered at (0, 0)
// with +X right and +Y DOWN (matching BodyVisual local space / 2.0!).
// seg_ab[i] = vec4(ax, ay, bx, by); seg_r[i] = vec2(radius_a, radius_b).
uniform int segment_count = 0;
uniform vec4 seg_ab[12];
uniform vec2 seg_r[12];

varying vec4 v_canvas_tint;


void vertex() {
	v_canvas_tint = COLOR;
}


float smin(float a, float b, float k) {
	float safe_k = max(k, 0.0001);
	float h = clamp(0.5 + 0.5 * (b - a) / safe_k, 0.0, 1.0);
	return mix(b, a, h) - safe_k * h * (1.0 - h);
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


float appendages_sdf(vec2 p) {
	float d = 1000.0;
	for (int i = 0; i < 12; i++) {
		if (i >= segment_count) {
			break;
		}
		vec2 radii = seg_r[i];
		if (radii.x <= 0.05 && radii.y <= 0.05) {
			continue;
		}
		vec4 ab = seg_ab[i];
		// Quick axis-aligned bounding-box reject to keep fragment cost minimal.
		float max_r = max(radii.x, radii.y) + 5.0;
		vec2 lo = min(ab.xy, ab.zw) - vec2(max_r);
		vec2 hi = max(ab.xy, ab.zw) + vec2(max_r);
		if (p.x < lo.x || p.x > hi.x || p.y < lo.y || p.y > hi.y) {
			continue;
		}
		float seg_d = sd_tapered_capsule(p, ab.xy, ab.zw, radii.x, radii.y);
		d = smin(d, seg_d, 2.6);
	}
	return d;
}


void fragment() {
	if (segment_count <= 0) {
		discard;
	}

	vec2 grid = max(pixel_grid_size, vec2(32.0, 32.0));
	vec2 cell = floor(UV * grid);
	vec2 px_pos = cell + vec2(0.5);

	// Centered virtual-pixel coordinates matching BodyVisual local space / 2.0 (+Y down).
	vec2 half_grid = floor(grid * 0.5);
	vec2 p = px_pos - half_grid;

	float d_center = appendages_sdf(p);
	if (d_center > 0.0) {
		discard;
	}

	// Crisp 1-virtual-pixel dark outline via orthogonal 4-neighbor SDF check.
	float d_r = appendages_sdf(p + vec2(1.0, 0.0));
	float d_l = appendages_sdf(p - vec2(1.0, 0.0));
	float d_dn = appendages_sdf(p + vec2(0.0, 1.0));
	float d_up = appendages_sdf(p - vec2(0.0, 1.0));
	bool is_outline = (d_r > 0.0) || (d_l > 0.0) || (d_dn > 0.0) || (d_up > 0.0);

	float depth_px = max(-d_center, 0.0);
	float t = TIME + time_offset;

	// Analytical rounded tubular normal (+X right, +Y UP in OpenGL normal-map space).
	vec2 grad = vec2(d_r - d_l, d_up - d_dn);
	float glen = length(grad);
	vec2 gdir = glen > 0.0005 ? (grad / glen) : vec2(0.0, 0.2);
	float edge_t = clamp(1.0 - depth_px / 5.0, 0.0, 1.0);
	float slope = pow(edge_t, 0.78) * 0.82;
	vec2 n_xy = gdir * slope;
	float n_len2 = dot(n_xy, n_xy);
	vec3 tube_normal = normalize(vec3(n_xy, sqrt(max(0.06, 1.0 - n_len2))));
	NORMAL_MAP = tube_normal * 0.5 + vec3(0.5);

	vec3 col_mid = base_color.rgb * depth_tint;
	vec3 col_rim = clamp(mix(col_mid, vec3(1.0), 0.18), 0.0, 1.0);
	vec3 col_core = clamp(col_mid * vec3(0.66, 0.72, 0.78), 0.0, 1.0);
	vec3 col_spec = clamp(mix(col_mid, vec3(1.0, 1.0, 0.96), 0.76), 0.0, 1.0);
	vec3 col_outline = outline_color.rgb * mix(0.88, 1.0, clamp(depth_tint, 0.0, 1.0));

	vec3 final_rgb;
	float final_alpha;

	if (is_outline) {
		final_rgb = col_outline;
		final_alpha = 1.0;
	} else {
		bool is_rim = depth_px < 1.85;
		bool is_core = depth_px > 3.1;
		final_rgb = is_core ? col_core : (is_rim ? col_rim : col_mid);
		final_alpha = is_rim ? clamp(base_color.a - 0.04, 0.84, 0.92) : clamp(base_color.a, 0.88, 0.95);

		// Crisp upper-left wet specular pixel streak along limbs/tentacles.
		float spec_align = dot(gdir, normalize(vec2(-0.65, 0.76)));
		if (spec_align > 0.62 && depth_px > 0.9 && depth_px < 2.35) {
			final_rgb = mix(final_rgb, col_spec, 0.68);
		}

		// Multicolor telegraph surge along coiled tentacles / skitter legs.
		if (telegraph_glow > 0.02) {
			float pulse = 0.58 + 0.42 * sin(t * 16.0 - length(p) * 0.18);
			final_rgb = mix(final_rgb, telegraph_color.rgb, telegraph_glow * 0.46 * pulse);
		}

		// Phase 2 subtle iridescent shimmer.
		if (phase2_amount > 0.02) {
			float band = sin((p.x * 0.14 + p.y * 0.14) + t * 4.5);
			if (band > 0.55) {
				vec3 prism = hsv_to_rgb(vec3(fract(t * 0.35 + (p.x - p.y) * 0.014), 0.48, 1.0));
				final_rgb = mix(final_rgb, prism, phase2_amount * 0.28);
			}
		}

		if (hurt_flash > 0.01) {
			final_rgb = mix(final_rgb, vec3(1.0, 0.96, 0.98), clamp(hurt_flash, 0.0, 1.0) * 0.68);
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
	float spec_step = (step(0.54, spec_pow) * 0.24 + step(0.82, spec_pow) * 0.26) * spec_mask;

	vec3 lit_rgb = (COLOR.rgb * stepped_diffuse + vec3(spec_step)) * LIGHT_COLOR.rgb * LIGHT_ENERGY;
	LIGHT = vec4(lit_rgb, LIGHT_COLOR.a);
}
