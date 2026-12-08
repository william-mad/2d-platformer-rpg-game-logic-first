shader_type canvas_item;
render_mode unshaded, blend_mix;

// 1:1 native-pixel diagonal Milky Way dust band adapted from
// patch-gg/pixelfx weather/shooting-stars.js (MIT).
// Renders strictly behind clouds, mountains, foothills, and world scenery.

uniform vec2 view_size = vec2(754.0, 496.0);
uniform float cam_x = 0.0;
uniform float max_sky_y = 335.0;
uniform float intensity = 1.0;

// Exact shooting-stars.js K[2] & K[3] sky dust tones
const vec3 K2 = vec3(0.2980, 0.2980, 0.4863); // #4c4c7c
const vec3 K3 = vec3(0.5569, 0.5569, 0.7686); // #8e8ec4

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 px = floor(UV * view_size);
	if (px.y > max_sky_y) {
		COLOR = vec4(0.0);
	} else {
		// Gentle repeating diagonal Milky Way band across the wide sky
		float wx = px.x + floor(cam_x * 0.025);
		float band_y = 148.0 - (mod(wx + 240.0, 960.0) - 480.0) * 0.26;
		float d = abs(px.y - band_y) / 62.0;
		float horizon_fade = 1.0 - smoothstep(max_sky_y - 75.0, max_sky_y, px.y);
		if (d >= 1.0 || horizon_fade <= 0.001) {
			COLOR = vec4(0.0);
		} else {
			float k = (1.0 - d) * (1.0 - d) * horizon_fade;
			float r = hash21(vec2(wx, px.y) + vec2(17.0, 41.0));
			float dust_a = r < 0.042 * k ? 0.58 * horizon_fade : 0.0;
			float glow_a = 0.11 * k;
			float out_a = clamp(max(dust_a, glow_a) * clamp(intensity, 0.25, 1.0), 0.0, 1.0);
			vec3 col = dust_a > 0.0 ? mix(K2, K3, 0.35) : K2;
			COLOR = vec4(col, out_a);
		}
	}
}
