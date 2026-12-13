class_name PropMeshes
extends RefCounted
## Construtor de malhas estilizadas/low-poly em 1 draw call por tipo (vertex colors).
## Contrato estrito: 1 u = 1 m, pivô no centro da base (y = 0), frente em -Z.

const GRASS_WIND_SHADER: Shader = preload("res://assets/materials/grass_cozy.gdshader")

static var _mesh_cache: Dictionary[StringName, ArrayMesh] = {}
static var _grass_shader_mat: ShaderMaterial = null


static func _get_grass_material() -> ShaderMaterial:
	if _grass_shader_mat == null:
		_grass_shader_mat = ShaderMaterial.new()
		_grass_shader_mat.shader = GRASS_WIND_SHADER
	return _grass_shader_mat


static func get_pine_tree_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"pine_tree"):
		return _mesh_cache[&"pine_tree"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tronco (base em y = 0.0)
	_append_prism(st, Vector3(0.0, 0.0, 0.0), 0.34, 0.22, 2.2, 6, Color(0.36, 0.24, 0.15))
	# 3 camadas de copa cônica estilizada (estilo aprovado)
	_append_prism(st, Vector3(0.0, 1.7, 0.0), 2.15, 0.25, 2.5, 7, Color(0.16, 0.36, 0.20))
	_append_prism(st, Vector3(0.0, 3.4, 0.0), 1.68, 0.20, 2.2, 7, Color(0.20, 0.42, 0.23))
	_append_prism(st, Vector3(0.0, 4.9, 0.0), 1.15, 0.04, 2.1, 7, Color(0.25, 0.48, 0.26))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.90, false))
	_mesh_cache[&"pine_tree"] = mesh
	return mesh


static func get_round_tree_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"round_tree"):
		return _mesh_cache[&"round_tree"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tronco
	_append_prism(st, Vector3(0.0, 0.0, 0.0), 0.36, 0.24, 2.6, 6, Color(0.41, 0.28, 0.18))
	# Copa frondosa em 3 blocos arredondados acolhedores (estilo aprovado)
	_append_octa_puff(st, Vector3(0.0, 3.8, 0.0), Vector3(1.85, 1.65, 1.85), Color(0.28, 0.52, 0.24))
	_append_octa_puff(st, Vector3(0.95, 3.3, 0.45), Vector3(1.20, 1.10, 1.20), Color(0.33, 0.57, 0.26))
	_append_octa_puff(st, Vector3(-0.85, 3.45, -0.50), Vector3(1.25, 1.15, 1.25), Color(0.24, 0.46, 0.21))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.90, false))
	_mesh_cache[&"round_tree"] = mesh
	return mesh


static func get_rock_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"rock"):
		return _mesh_cache[&"rock"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Rocha facetada com base exatamente em y = 0.0 (estilo aprovado)
	_append_prism(st, Vector3(0.0, 0.0, 0.0), 1.05, 0.85, 0.55, 7, Color(0.47, 0.48, 0.47))
	_append_prism(st, Vector3(0.08, 0.52, -0.05), 0.84, 0.36, 0.58, 7, Color(0.54, 0.55, 0.53))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"stone_vc", 0.92, false))
	_mesh_cache[&"rock"] = mesh
	return mesh


static func get_bush_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"bush"):
		return _mesh_cache[&"bush"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Moita estilizada de 3 puffs baixos apoiados no chão (sub-bosque e divisa natural entre lotes)
	_append_octa_puff(st, Vector3(0.0, 0.44, 0.0), Vector3(0.66, 0.54, 0.62), Color(0.22, 0.44, 0.20))
	_append_octa_puff(st, Vector3(0.42, 0.32, 0.24), Vector3(0.44, 0.38, 0.44), Color(0.28, 0.50, 0.23))
	_append_octa_puff(st, Vector3(-0.38, 0.34, -0.22), Vector3(0.46, 0.40, 0.44), Color(0.19, 0.39, 0.18))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.92, false))
	_mesh_cache[&"bush"] = mesh
	return mesh


static func get_fern_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"fern"):
		return _mesh_cache[&"fern"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var base_c := Color(0.18, 0.38, 0.16)
	var mid_c := Color(0.25, 0.49, 0.21)
	var tip_c := Color(0.35, 0.58, 0.24)

	# 6 folhas de samambaia arqueadas irradiando do centro (pivô y = 0)
	for i: int in 6:
		var ang: float = float(i) * (TAU / 6.0) + 0.18
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var p0 := Vector3(0.0, 0.04, 0.0)
		var m_l: Vector3 = dir * 0.46 + side * 0.17 + Vector3(0.0, 0.42, 0.0)
		var m_r: Vector3 = dir * 0.46 - side * 0.17 + Vector3(0.0, 0.42, 0.0)
		var tip: Vector3 = dir * 0.88 + Vector3(0.0, 0.26, 0.0)
		_add_tri_grad(st, p0, m_l, m_r, base_c, mid_c, mid_c)
		_add_tri_grad(st, m_l, tip, m_r, mid_c, tip_c, mid_c)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, _get_grass_material())
	_mesh_cache[&"fern"] = mesh
	return mesh


static func get_stump_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"stump"):
		return _mesh_cache[&"stump"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark := Color(0.36, 0.24, 0.15)
	var cut_wood := Color(0.68, 0.54, 0.36)
	_append_prism(st, Vector3(0.0, 0.0, 0.0), 0.44, 0.34, 0.54, 7, bark)
	_append_prism(st, Vector3(0.0, 0.53, 0.0), 0.31, 0.30, 0.04, 7, cut_wood)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.92, false))
	_mesh_cache[&"stump"] = mesh
	return mesh


static func get_fallen_log_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"fallen_log"):
		return _mesh_cache[&"fallen_log"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bark := Color(0.35, 0.24, 0.15)
	var moss := Color(0.28, 0.48, 0.22)
	var end_wood := Color(0.64, 0.50, 0.34)
	# Tronco caído estilizado horizontal ao longo de X (base apoiada em y = 0)
	_append_box(st, Vector3(0.0, 0.21, 0.0), Vector3(2.45, 0.42, 0.44), bark)
	_append_box(st, Vector3(-1.23, 0.21, 0.0), Vector3(0.04, 0.36, 0.38), end_wood)
	_append_box(st, Vector3(1.23, 0.21, 0.0), Vector3(0.04, 0.36, 0.38), end_wood)
	# Almofadas sutis de musgo sobre o tronco
	_append_box(st, Vector3(-0.35, 0.44, 0.02), Vector3(0.75, 0.06, 0.32), moss)
	_append_box(st, Vector3(0.55, 0.43, -0.04), Vector3(0.52, 0.05, 0.26), moss.lightened(0.06))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.92, false))
	_mesh_cache[&"fallen_log"] = mesh
	return mesh


static func get_grass_tuft_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"grass_tuft"):
		return _mesh_cache[&"grass_tuft"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 6 lâminas finas e levemente arqueadas (orgânicas e leves, sem triângulos duros de papel)
	var base_col := Color(0.27, 0.42, 0.20)
	var mid_col := Color(0.35, 0.51, 0.24)
	var tip_col := Color(0.45, 0.60, 0.29)
	var blade_specs: Array[Array] = [
		[0.0,  0.00, 0.00, 0.042, 0.25, 0.08],
		[1.05, 0.08, 0.04, 0.038, 0.21, 0.10],
		[2.15,-0.07, 0.06, 0.040, 0.24, 0.09],
		[3.20,-0.06,-0.07, 0.036, 0.19, 0.10],
		[4.35, 0.07,-0.06, 0.038, 0.22, 0.09],
		[5.40, 0.02, 0.09, 0.034, 0.17, 0.08],
	]
	for sp: Array in blade_specs:
		_append_grass_blade(
			st,
			float(sp[0]),
			Vector3(float(sp[1]), 0.0, float(sp[2])),
			float(sp[3]),
			float(sp[4]),
			float(sp[5]),
			base_col,
			mid_col,
			tip_col
		)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, _get_grass_material())
	_mesh_cache[&"grass_tuft"] = mesh
	return mesh


static func get_wildflower_tuft_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"wildflower_tuft"):
		return _mesh_cache[&"wildflower_tuft"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var base_col := Color(0.26, 0.41, 0.19)
	var mid_col := Color(0.35, 0.50, 0.24)
	var tip_col := Color(0.44, 0.58, 0.28)
	var blade_specs: Array[Array] = [
		[0.3,  0.00, 0.00, 0.036, 0.22, 0.07],
		[1.6,  0.07, 0.05, 0.034, 0.19, 0.09],
		[2.9, -0.07, 0.04, 0.034, 0.20, 0.08],
		[4.1, -0.04,-0.07, 0.032, 0.17, 0.09],
		[5.3,  0.06,-0.05, 0.032, 0.18, 0.08],
	]
	for sp: Array in blade_specs:
		_append_grass_blade(
			st,
			float(sp[0]),
			Vector3(float(sp[1]), 0.0, float(sp[2])),
			float(sp[3]),
			float(sp[4]),
			float(sp[5]),
			base_col,
			mid_col,
			tip_col
		)

	# 2 florzinhas silvestres delicadas (pétalas cruzadas fininhas, sem cubos pesados)
	_append_delicate_flower(st, Vector3(0.06, 0.23, 0.04), 0.048, Color(0.96, 0.88, 0.44))
	_append_delicate_flower(st, Vector3(-0.06, 0.20, -0.05), 0.042, Color(0.96, 0.94, 0.88))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, _get_grass_material())
	_mesh_cache[&"wildflower_tuft"] = mesh
	return mesh


static func get_fence_segment_mesh(seg_len: float = 4.0) -> ArrayMesh:
	var key := StringName("fence_seg_%d" % int(roundf(seg_len * 10.0)))
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var post_col := Color(0.36, 0.25, 0.16)
	var rail_col := Color(0.45, 0.32, 0.20)
	# Mourão esquerdo (base desce -0.25 m para acompanhar declives sem flutuar)
	_append_box(st, Vector3(-seg_len * 0.5, 0.55, 0.0), Vector3(0.18, 1.60, 0.18), post_col)
	# 2 réguas horizontais rústicas
	_append_box(st, Vector3(0.0, 0.54, 0.0), Vector3(seg_len, 0.11, 0.08), rail_col)
	_append_box(st, Vector3(0.0, 1.06, 0.0), Vector3(seg_len, 0.11, 0.08), rail_col.lightened(0.05))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.92, false))
	_mesh_cache[key] = mesh
	return mesh


static func get_border_log_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"border_log"):
		return _mesh_cache[&"border_log"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col := Color(0.42, 0.29, 0.18)
	_append_box(st, Vector3(0.0, 0.09, 0.0), Vector3(1.85, 0.22, 0.20), col)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"wood_foliage", 0.92, false))
	_mesh_cache[&"border_log"] = mesh
	return mesh


static func get_scenic_sign_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"scenic_sign"):
		return _mesh_cache[&"scenic_sign"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var post_col := Color(0.38, 0.25, 0.15)
	var board_col := Color(0.62, 0.46, 0.28)
	var roof_col := Color(0.27, 0.21, 0.16)
	_append_box(st, Vector3(-0.76, 1.025, 0.0), Vector3(0.14, 2.05, 0.14), post_col)
	_append_box(st, Vector3(0.76, 1.025, 0.0), Vector3(0.14, 2.05, 0.14), post_col)
	_append_box(st, Vector3(0.0, 1.52, 0.0), Vector3(1.88, 0.68, 0.10), board_col)
	_append_box(st, Vector3(0.0, 2.05, 0.0), Vector3(2.08, 0.12, 0.44), roof_col)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"sign_vc", 0.88, false))
	_mesh_cache[&"scenic_sign"] = mesh
	return mesh


static func get_human_scale_ref_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"human_ref"):
		return _mesh_cache[&"human_ref"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_append_box(st, Vector3(-0.12, 0.40, 0.0), Vector3(0.16, 0.80, 0.18), Color(0.24, 0.34, 0.50))
	_append_box(st, Vector3(0.12, 0.40, 0.0), Vector3(0.16, 0.80, 0.18), Color(0.24, 0.34, 0.50))
	_append_box(st, Vector3(0.0, 1.08, 0.0), Vector3(0.46, 0.58, 0.24), Color(0.84, 0.44, 0.24))
	_append_box(st, Vector3(0.0, 1.08, 0.22), Vector3(0.36, 0.46, 0.20), Color(0.28, 0.48, 0.34))
	_append_box(st, Vector3(0.0, 1.56, 0.0), Vector3(0.32, 0.38, 0.32), Color(0.92, 0.78, 0.65))
	_append_box(st, Vector3(0.0, 1.60, -0.17), Vector3(0.22, 0.08, 0.04), Color(0.14, 0.18, 0.24))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"ref_vc", 0.85, false))
	_mesh_cache[&"human_ref"] = mesh
	return mesh


static func clear_cache() -> void:
	_mesh_cache.clear()
	_grass_shader_mat = null


static func _append_grass_blade(
	st: SurfaceTool,
	yaw: float,
	origin: Vector3,
	half_w: float,
	height: float,
	lean: float,
	c_base: Color,
	c_mid: Color,
	c_tip: Color
) -> void:
	var out_dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var side_dir := Vector3(-out_dir.z, 0.0, out_dir.x)
	var b_l: Vector3 = origin - side_dir * half_w
	var b_r: Vector3 = origin + side_dir * half_w
	var m_l: Vector3 = origin + out_dir * (lean * 0.38) - side_dir * (half_w * 0.58) + Vector3(0.0, height * 0.54, 0.0)
	var m_r: Vector3 = origin + out_dir * (lean * 0.38) + side_dir * (half_w * 0.58) + Vector3(0.0, height * 0.54, 0.0)
	var tip: Vector3 = origin + out_dir * lean + Vector3(0.0, height, 0.0)

	_add_tri_grad(st, b_l, m_l, m_r, c_base, c_mid, c_mid)
	_add_tri_grad(st, b_l, m_r, b_r, c_base, c_mid, c_base)
	_add_tri_grad(st, m_l, tip, m_r, c_mid, c_tip, c_mid)


static func _append_delicate_flower(st: SurfaceTool, center: Vector3, radius: float, color: Color) -> void:
	var dark_c: Color = color.darkened(0.10)
	for k: int in 2:
		var ang: float = float(k) * (PI * 0.5)
		var d := Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		var p_a: Vector3 = center - d
		var p_b: Vector3 = center + d
		var p_top: Vector3 = center + Vector3(0.0, radius * 0.72, 0.0)
		var p_bot: Vector3 = center + Vector3(0.0, -radius * 0.35, 0.0)
		_add_tri_grad(st, p_a, p_top, p_b, dark_c, color, dark_c)
		_add_tri_grad(st, p_a, p_b, p_bot, dark_c, dark_c, dark_c)


static func _append_prism(
	st: SurfaceTool, base_center: Vector3, r_bot: float, r_top: float, height: float, sides: int, color: Color
) -> void:
	var top_center: Vector3 = base_center + Vector3(0.0, height, 0.0)
	var step: float = TAU / float(sides)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var b0: Vector3 = base_center + Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var b1: Vector3 = base_center + Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var t0: Vector3 = top_center + Vector3(cos(a0) * r_top, 0.0, sin(a0) * r_top)
		var t1: Vector3 = top_center + Vector3(cos(a1) * r_top, 0.0, sin(a1) * r_top)

		_add_tri(st, b0, t0, t1, color)
		_add_tri(st, b0, t1, b1, color)
		if r_top > 0.01:
			_add_tri(st, top_center, t1, t0, color.lightened(0.06))
		_add_tri(st, base_center, b0, b1, color.darkened(0.12))


static func _append_octa_puff(st: SurfaceTool, center: Vector3, radii: Vector3, color: Color) -> void:
	var sides: int = 8
	var top: Vector3 = center + Vector3(0.0, radii.y, 0.0)
	var bot: Vector3 = center - Vector3(0.0, radii.y * 0.78, 0.0)
	var step: float = TAU / float(sides)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var m0: Vector3 = center + Vector3(cos(a0) * radii.x, 0.0, sin(a0) * radii.z)
		var m1: Vector3 = center + Vector3(cos(a1) * radii.x, 0.0, sin(a1) * radii.z)
		_add_tri(st, top, m1, m0, color.lightened(0.05))
		_add_tri(st, bot, m0, m1, color.darkened(0.08))


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var p000: Vector3 = center + Vector3(-h.x, -h.y, -h.z)
	var p100: Vector3 = center + Vector3(h.x, -h.y, -h.z)
	var p110: Vector3 = center + Vector3(h.x, h.y, -h.z)
	var p010: Vector3 = center + Vector3(-h.x, h.y, -h.z)
	var p001: Vector3 = center + Vector3(-h.x, -h.y, h.z)
	var p101: Vector3 = center + Vector3(h.x, -h.y, h.z)
	var p111: Vector3 = center + Vector3(h.x, h.y, h.z)
	var p011: Vector3 = center + Vector3(-h.x, h.y, h.z)

	_add_quad(st, p100, p000, p010, p110, color)
	_add_quad(st, p001, p101, p111, p011, color)
	_add_quad(st, p000, p001, p011, p010, color.darkened(0.04))
	_add_quad(st, p101, p100, p110, p111, color.darkened(0.04))
	_add_quad(st, p011, p111, p110, p010, color.lightened(0.06))
	_add_quad(st, p000, p100, p101, p001, color.darkened(0.10))


static func _add_quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color
) -> void:
	_add_tri(st, a, b, c, color)
	_add_tri(st, a, c, d, color)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)


static func _add_tri_grad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color
) -> void:
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cc)
	st.add_vertex(c)
	st.set_color(cb)
	st.add_vertex(b)
