class_name PropMeshes
extends RefCounted
## Construtor de malhas estilizadas/low-poly em 1 draw call por tipo (vertex colors).
## Contrato estrito: 1 u = 1 m, pivô no centro da base (y = 0), frente em -Z.

static var _mesh_cache: Dictionary[StringName, ArrayMesh] = {}


static func get_pine_tree_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"pine_tree"):
		return _mesh_cache[&"pine_tree"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tronco (base em y = 0.0)
	_append_prism(st, Vector3(0.0, 0.0, 0.0), 0.34, 0.22, 2.2, 6, Color(0.36, 0.24, 0.15))
	# 3 camadas de copa cônica estilizada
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
	# Copa frondosa em 3 blocos arredondados acolhedores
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

	# Rocha facetada com base exatamente em y = 0.0
	_append_prism(st, Vector3(0.0, 0.0, 0.0), 1.05, 0.85, 0.55, 7, Color(0.47, 0.48, 0.47))
	_append_prism(st, Vector3(0.08, 0.52, -0.05), 0.84, 0.36, 0.58, 7, Color(0.54, 0.55, 0.53))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"stone_vc", 0.92, false))
	_mesh_cache[&"rock"] = mesh
	return mesh


static func get_grass_tuft_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"grass_tuft"):
		return _mesh_cache[&"grass_tuft"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var base_col := Color(0.29, 0.49, 0.22)
	var tip_col := Color(0.46, 0.68, 0.30)
	for i: int in 3:
		var ang: float = float(i) * (PI / 3.0)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var left: Vector3 = -dir * 0.24
		var right: Vector3 = dir * 0.24
		var tip: Vector3 = Vector3(dir.z * 0.06, 0.44, -dir.x * 0.06)
		st.set_color(base_col)
		st.add_vertex(left)
		st.set_color(base_col)
		st.add_vertex(right)
		st.set_color(tip_col)
		st.add_vertex(tip)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"grass_vc", 0.92, true))
	_mesh_cache[&"grass_tuft"] = mesh
	return mesh


static func get_scenic_sign_mesh() -> ArrayMesh:
	if _mesh_cache.has(&"scenic_sign"):
		return _mesh_cache[&"scenic_sign"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var post_col := Color(0.38, 0.25, 0.15)
	var board_col := Color(0.62, 0.46, 0.28)
	var roof_col := Color(0.27, 0.21, 0.16)
	# Dois postes de base y = 0.0 até y = 2.05 m
	_append_box(st, Vector3(-0.76, 1.025, 0.0), Vector3(0.14, 2.05, 0.14), post_col)
	_append_box(st, Vector3(0.76, 1.025, 0.0), Vector3(0.14, 2.05, 0.14), post_col)
	# Tábua central (espessura real 0.10 m; frente voltada para -Z)
	_append_box(st, Vector3(0.0, 1.52, 0.0), Vector3(1.88, 0.68, 0.10), board_col)
	# Pequena cobertura protetora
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

	# Gabarito estilizado de 1.75 m (pivô y = 0.0, visor voltado para frente -Z)
	_append_box(st, Vector3(-0.12, 0.40, 0.0), Vector3(0.16, 0.80, 0.18), Color(0.24, 0.34, 0.50))
	_append_box(st, Vector3(0.12, 0.40, 0.0), Vector3(0.16, 0.80, 0.18), Color(0.24, 0.34, 0.50))
	_append_box(st, Vector3(0.0, 1.08, 0.0), Vector3(0.46, 0.58, 0.24), Color(0.84, 0.44, 0.24))
	# Mochila nas costas (+Z)
	_append_box(st, Vector3(0.0, 1.08, 0.22), Vector3(0.36, 0.46, 0.20), Color(0.28, 0.48, 0.34))
	# Cabeça até y = 1.75 m
	_append_box(st, Vector3(0.0, 1.56, 0.0), Vector3(0.32, 0.38, 0.32), Color(0.92, 0.78, 0.65))
	# Visor/faixa frontal indicando frente -Z
	_append_box(st, Vector3(0.0, 1.60, -0.17), Vector3(0.22, 0.08, 0.04), Color(0.14, 0.18, 0.24))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"ref_vc", 0.85, false))
	_mesh_cache[&"human_ref"] = mesh
	return mesh


static func clear_cache() -> void:
	_mesh_cache.clear()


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

		# Face lateral (winding externo CCW visto de fora)
		_add_tri(st, b0, t0, t1, color)
		_add_tri(st, b0, t1, b1, color)
		# Tampa superior
		if r_top > 0.01:
			_add_tri(st, top_center, t1, t0, color.lightened(0.06))
		# Tampa inferior (evita buraco visto de baixo)
		_add_tri(st, base_center, b0, b1, color.darkened(0.12))


static func _append_octa_puff(st: SurfaceTool, center: Vector3, radii: Vector3, color: Color) -> void:
	# Poliedro baixo-polígono de 16 triângulos (base + faixa média + topo)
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

	# -Z (frente)
	_add_quad(st, p100, p000, p010, p110, color)
	# +Z (trás)
	_add_quad(st, p001, p101, p111, p011, color)
	# -X (esquerda)
	_add_quad(st, p000, p001, p011, p010, color.darkened(0.04))
	# +X (direita)
	_add_quad(st, p101, p100, p110, p111, color.darkened(0.04))
	# +Y (topo)
	_add_quad(st, p011, p111, p110, p010, color.lightened(0.06))
	# -Y (fundo)
	_add_quad(st, p000, p100, p101, p001, color.darkened(0.10))


static func _add_quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color
) -> void:
	_add_tri(st, a, b, c, color)
	_add_tri(st, a, c, d, color)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	# Godot 4 usa winding horário (CW) visto de fora como front-face
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
