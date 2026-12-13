shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform sampler2D splat_b : filter_linear, repeat_disable;

uniform vec3 color_grass : source_color = vec3(0.36, 0.56, 0.27);
uniform vec3 color_forest : source_color = vec3(0.25, 0.42, 0.22);
uniform vec3 color_dirt : source_color = vec3(0.55, 0.43, 0.30);
uniform vec3 color_asphalt : source_color = vec3(0.26, 0.27, 0.29);
uniform vec3 color_sand : source_color = vec3(0.73, 0.65, 0.49);
uniform vec3 color_water_bed : source_color = vec3(0.32, 0.36, 0.30);
uniform vec3 color_camp_pad : source_color = vec3(0.65, 0.56, 0.43);

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 wa = texture(splat_a, UV);
	vec4 wb = texture(splat_b, UV);

	float w_grass = wa.r;
	float w_forest = wa.g;
	float w_dirt = wa.b;
	float w_asphalt = wa.a;
	float w_sand = wb.r;
	float w_water = wb.g;
	float w_pad = wb.b;

	float total = max(w_grass + w_forest + w_dirt + w_asphalt + w_sand + w_water + w_pad, 0.001);

	vec3 base_col = (
		color_grass * w_grass
		+ color_forest * w_forest
		+ color_dirt * w_dirt
		+ color_asphalt * w_asphalt
		+ color_sand * w_sand
		+ color_water_bed * w_water
		+ color_camp_pad * w_pad
	) / total;

	// Variação orgânica suave para estética estilizada acolhedora (sem padrão repetitivo)
	float macro_n = value_noise(world_pos.xz * 0.045);
	float micro_n = value_noise(world_pos.xz * 0.35);
	float variation = mix(0.92, 1.08, macro_n * 0.65 + micro_n * 0.35);

	// Faixas sutis na textura de asfalto vs solo natural
	float road_weight = (w_asphalt + w_pad) / total;
	float final_var = mix(variation, mix(0.96, 1.04, micro_n), road_weight);

	ALBEDO = base_col * final_var;
	ROUGHNESS = mix(0.91, 0.80, w_asphalt / total);
	METALLIC = 0.0;
}
