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
}
