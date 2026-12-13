shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform sampler2D splat_b : filter_linear, repeat_disable;

uniform sampler2D tex_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float tile_scale = 0.28;
uniform float height_blend_depth = 0.14;
uniform float bump_strength = 0.28;

varying vec3 world_pos;
varying vec3 world_normal;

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
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Distorção orgânica leve (6-10 cm) nas bordas da máscara para eliminar degrau de grade sem criar blur
	vec2 edge_jitter = vec2(
		value_noise(world_pos.xz * 1.45) - 0.5,
		value_noise(world_pos.xz * 1.45 + vec2(19.3, 7.1)) - 0.5
	) * 0.0014;
	vec2 splat_uv = clamp(UV + edge_jitter, vec2(0.001), vec2(0.999));

	vec4 wa = texture(splat_a, splat_uv);
	vec4 wb = texture(splat_b, splat_uv);

	float w_grass = wa.r;
	float w_forest = wa.g;
	float w_dirt = wa.b;
	float w_gravel = wa.a;
	float w_sand = wb.r;
	float w_water = wb.g;
	float w_pad = wb.b;

	vec2 uv_world = world_pos.xz * tile_scale;
	vec4 s_grass = texture(tex_grass, uv_world);
	vec4 s_forest = texture(tex_forest, uv_world * 0.92);
	vec4 s_dirt = texture(tex_dirt, uv_world * 1.08);
	vec4 s_gravel = texture(tex_gravel, uv_world * 1.25);
	vec4 s_sand = texture(tex_sand, uv_world * 1.05);

	// Pátio da portaria/convivência usa cascalho aconchegante levemente terroso; leito d'água usa seixos escuros
	vec3 col_pad = mix(s_gravel.rgb * vec3(0.95, 0.90, 0.82), s_dirt.rgb, 0.24);
	vec3 col_water = s_sand.rgb * vec3(0.48, 0.54, 0.46);

	// Height-based blending nítido: cascalho e terra "mordem" a grama sem efeito aerógrafo borrado
	float sc_grass  = w_grass  + (s_grass.a  * 0.28) * step(0.02, w_grass);
	float sc_forest = w_forest + (s_forest.a * 0.28) * step(0.02, w_forest);
	float sc_dirt   = w_dirt   + (s_dirt.a   * 0.36) * step(0.02, w_dirt);
	float sc_gravel = w_gravel + (s_gravel.a * 0.42) * step(0.02, w_gravel);
	float sc_sand   = w_sand   + (s_sand.a   * 0.32) * step(0.02, w_sand);
	float sc_water  = w_water  + (s_sand.a   * 0.24) * step(0.02, w_water);
	float sc_pad    = w_pad    + (s_gravel.a * 0.40) * step(0.02, w_pad);

	float max_sc = max(
		max(max(sc_grass, sc_forest), max(sc_dirt, sc_gravel)),
		max(sc_sand, max(sc_water, sc_pad))
	);
	// Transição mais suave apenas entre grama e chão de floresta; estradas de cascalho/terra permanecem super nítidas
	float is_road_edge = clamp((w_dirt + w_gravel + w_pad + w_sand) * 2.0, 0.0, 1.0);
	float local_depth = mix(height_blend_depth * 2.2, height_blend_depth, is_road_edge);
	float floor_sc = max_sc - local_depth;

	float b_grass  = max(sc_grass  - floor_sc, 0.0);
	float b_forest = max(sc_forest - floor_sc, 0.0);
	float b_dirt   = max(sc_dirt   - floor_sc, 0.0);
	float b_gravel = max(sc_gravel - floor_sc, 0.0);
	float b_sand   = max(sc_sand   - floor_sc, 0.0);
	float b_water  = max(sc_water  - floor_sc, 0.0);
	float b_pad    = max(sc_pad    - floor_sc, 0.0);

	float b_sum = max(b_grass + b_forest + b_dirt + b_gravel + b_sand + b_water + b_pad, 0.0001);

	vec3 base_col = (
		s_grass.rgb  * b_grass
		+ s_forest.rgb * b_forest
		+ s_dirt.rgb   * b_dirt
		+ s_gravel.rgb * b_gravel
		+ s_sand.rgb   * b_sand
		+ col_water    * b_water
		+ col_pad      * b_pad
	) / b_sum;

	float blended_h = (
		s_grass.a  * b_grass
		+ s_forest.a * b_forest
		+ s_dirt.a   * b_dirt
		+ s_gravel.a * b_gravel
		+ s_sand.a   * b_sand
		+ s_sand.a   * b_water
		+ s_gravel.a * b_pad
	) / b_sum;

	// Afloramento rochoso sutil em barrancos muito íngremes (encostas e margens)
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float cliff_t = smoothstep(0.16, 0.34, slope);
	vec3 cliff_col = mix(vec3(0.44, 0.43, 0.40), vec3(0.54, 0.52, 0.48), s_gravel.a);
	base_col = mix(base_col, cliff_col, cliff_t * 0.72);

	// Variação macro natural suave (evita qualquer sensação de repetição sem embaçar o detalhe)
	float macro_n = value_noise(world_pos.xz * 0.045);
	float macro_var = mix(0.93, 1.07, macro_n);
	ALBEDO = base_col * macro_var;

	// Micro-relevo nítido derivado da altura das texturas (dFdx/dFdy) para cascalho, terra e folhas reagirem à luz
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float dhx = dFdx(blended_h);
	float dhy = dFdy(blended_h);
	vec3 surf_grad = normalize(cross(dpx, NORMAL)) * dhy - normalize(cross(dpy, NORMAL)) * dhx;
	if (length(surf_grad) < 10.0) {
		NORMAL = normalize(NORMAL - surf_grad * bump_strength);
	}

	float gravel_w = (b_gravel + b_pad) / b_sum;
	float dirt_w = b_dirt / b_sum;
	ROUGHNESS = clamp(0.94 - gravel_w * 0.09 - dirt_w * 0.05 - cliff_t * 0.06, 0.74, 0.96);
	METALLIC = 0.0;
}
