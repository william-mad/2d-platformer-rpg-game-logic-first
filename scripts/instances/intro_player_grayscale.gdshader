shader_type canvas_item;

uniform float grayscale_amount : hint_range(0.0, 1.0) = 0.45;

varying vec4 canvas_tint;

void vertex() {
	canvas_tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV) * canvas_tint;
	float luminance = dot(source.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(source.rgb, vec3(luminance), grayscale_amount), source.a);
	NORMAL_MAP = texture(NORMAL_TEXTURE, UV).rgb;
}

void light() {
	float cNdotL = max(0.0, dot(NORMAL, LIGHT_DIRECTION));
	vec3 half_vec = normalize(LIGHT_DIRECTION + vec3(0.0, 0.0, 1.0));
	float spec = pow(max(0.0, dot(NORMAL, half_vec)), 6.0) * cNdotL * 0.48;
	vec3 lit = (COLOR.rgb * 1.45 * cNdotL) + vec3(spec);
	LIGHT = vec4(lit * LIGHT_COLOR.rgb * LIGHT_ENERGY, LIGHT_COLOR.a * COLOR.a);
}
