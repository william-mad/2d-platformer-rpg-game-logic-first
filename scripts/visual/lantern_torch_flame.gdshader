shader_type canvas_item;
render_mode unshaded, blend_mix;

// Renders the pure pixel-art licking flame extracted from pixelfx fire/torch.png
// snugly inside a lantern's glass cage or ribbed paper chamber.
//
// lantern_mode = 0 -> Glass cage (street lamps, house door lantern, gate lanterns):
//                     Crisp fire clipped inside the glass pane with warm inner amber glow.
// lantern_mode = 1 -> Ribbed paper lantern (hanging lantern garlands):
//                     Dancing fire softened inside the oval paper body with subtle
//                     translucent horizontal ribs drawn over it so the fire sits INSIDE.

uniform sampler2D flame_atlas : filter_nearest, repeat_disable;
uniform float frame_index = 0.0;
uniform float frame_count = 30.0;
uniform vec2 cell_size = vec2(20.0, 24.0);
uniform vec2 cage_size = vec2(12.0, 10.0);
uniform vec2 flame_scale = vec2(0.76, 0.56);
uniform float wick_offset_y = 0.0;
uniform int lantern_mode = 0;
uniform float night_alpha = 1.0;
uniform float flip_x = 0.0;
uniform float glow_strength = 0.42;
uniform float flicker_boost = 1.0;

void fragment() {
	if (night_alpha <= 0.005) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = floor(UV * cage_size);
		vec2 p_norm = (px + 0.5) / cage_size; // (0..1, 0..1) inside the chamber

		// 1. Chamber interior clip mask (rounded barrel for paper lanterns, tight glass inset for glass cages)
		float chamber_mask = 1.0;
		if (lantern_mode == 1) {
			// Oval/barrel silhouette matching lantern_garland_posts.png interior
			vec2 d = (p_norm - vec2(0.5, 0.5)) * vec2(2.0, 2.0);
			// Rounded superellipse (power 4 keeps sides full while rounding top & bottom corners)
			float se = pow(abs(d.x), 3.6) + pow(abs(d.y), 3.6);
			chamber_mask = 1.0 - smoothstep(0.72, 1.05, se);
		} else {
			// Soft 1px glass-edge feather so fire never spills onto iron posts/hood
			float edge_x = min(p_norm.x, 1.0 - p_norm.x) * cage_size.x;
			float edge_y = min(p_norm.y, 1.0 - p_norm.y) * cage_size.y;
			chamber_mask = smoothstep(0.0, 1.2, edge_x) * smoothstep(0.0, 1.1, edge_y);
		}

		if (chamber_mask <= 0.01) {
			COLOR = vec4(0.0);
		} else {
			// 2. Map chamber pixel -> extracted fire/torch cell anchored at bottom wick
			float cx = px.x + 0.5 - cage_size.x * 0.5;
			float cy_from_bot = (cage_size.y - wick_offset_y) - (px.y + 0.5);
			float sx = cx / max(flame_scale.x, 0.05) + cell_size.x * 0.5;
			if (flip_x > 0.5) {
				sx = cell_size.x - sx;
			}
			float sy = cell_size.y - (cy_from_bot / max(flame_scale.y, 0.05));

			vec4 flame = vec4(0.0);
			if (sx >= 0.0 && sx < cell_size.x && sy >= 0.0 && sy < cell_size.y) {
				float u = (floor(frame_index) * cell_size.x + floor(sx) + 0.5) / (frame_count * cell_size.x);
				float v = (floor(sy) + 0.5) / cell_size.y;
				flame = texture(flame_atlas, vec2(u, v));
			}

			// 3. Soft warm inner chamber glow radiating from the flame heart (flickers with the flame)
			vec2 glow_center = vec2(0.5, lantern_mode == 1 ? 0.56 : 0.64);
			float gdist = length((p_norm - glow_center) * vec2(1.15, 1.05));
			float inner_glow = pow(clamp(1.0 - gdist * 1.18, 0.0, 1.0), 1.8) * glow_strength * flicker_boost;
			vec3 glow_col = mix(vec3(1.0, 0.44, 0.08), vec3(1.0, 0.84, 0.34), clamp(1.0 - gdist * 1.4, 0.0, 1.0));

			vec3 out_rgb = glow_col;
			float out_a = inner_glow * chamber_mask;

			if (flame.a > 0.05) {
				// Blend living torch flame cleanly inside the glass / paper chamber
				float f_alpha = flame.a * (lantern_mode == 1 ? 0.82 : 0.94) * chamber_mask;
				// Slight warm paper diffusion on ribbed paper lanterns
				vec3 f_rgb = lantern_mode == 1 ? mix(flame.rgb, vec3(1.0, 0.80, 0.32), 0.14) : flame.rgb;
				float na = f_alpha + out_a * (1.0 - f_alpha);
				if (na > 0.001) {
					out_rgb = (f_rgb * f_alpha + out_rgb * out_a * (1.0 - f_alpha)) / na;
					out_a = na;
				}
			}

			// 4. Translucent horizontal ribs & outer paper tint for garland lanterns so the fire sits BEHIND the ribs
			if (lantern_mode == 1 && out_a > 0.004) {
				float rib = step(3.0, mod(px.y + 1.0, 4.0));
				// Subtle dark-warm bamboo rib shading over the flame + gentler opacity over the ribs
				out_rgb = mix(out_rgb, out_rgb * vec3(0.76, 0.68, 0.58), rib * 0.65);
				out_a *= (1.0 - rib * 0.28);
			}

			COLOR = vec4(out_rgb, clamp(out_a * night_alpha, 0.0, 1.0));
		}
	}
}
