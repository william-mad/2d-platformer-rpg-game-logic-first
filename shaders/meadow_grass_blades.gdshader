shader_type canvas_item;

uniform float wind_strength = 0.55;
uniform float wind_clock = 0.0;
uniform float use_external_clock = 0.0;
uniform float atlas_cols = 3.0;
uniform float atlas_rows = 4.0;

void vertex() {
	float col = floor(INSTANCE_CUSTOM.r + 0.5);
	float row = floor(INSTANCE_CUSTOM.g + 0.5);
	float step_bend = INSTANCE_CUSTOM.b;
	float raw_a = INSTANCE_CUSTOM.a;
	bool flipped = raw_a < 0.0;
	float phase = flipped ? (-raw_a - 1.0) : raw_a;

	// Size 0 (cut) stays still; Size 1 (short) has almost imperceptible movement;
	// Size 2 (medium) and Size 3 (tall) sway gently in the breeze.
	float mobility = 0.0;
	if (row >= 2.5) {
		mobility = 1.0;
	} else if (row >= 1.5) {
		mobility = 0.55;
	} else if (row >= 0.5) {
		mobility = 0.20;
	}

	float t = mix(TIME, wind_clock, use_external_clock);
	float world_x = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).x;
	float gust = 0.65 + 0.35 * sin(t * 0.38 + world_x * 0.005);
	float primary = sin(t * 1.35 + world_x * 0.026 + phase * 0.25);
	float ripple = 0.25 * sin(t * 2.55 + world_x * 0.055 + phase * 0.6);
	float wind_bend = (primary + ripple) * gust * 0.065 * wind_strength * mobility;

	float max_bend = mix(0.06, 0.66, mobility);
	float total_bend = clamp(wind_bend + step_bend, -max_bend, max_bend);

	float h = max(-VERTEX.y, 0.0);
	VERTEX.x += total_bend * h * 0.88;
	VERTEX.y += abs(total_bend) * h * 0.14;

	float u_local = flipped ? (1.0 - UV.x) : UV.x;
	u_local = clamp(u_local, 0.002, 0.998);
	float v_local = clamp(UV.y, 0.002, 0.998);
	UV = vec2((col + u_local) / atlas_cols, (row + v_local) / atlas_rows);
}
