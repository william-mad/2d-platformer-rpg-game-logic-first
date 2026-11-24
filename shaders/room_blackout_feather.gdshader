shader_type canvas_item;

uniform vec4 lit_rect = vec4(-561.5, 111.0, 686.0, 4096.0);
uniform float feather_x = 34.0;
uniform float feather_y = 8.0;
uniform bool has_lit_room = true;

varying vec2 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 base_color = COLOR;
	if (!has_lit_room) {
		COLOR = base_color;
	} else {
		vec2 clamped = clamp(v_world_pos, lit_rect.xy, lit_rect.zw);
		vec2 diff = abs(v_world_pos - clamped);
		vec2 norm_diff = vec2(
			feather_x > 0.001 ? diff.x / feather_x : step(0.001, diff.x),
			feather_y > 0.001 ? diff.y / feather_y : step(0.001, diff.y)
		);
		float t = smoothstep(0.0, 1.0, length(norm_diff));
		COLOR = vec4(base_color.rgb, base_color.a * t);
	}
}
