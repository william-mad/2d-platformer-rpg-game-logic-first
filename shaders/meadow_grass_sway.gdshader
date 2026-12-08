shader_type canvas_item;

uniform float wind_speed = 1.55;
uniform float gust_speed = 0.42;
uniform float wave_frequency = 0.024;
uniform float max_sway_px = 3.5;
uniform float pixel_snap = 1.0;

varying float v_world_x;

void vertex() {
	v_world_x = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	float height_factor = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.85);
	float gust = 0.62 + 0.38 * sin(TIME * gust_speed + v_world_x * 0.0045);
	float primary = sin(TIME * wind_speed + v_world_x * wave_frequency);
	float ripple = 0.32 * sin(TIME * (wind_speed * 1.9) + v_world_x * (wave_frequency * 2.3));
	float offset_px = (primary + ripple) * gust * max_sway_px * height_factor;
	if (pixel_snap > 0.0) {
		offset_px = round(offset_px / pixel_snap) * pixel_snap;
	}
	float uv_dir = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	vec2 swayed_uv = vec2(UV.x - offset_px * TEXTURE_PIXEL_SIZE.x * uv_dir, UV.y);
	if (swayed_uv.x < 0.0 || swayed_uv.x > 1.0) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, swayed_uv);
		NORMAL_MAP = texture(NORMAL_TEXTURE, swayed_uv).rgb;
	}
}
