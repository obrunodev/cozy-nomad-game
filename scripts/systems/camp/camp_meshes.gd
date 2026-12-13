class_name CampMeshes
extends RefCounted
## Malhas estilizadas de acampamento (barraca com interior real + fogareiro/fogueira).
## Contrato: 1 u = 1 m, pivô no centro da base (y = 0), frente em -Z.

static var _cache: Dictionary[StringName, ArrayMesh] = {}


## Barraca estilizada (2.1 x 1.48 x 2.5 m) com espessura real, abertura em -Z e saco de dormir interno.
static func get_tent_mesh() -> ArrayMesh:
	if _cache.has(&"tent"):
		return _cache[&"tent"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var canvas_outer := Color(0.86, 0.62, 0.24)
	var canvas_inner := Color(0.74, 0.52, 0.22)
	var floor_mat := Color(0.24, 0.26, 0.28)
	var sleeping_bag := Color(0.26, 0.52, 0.36)
	var pillow := Color(0.92, 0.88, 0.78)
	var pole := Color(0.32, 0.24, 0.17)

	# Piso impermeável espesso (base exata y = 0.0)
	_box(st, Vector3(0.0, 0.03, 0.0), Vector3(2.10, 0.06, 2.50), floor_mat)

	# Paredes inclinadas esquerda e direita (espessura real 0.08 m, abertas na frente -Z)
	_sloped_wall(st, -1.0, 2.50, 1.05, 1.46, 0.08, canvas_outer, canvas_inner)
	_sloped_wall(st, 1.0, 2.50, 1.05, 1.46, 0.08, canvas_outer, canvas_inner)

	# Parede traseira fechada (+Z, espessura 0.08 m) em formato triangular
	_back_gable(st, 1.21, 1.04, 1.46, 0.08, canvas_outer.darkened(0.06), canvas_inner)

	# Pequenas abas laterais abertas na entrada frontal (-Z)
	_box(st, Vector3(-0.88, 0.34, -1.24), Vector3(0.28, 0.62, 0.07), canvas_outer.darkened(0.08))
	_box(st, Vector3(0.88, 0.34, -1.24), Vector3(0.28, 0.62, 0.07), canvas_outer.darkened(0.08))
	# Cumeeira / haste superior
	_box(st, Vector3(0.0, 1.45, 0.0), Vector3(0.08, 0.08, 2.58), pole)

	# Colchonete e saco de dormir acolhedor no interior
	_box(st, Vector3(0.0, 0.10, 0.18), Vector3(1.10, 0.10, 1.85), sleeping_bag)
	_box(st, Vector3(0.0, 0.17, 0.82), Vector3(0.66, 0.10, 0.36), pillow)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"camp_vc", 0.90, false))
	_cache[&"tent"] = mesh
	return mesh


## Fogareiro / fogueira de acampamento (0.95 x 0.58 x 0.95 m, pivô y = 0, frente -Z).
static func get_camp_stove_mesh() -> ArrayMesh:
	if _cache.has(&"camp_stove"):
		return _cache[&"camp_stove"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stone := Color(0.46, 0.46, 0.45)
	var wood := Color(0.38, 0.24, 0.14)
	var ember := Color(0.96, 0.44, 0.12)
	var iron := Color(0.18, 0.19, 0.21)

	# Anel de 8 pedras apoiadas em y = 0.0
	for i: int in 8:
		var ang: float = float(i) * (TAU / 8.0)
		var pos := Vector3(cos(ang) * 0.40, 0.09, sin(ang) * 0.40)
		_box(st, pos, Vector3(0.24, 0.18, 0.22), stone if i % 2 == 0 else stone.darkened(0.08))

	# Lenha cruzada + brasa central
	_box(st, Vector3(0.0, 0.11, 0.0), Vector3(0.56, 0.10, 0.12), wood)
	_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.12, 0.10, 0.56), wood.darkened(0.06))
	_box(st, Vector3(0.0, 0.20, 0.0), Vector3(0.22, 0.14, 0.22), ember)

	# Trempe / suporte de ferro + panelinha cozinhando
	_box(st, Vector3(-0.24, 0.24, 0.0), Vector3(0.05, 0.44, 0.05), iron)
	_box(st, Vector3(0.24, 0.24, 0.0), Vector3(0.05, 0.44, 0.05), iron)
	_box(st, Vector3(0.0, 0.44, 0.0), Vector3(0.54, 0.04, 0.34), iron)
	_box(st, Vector3(0.0, 0.53, 0.0), Vector3(0.32, 0.14, 0.32), iron.lightened(0.08))
	_box(st, Vector3(0.0, 0.55, -0.25), Vector3(0.06, 0.04, 0.22), wood)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"camp_vc", 0.88, false))
	_cache[&"camp_stove"] = mesh
	return mesh


static func clear_cache() -> void:
	_cache.clear()


static func _sloped_wall(
	st: SurfaceTool,
	side: float,
	length_z: float,
	half_w: float,
	peak_h: float,
	thick: float,
	col_out: Color,
	col_in: Color
) -> void:
	var hz: float = length_z * 0.5
	var bot_out := Vector3(side * half_w, 0.04, 0.0)
	var top_out := Vector3(side * 0.04, peak_h, 0.0)
	var slope_dir: Vector3 = (top_out - bot_out).normalized()
	var inward: Vector3 = Vector3(-side * slope_dir.y, -absf(slope_dir.x), 0.0).normalized() * thick
	var bot_in: Vector3 = bot_out + inward
	var top_in: Vector3 = top_out + inward

	var bo_f: Vector3 = bot_out + Vector3(0.0, 0.0, -hz)
	var bo_b: Vector3 = bot_out + Vector3(0.0, 0.0, hz)
	var to_f: Vector3 = top_out + Vector3(0.0, 0.0, -hz)
	var to_b: Vector3 = top_out + Vector3(0.0, 0.0, hz)

	var bi_f: Vector3 = bot_in + Vector3(0.0, 0.0, -hz)
	var bi_b: Vector3 = bot_in + Vector3(0.0, 0.0, hz)
	var ti_f: Vector3 = top_in + Vector3(0.0, 0.0, -hz)
	var ti_b: Vector3 = top_in + Vector3(0.0, 0.0, hz)

	if side < 0.0:
		# Lado esquerdo (-X)
		_quad(st, bo_f, bo_b, to_b, to_f, col_out)
		_quad(st, bi_b, bi_f, ti_f, ti_b, col_in)
		_quad(st, bi_f, bo_f, to_f, ti_f, col_out.darkened(0.08))
		_quad(st, bo_b, bi_b, ti_b, to_b, col_out.darkened(0.08))
	else:
		# Lado direito (+X)
		_quad(st, bo_b, bo_f, to_f, to_b, col_out)
		_quad(st, bi_f, bi_b, ti_b, ti_f, col_in)
		_quad(st, bo_f, bi_f, ti_f, to_f, col_out.darkened(0.08))
		_quad(st, bi_b, bo_b, to_b, ti_b, col_out.darkened(0.08))


static func _back_gable(
	st: SurfaceTool, z_pos: float, half_w: float, peak_h: float, thick: float, col_out: Color, col_in: Color
) -> void:
	var zo: float = z_pos + thick * 0.5
	var zi: float = z_pos - thick * 0.5
	var lo := Vector3(-half_w, 0.04, zo)
	var ro := Vector3(half_w, 0.04, zo)
	var to := Vector3(0.0, peak_h, zo)
	var li := Vector3(-half_w, 0.04, zi)
	var ri := Vector3(half_w, 0.04, zi)
	var ti := Vector3(0.0, peak_h, zi)

	# Face traseira (+Z) e interna (-Z)
	_tri(st, lo, ro, to, col_out)
	_tri(st, ri, li, ti, col_in)


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var p000: Vector3 = center + Vector3(-h.x, -h.y, -h.z)
	var p100: Vector3 = center + Vector3(h.x, -h.y, -h.z)
	var p110: Vector3 = center + Vector3(h.x, h.y, -h.z)
	var p010: Vector3 = center + Vector3(-h.x, h.y, -h.z)
	var p001: Vector3 = center + Vector3(-h.x, -h.y, h.z)
	var p101: Vector3 = center + Vector3(h.x, -h.y, h.z)
	var p111: Vector3 = center + Vector3(h.x, h.y, h.z)
	var p011: Vector3 = center + Vector3(-h.x, h.y, h.z)

	_quad(st, p100, p000, p010, p110, color)
	_quad(st, p001, p101, p111, p011, color)
	_quad(st, p000, p001, p011, p010, color.darkened(0.05))
	_quad(st, p101, p100, p110, p111, color.darkened(0.05))
	_quad(st, p011, p111, p110, p010, color.lightened(0.06))
	_quad(st, p000, p100, p101, p001, color.darkened(0.10))


static func _quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color
) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
