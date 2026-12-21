shader_type canvas_item;

uniform vec4 base_color : source_color = vec4(0.055, 0.085, 0.125, 0.96);
uniform vec4 harmony_color : source_color = vec4(0.14, 0.56, 0.64, 1.0);
uniform vec4 warning_color : source_color = vec4(0.68, 0.44, 0.14, 1.0);
uniform vec4 danger_color : source_color = vec4(0.64, 0.16, 0.24, 1.0);
uniform vec4 awakening_color : source_color = vec4(0.32, 0.94, 0.84, 1.0);
uniform float harmony_level : hint_range(0.0, 1.0) = 0.0;
uniform float warning_level : hint_range(0.0, 1.0) = 0.0;
uniform float danger_level : hint_range(0.0, 1.0) = 0.0;
uniform float awakening_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec2 flow_dir = vec2(1.0, 0.0);
uniform float flow_speed : hint_range(0.0, 4.0) = 0.6;
uniform float time_override = -1.0;

void fragment() {
	float t = time_override >= 0.0 ? time_override : TIME;
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float dist = length(centered);

	// Subtle drifting aether mist aligned with the magical current.
	vec2 drift_uv = UV * vec2(4.2, 3.0) - flow_dir * (t * flow_speed * 0.42);
	float mist_a = sin(drift_uv.x * 3.1 + sin(drift_uv.y * 2.4 - t * 0.45));
	float mist_b = cos(drift_uv.y * 4.3 + drift_uv.x * 1.9 + t * 0.35);
	float mist = clamp(0.5 + 0.28 * mist_a + 0.22 * mist_b, 0.0, 1.0);

	// Soft recessed radial depth (warm dark center halo, deeper slate edges).
	float center_glow = smoothstep(1.15, 0.0, dist);
	float rim_vignette = smoothstep(0.52, 1.25, dist);

	vec3 col = base_color.rgb;
	col += harmony_color.rgb * (0.08 + harmony_level * 0.24) * center_glow * (0.72 + 0.28 * mist);
	col = mix(col, col + warning_color.rgb * 0.16 * (0.5 + 0.5 * mist), warning_level * smoothstep(0.18, 0.95, dist));
	col = mix(col, col + danger_color.rgb * 0.24 * (0.55 + 0.45 * sin(t * 9.0 + dist * 6.0)), danger_level * smoothstep(0.25, 1.0, dist));

	// Crisp expanding turquoise-gold bloom during stabilization / awakening.
	col += awakening_color.rgb * awakening_flash * (0.35 + 0.35 * center_glow);

	// Subtle dark recessed bevel along outer perimeter.
	col *= mix(1.0, 0.74, rim_vignette);

	COLOR = vec4(col, base_color.a);
}
