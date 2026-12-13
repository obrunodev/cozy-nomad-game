shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.24, 0.64, 0.68);
uniform vec3 deep_color : source_color = vec3(0.12, 0.39, 0.50);
uniform float wave_speed = 0.55;
uniform float wave_scale = 0.16;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ripple = sin(world_pos.x * 0.25 + TIME * wave_speed) * cos(world_pos.z * 0.22 - TIME * wave_speed * 0.8);
	VERTEX.y += ripple * 0.035;
}

void fragment() {
	float w1 = sin(world_pos.x * wave_scale + TIME * wave_speed * 1.3 + world_pos.z * 0.09);
	float w2 = cos(world_pos.z * wave_scale * 1.15 - TIME * wave_speed * 0.9);
	float blend_t = clamp(0.5 + (w1 + w2) * 0.18, 0.0, 1.0);
	ALBEDO = mix(deep_color, shallow_color, blend_t);
	ROUGHNESS = 0.18;
	METALLIC = 0.05;
	ALPHA = 0.82;
}
