shader_type canvas_item;
render_mode unshaded, blend_mix;

// 1:1 native-pixel overcast rain sky darkening, ported from patch-gg/pixelfx rain.js (MIT).
//
// pass_role = 0.0 -> Deep overcast sky darkening (CanvasLayer -100, behind clouds & mountains)
// pass_role = 1.0 -> Mid overcast cloud/mountain dim (CanvasLayer -1, behind world scenery)

uniform vec2 view_size = vec2(754.0, 496.0);
uniform float intensity = 1.0;
uniform float pass_role = 0.0;

// Exact rain.js palette dark tones + deep rainy overcast slate
const vec3 SKY_DARK = vec3(0.0353, 0.0471, 0.1020); // #090c1a deep rainy overcast
const vec3 C0 = vec3(0.0549, 0.0745, 0.1333);       // #0e1322
const vec3 C1 = vec3(0.1020, 0.1412, 0.2510);       // #1a2440

void fragment() {
	vec2 screen_px = UV * view_size;
	float alpha_scale = clamp(intensity, 0.25, 1.0);
	float y_norm = clamp(screen_px.y / max(view_size.y, 1.0), 0.0, 1.0);

	if (pass_role < 0.5) {
		// Deep overcast sky darkening (CanvasLayer -100, behind CloudLayer & MountainLayer)
		float sky_a = mix(0.66, 0.44, y_norm) * alpha_scale;
		COLOR = vec4(SKY_DARK, clamp(sky_a, 0.0, 1.0));
	} else {
		// Mid overcast cloud/mountain dim (CanvasLayer -1, behind world scenery)
		vec3 mid_col = mix(C0, C1, 0.55);
		float mid_a = mix(0.36, 0.18, y_norm) * alpha_scale;
		COLOR = vec4(mid_col, clamp(mid_a, 0.0, 1.0));
	}
}
