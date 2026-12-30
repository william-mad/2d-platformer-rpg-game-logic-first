shader_type canvas_item;

// Pixel-snapped anchored soft-tissue / blob deformation shader.
// Godot 4.6 GL Compatibility safe (no hint_screen_texture).
//
// Features:
// - Strictly pins pixels near anchor_uv (weight = 0.0 at base -> 1.0 at free end)
//   so the attachment seam never moves or tears away.
// - Inverse-maps spring offset_px, tip bend_shear_px, and volume-preserving
//   squash_stretch around anchor_uv.
// - Snaps UV displacement to exact TEXTURE_PIXEL_SIZE increments so edges stay
//   crisp with zero blur or mixels.
// - Shifts interior highlight/shadow shading by integer pixels along shade_shift_px
//   while protecting the 1px silhouette outline.

uniform vec2 offset_px = vec2(0.0, 0.0);
uniform vec2 squash_stretch = vec2(1.0, 1.0);
uniform float size_scale : hint_range(0.35, 2.5) = 1.0;
uniform vec2 anchor_uv = vec2(0.270833, 0.270833);
uniform vec2 bend_shear_px = vec2(0.0, 0.0);
uniform float horizontal_shear_px = 0.0;
uniform vec2 shade_shift_px = vec2(0.0, 0.0);

uniform float anchor_pin_radius_px : hint_range(0.0, 12.0) = 2.0;
uniform float free_span_px : hint_range(1.0, 64.0) = 11.5;
uniform bool top_edge_pin = false;
uniform bool snap_to_pixels = true;

uniform float shade_shift_strength : hint_range(0.0, 1.0) = 0.85;
uniform float outline_luma_threshold : hint_range(0.0, 0.5) = 0.24;

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hit_flash_color : source_color = vec4(1.0, 0.94, 0.86, 1.0);

varying vec4 v_canvas_tint;


void vertex() {
	v_canvas_tint = COLOR;
}


void fragment() {
	vec2 px_size = TEXTURE_PIXEL_SIZE;
	vec2 tex_dims = vec2(1.0) / max(px_size, vec2(0.00001));

	// Snap current fragment coordinate to the exact center of its pixel cell.
	vec2 frag_px = floor(UV * tex_dims) + vec2(0.5);
	vec2 snapped_uv = frag_px * px_size;

	// Distance-based anchor pin weight: 0.0 at anchored base/top edge, 1.0 at free end.
	float safe_size = clamp(size_scale, 0.35, 2.5);
	vec2 anchor_px = anchor_uv * tex_dims;
	vec2 rel_px = frag_px - anchor_px;
	float dist_px = top_edge_pin ? max(rel_px.y, 0.0) : length(rel_px);
	float pin_r = max(anchor_pin_radius_px, 0.0) * safe_size;
	float span = max(free_span_px, 1.0) * safe_size;
	float raw_w = clamp((dist_px - pin_r) / span, 0.0, 1.0);
	// Gentle monotonic ramp keeps adjacent pixel displacements <= 1px apart (no compression notches)
	// while staying strictly 0.0 inside anchor_pin_radius_px.
	float weight = pow(raw_w, 1.15);
	float scale_weight = smoothstep(0.0, 0.65, raw_w);

	// Inverse-map displacement, horizontal shear, tip whip/shear, volume-preserving
	// squash & stretch, and uniform size_scale around the locked anchor point/edge.
	vec2 safe_scale = clamp(squash_stretch, vec2(0.5), vec2(1.8));
	vec2 eff_scale = mix(vec2(1.0), safe_scale, scale_weight) * safe_size;
	vec2 total_disp_px = offset_px * weight + bend_shear_px * (weight * weight) + vec2(horizontal_shear_px * weight, 0.0);
	vec2 deformed_rel_px = (rel_px - total_disp_px) / eff_scale;
	vec2 disp_px = deformed_rel_px - rel_px;

	// Snap UV displacement strictly to integer TEXTURE_PIXEL_SIZE increments.
	vec2 uv_disp = disp_px * px_size;
	if (snap_to_pixels) {
		uv_disp = floor(disp_px + vec2(0.5)) * px_size;
	}
	vec2 sample_uv = snapped_uv + uv_disp;

	// Discard cleanly outside texture bounds so margins never smear.
	if (
		sample_uv.x <= 0.0 || sample_uv.x >= 1.0 ||
		sample_uv.y <= 0.0 || sample_uv.y >= 1.0
	) {
		COLOR = vec4(0.0);
	} else {
		vec4 base_tex = texture(TEXTURE, sample_uv);
		if (base_tex.a < 0.05) {
			COLOR = vec4(0.0);
		} else {
			vec3 rgb = base_tex.rgb;

			// Optional low-res weight cue: shift interior highlight/shadow shading by
			// whole pixels along shade_shift_px while preserving the 1px dark outline.
			vec2 shade_step = snap_to_pixels ? floor(shade_shift_px + vec2(0.5)) : shade_shift_px;
			if (shade_shift_strength > 0.001 && weight > 0.12 && length(shade_step) > 0.01) {
				float base_luma = dot(rgb, vec3(0.299, 0.587, 0.114));
				bool is_outline_px = base_luma < outline_luma_threshold;
				if (!is_outline_px) {
					float a_l = texture(TEXTURE, sample_uv - vec2(px_size.x, 0.0)).a;
					float a_r = texture(TEXTURE, sample_uv + vec2(px_size.x, 0.0)).a;
					float a_u = texture(TEXTURE, sample_uv - vec2(0.0, px_size.y)).a;
					float a_d = texture(TEXTURE, sample_uv + vec2(0.0, px_size.y)).a;
					bool is_interior = (a_l > 0.5) && (a_r > 0.5) && (a_u > 0.5) && (a_d > 0.5);
					if (is_interior) {
						vec2 shade_uv = sample_uv - shade_step * px_size;
						if (
							shade_uv.x > 0.0 && shade_uv.x < 1.0 &&
							shade_uv.y > 0.0 && shade_uv.y < 1.0
						) {
							vec4 shifted_tex = texture(TEXTURE, shade_uv);
							float shifted_luma = dot(shifted_tex.rgb, vec3(0.299, 0.587, 0.114));
							if (shifted_tex.a > 0.5 && shifted_luma >= outline_luma_threshold) {
								float mix_w = snap_to_pixels ? step(0.5, shade_shift_strength) : shade_shift_strength;
								rgb = mix(rgb, shifted_tex.rgb, mix_w);
							}
						}
					}
				}
			}

			if (hit_flash > 0.001) {
				rgb = mix(rgb, hit_flash_color.rgb, clamp(hit_flash, 0.0, 1.0) * 0.55);
			}

			COLOR = vec4(rgb * v_canvas_tint.rgb, base_tex.a * v_canvas_tint.a);
		}
	}
}
