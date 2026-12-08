shader_type canvas_item;

uniform float wisp_speed = 0.08;
uniform float wisp_scale = 3.2;
uniform float wisp_attenuation : hint_range(0.0, 0.5) = 0.20;
uniform float cloud_seed = 0.0;

void fragment() {
	float t = TIME * wisp_speed + cloud_seed;
	vec2 p = UV * vec2(wisp_scale, wisp_scale * 1.6);
	float w1 = sin(p.x * 2.7 + t + sin(p.y * 2.1 - t * 0.6));
	float w2 = cos(p.x * 5.1 - t * 0.75 + p.y * 3.4);
	float wave = clamp(0.5 + 0.30 * w1 + 0.20 * w2, 0.0, 1.0);
	float wisp_mod = mix(1.0 - wisp_attenuation, 1.0, wave);
	COLOR.a *= wisp_mod;
}
