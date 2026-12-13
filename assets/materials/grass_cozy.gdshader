shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float wind_speed = 1.85;
uniform float wind_strength = 0.045;
uniform float normal_up_blend = 0.80;

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float height_factor = clamp(VERTEX.y * 2.8, 0.0, 1.0);
	float sway_phase = TIME * wind_speed + world_origin.x * 0.42 + world_origin.z * 0.37;
	float sway_x = sin(sway_phase) * wind_strength * height_factor * height_factor;
	float sway_z = cos(sway_phase * 0.82 + 1.3) * wind_strength * 0.65 * height_factor * height_factor;
	VERTEX.x += sway_x;
	VERTEX.z += sway_z;

	// Mistura a normal para cima para a grama integrar suavemente ao chão sem sombras duras de papel dobrado
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), normal_up_blend));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	SPECULAR = 0.12;
}
