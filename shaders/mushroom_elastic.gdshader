shader_type canvas_item;

// Lit pixel-art elastic mushroom shader for Sporeling.
// Preserves CanvasTexture normal maps (mushroom_n.png) while adding:
// - Base-anchored subtle stalk lean (bend_x) that keeps feet planted and never
//   tilts the trampoline cap wildly off its hitbox.
// - Organic idle breathing & springy jelly cap jiggle (especially on cap_bounce).
// - Bioluminescent top-vent spore glow during puff/rain/slam charge.
// - Crisp silhouette damage hit-flash.

uniform vec2 atlas_grid = vec2(4.0, 4.0);
uniform float bend_x : hint_range(-0.3, 0.3) = 0.0;
uniform float breath_phase = 0.0;
uniform float breath_amp : hint_range(0.0, 0.15) = 0.03;
uniform float jiggle_phase = 0.0;
uniform float jiggle_amp : hint_range(0.0, 0.25) = 0.0;
uniform float spore_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 spore_glow_color : source_color = vec4(1.0, 0.88, 0.52, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.22, 0.18, 1.0);

void fragment() {
	vec2 cell_size = vec2(1.0) / max(atlas_grid, vec2(1.0));
	vec2 cell_idx = floor(UV * atlas_grid);
	vec2 cell_origin = cell_idx * cell_size;
	vec2 local_uv = (UV - cell_origin) / cell_size;

	// h = 0 at the grounded base (local_uv.y = 1), h = 1 at the top of the cell.
	float h = clamp(1.0 - local_uv.y, 0.0, 1.0);
	float cap_mask = smoothstep(0.28, 0.72, h);

	// 1. Subtle quadratic stalk bend anchored cleanly at the ground line.
	float dx = bend_x * (h * h);

	// 2. Volume-preserving breathing & springy cap wobble.
	float breath = sin(breath_phase) * breath_amp;
	float jiggle = sin(jiggle_phase) * jiggle_amp;
	float width_wave = 1.0 + (breath * 0.75 + jiggle * 1.15) * cap_mask;
	float height_wave = 1.0 - (breath * 0.65 + jiggle * 0.95) * smoothstep(0.05, 0.85, h);

	vec2 deformed = vec2(
		0.5 + (local_uv.x - 0.5 - dx) / max(width_wave, 0.65),
		1.0 - (1.0 - local_uv.y) / max(height_wave, 0.65)
	);

	// Keep sampling strictly inside the active 80x80 spritesheet cell.
	vec2 eps = TEXTURE_PIXEL_SIZE * 0.5;
	if (
		deformed.x < 0.0 || deformed.x > 1.0 ||
		deformed.y < 0.0 || deformed.y > 1.0
	) {
		COLOR = vec4(0.0);
	} else {
		vec2 sample_uv = clamp(
			cell_origin + deformed * cell_size,
			cell_origin + eps,
			cell_origin + cell_size - eps
		);
		vec4 tex = texture(TEXTURE, sample_uv);
		NORMAL_MAP = texture(NORMAL_TEXTURE, sample_uv).rgb;

		if (tex.a < 0.05) {
			COLOR = vec4(0.0);
		} else {
			vec3 rgb = tex.rgb;
			float luma = dot(rgb, vec3(0.299, 0.587, 0.114));

			// Bioluminescent spore charge shimmer along the upper cap & spots.
			if (spore_glow > 0.001) {
				float spot_boost = smoothstep(0.55, 0.9, luma);
				float crown = smoothstep(0.38, 0.78, h);
				float glow_w = spore_glow * crown * (0.28 + 0.72 * spot_boost);
				rgb = mix(rgb, spore_glow_color.rgb * 1.25, clamp(glow_w, 0.0, 0.85));
			}

			vec4 out_col = vec4(rgb * COLOR.rgb, tex.a * COLOR.a);

			// Crisp detail-preserving damage flash.
			if (flash_amount > 0.001) {
				vec3 flash_rgb = flash_color.rgb * mix(0.82, 1.22, luma);
				out_col.rgb = mix(out_col.rgb, flash_rgb, clamp(flash_amount, 0.0, 1.0));
			}

			COLOR = out_col;
		}
	}
}
