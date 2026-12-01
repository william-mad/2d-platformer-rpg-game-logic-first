shader_type canvas_item;
render_mode unshaded, blend_mix;

// 1:1 native-pixel storm sky darkening, slanted wind-gust rain veil, and
// lightning sky flash illumination adapted from patch-gg/pixelfx storm.js (MIT).
// No cloud deck — darkens the sky and lets distant & close lightning flash
// dramatically across the horizon and gust streaks.

uniform sampler2D field_tex : filter_linear, repeat_enable;
uniform vec2 view_size = vec2(754.0, 496.0);
uniform float time_sec = 0.0;
uniform float cam_x = 0.0;
uniform float intensity = 1.0;

// 0.0 = deep sky pass (layer -100, behind clouds & mountains)
// 1.0 = mid atmosphere pass (layer -1, over clouds/mountains, behind world)
uniform float layer_role = 0.0;

uniform float bolt_x = 520.0;
uniform float flash_k = 0.0;
uniform float distant_x = 220.0;
uniform float distant_k = 0.0;

const float LOOP_D = 10.0;
const float SLANT = 0.42;

const vec3 SKY_DARK = vec3(0.0275, 0.0353, 0.0784); // #070914 deep storm indigo
const vec3 C1 = vec3(0.0706, 0.0667, 0.1255);       // #121120
const vec3 C3 = vec3(0.1490, 0.1451, 0.2549);       // #262541
const vec3 V2 = vec3(0.4157, 0.4235, 1.0000);       // #6a6cff
const vec3 V3 = vec3(0.4706, 0.7216, 1.0000);       // #78b8ff

float sample_field(float u, float v) {
	return texture(field_tex, vec2((u + 0.5) / 256.0, (v + 0.5) / 128.0)).r;
}

void fragment() {
	vec2 px = floor(UV * view_size);
	float t = mod(time_sec, LOOP_D);
	float alpha_scale = clamp(intensity, 0.25, 1.0);
	float y_norm = clamp(px.y / max(view_size.y, 1.0), 0.0, 1.0);

	if (layer_role < 0.5) {
		// Deep sky pass (behind CloudLayer & MountainLayer):
		// Heavy moody storm-sky darkening (darkest overhead, slightly softer at horizon)
		float sky_a = mix(0.76, 0.54, y_norm) * alpha_scale;
		vec3 col = SKY_DARK;
		float out_a = sky_a;

		// Distant lightning illuminates the sky directly behind the mountain silhouettes
		vec3 flash_add = vec3(0.0);
		float flash_add_k = 0.0;
		if (distant_k > 0.01) {
			float dd = length(vec2((px.x - distant_x) * 0.85, (px.y - 165.0) * 1.15)) / 300.0;
			float dk = distant_k * 0.46 * (0.18 + 0.82 * pow(max(0.0, 1.0 - dd), 2.0));
			flash_add += mix(V2, V3, 0.45) * dk;
			flash_add_k += dk;
		}
		// Close foreground bolt also flashes the whole deep storm sky
		if (flash_k > 0.01) {
			float db = abs(px.x - bolt_x) / 360.0;
			float fk = flash_k * 0.44 * (0.25 + 0.75 * pow(max(0.0, 1.0 - db), 2.0));
			flash_add += mix(V2, V3, 0.65) * fk;
			flash_add_k += fk;
		}

		if (flash_add_k > 0.004) {
			float na = clamp(out_a + flash_add_k * 0.55, 0.0, 1.0);
			col = clamp((col * out_a + flash_add) / max(na, 0.001), vec3(0.0), vec3(1.0));
			out_a = na;
		}
		COLOR = vec4(col, clamp(out_a, 0.0, 1.0));
	} else {
		// Mid atmosphere pass (above clouds & mountains, behind world scenery):
		// Moody dimming veil + slanted wind-gust rain streaks catching lightning
		float shift = (256.0 * 2.0 * t) / LOOP_D;
		float veil_n = sample_field((px.x + cam_x * 0.14 - px.y * SLANT) * 1.6 - shift, px.y * 0.16 + 7.0);
		float dens = clamp(0.45 + (veil_n - 0.5) * 2.6, 0.0, 1.0);

		vec3 glow_mix = mix(C3, V3, 0.52);
		vec3 col = mix(SKY_DARK, C1, 0.55);
		float gust_lit = 0.0;
		if (flash_k > 0.04) {
			float prox = max(0.25, 1.0 - abs(px.x - bolt_x) / 340.0);
			gust_lit = max(gust_lit, flash_k * dens * 0.75 * prox);
		}
		if (distant_k > 0.04) {
			float dprox = max(0.15, 1.0 - abs(px.x - distant_x) / 320.0);
			gust_lit = max(gust_lit, distant_k * dens * 0.32 * dprox);
		}
		if (gust_lit > 0.01) {
			col = mix(col, glow_mix, min(1.0, gust_lit));
		}
		// Darken background clouds & mountains into a deep brooding tempest tone
		float top_dim = mix(0.46, 0.24, y_norm);
		float out_a = clamp((top_dim + 0.16 * dens) * alpha_scale, 0.0, 0.68);
		COLOR = vec4(col, out_a);
	}
}
