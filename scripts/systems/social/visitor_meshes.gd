class_name VisitorMeshes
extends RefCounted
## Malhas procedurais estilizadas para barracas visitantes coloridas, acessórios de NPCs e o mascote Pipoca.
## Contrato estrito: 1 u = 1 m, pivô na base (y = 0) ou na articulação exata, frente -Z, zero faces coplanares.

static var _cache: Dictionary[StringName, ArrayMesh] = {}


## Barraca estilizada colorida de visitante (~1.96 x 1.36 x 2.34 m, pivô y = 0, frente -Z).
static func get_visitor_tent_mesh(primary_col: Color, trim_col: Color) -> ArrayMesh:
	var key := StringName("vtent_%s_%s" % [primary_col.to_html(false), trim_col.to_html(false)])
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_ground := Color(0.20, 0.23, 0.26)
	var col_in := Color(0.82, 0.77, 0.65)
	var col_pole := Color(0.64, 0.66, 0.68)
	var col_rope := Color(0.86, 0.82, 0.70)
	var col_stake := Color(0.48, 0.46, 0.44)
	var col_mat := trim_col.lightened(0.16)

	var hw: float = 0.88
	var hl: float = 1.12
	var peak_h: float = 1.32
	var wall_t: float = 0.048

	# Piso impermeável em y = 0 + tapetinho na entrada (-Z)
	_box(st, Vector3(0.0, 0.028, 0.0), Vector3(hw * 2.0 + 0.04, 0.056, hl * 2.0 + 0.04), col_ground)
	_box(st, Vector3(0.0, 0.015, -hl - 0.28), Vector3(0.96, 0.03, 0.44), col_mat)

	# Paredes inclinadas + cumeeira + fundo fechado (recuado 1.5 cm sob beiral)
	_sloped_wall(st, -1.0, hl * 2.0, hw, peak_h, wall_t, primary_col, col_in)
	_sloped_wall(st, 1.0, hl * 2.0, hw, peak_h, wall_t, primary_col, col_in)
	_box(st, Vector3(-hw, 0.112, 0.0), Vector3(0.052, 0.10, hl * 2.02), trim_col)
	_box(st, Vector3(hw, 0.112, 0.0), Vector3(0.052, 0.10, hl * 2.02), trim_col)
	_box(st, Vector3(0.0, peak_h - 0.01, 0.0), Vector3(0.13, 0.065, hl * 2.06), trim_col)
	_back_gable(st, hl - wall_t * 0.5 - 0.015, hw, peak_h, wall_t, primary_col.darkened(0.06), col_in)

	# Hastes + abas frontais amarradas + cordas com estacas
	_strut(st, Vector3(-hw + 0.04, 0.0, -hl - 0.02), Vector3(0.0, peak_h + 0.01, -hl - 0.02), 0.018, col_pole)
	_strut(st, Vector3(hw - 0.04, 0.0, -hl - 0.02), Vector3(0.0, peak_h + 0.01, -hl - 0.02), 0.015, col_pole)
	_strut(st, Vector3(0.0, peak_h + 0.01, -hl - 0.07), Vector3(0.0, peak_h + 0.01, hl + 0.07), 0.022, col_pole)

	_box(st, Vector3(-0.68, 0.36, -hl - 0.02), Vector3(0.16, 0.60, 0.10), trim_col)
	_box(st, Vector3(0.68, 0.36, -hl - 0.02), Vector3(0.16, 0.60, 0.10), trim_col)
	_strut(st, Vector3(0.0, peak_h, -hl - 0.05), Vector3(0.0, 0.04, -hl - 0.44), 0.011, col_rope)
	_box(st, Vector3(0.0, 0.07, -hl - 0.44), Vector3(0.04, 0.14, 0.04), col_stake)
	_strut(st, Vector3(0.0, peak_h, hl + 0.05), Vector3(0.0, 0.04, hl + 0.44), 0.011, col_rope)
	_box(st, Vector3(0.0, 0.07, hl + 0.44), Vector3(0.04, 0.14, 0.04), col_stake)

	# Interior simples (colchonete + saco de dormir + travesseiro)
	_box(st, Vector3(0.0, 0.08, 0.06), Vector3(0.92, 0.05, 1.80), trim_col.darkened(0.15))
	_box(st, Vector3(0.0, 0.125, 0.14), Vector3(0.80, 0.065, 1.52), primary_col.lightened(0.12))
	_box(st, Vector3(0.0, 0.175, 0.72), Vector3(0.54, 0.085, 0.30), Color(0.92, 0.89, 0.82))

	return _commit_mesh(st, key, &"visitor_tent_vc", 0.90)


## Chapéu/gorro/viseira encaixado em HeadPivot->HairHatSlot sem z-fighting (folga >= 1.5 cm sobre cabelo).
static func get_hat_mesh(hat_style: StringName, col: Color) -> ArrayMesh:
	var key := StringName("vhat_%s_%s" % [String(hat_style), col.to_html(false)])
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match hat_style:
		&"beanie":
			_box(st, Vector3(0.0, 0.365, 0.0), Vector3(0.39, 0.12, 0.395), col)
			_box(st, Vector3(0.0, 0.305, 0.0), Vector3(0.41, 0.065, 0.415), col.darkened(0.16))
			_box(st, Vector3(0.0, 0.445, 0.0), Vector3(0.09, 0.075, 0.09), col.lightened(0.18))
		&"sun_hat":
			_box(st, Vector3(0.0, 0.375, 0.0), Vector3(0.60, 0.032, 0.60), col)
			_box(st, Vector3(0.0, 0.445, 0.0), Vector3(0.38, 0.11, 0.38), col.lightened(0.06))
			_box(st, Vector3(0.0, 0.405, 0.0), Vector3(0.396, 0.036, 0.396), Color(0.44, 0.24, 0.18))
		&"bucket_hat":
			_box(st, Vector3(0.0, 0.365, 0.0), Vector3(0.50, 0.036, 0.50), col)
			_box(st, Vector3(0.0, 0.435, 0.0), Vector3(0.38, 0.105, 0.38), col.darkened(0.06))
			_box(st, Vector3(0.0, 0.398, 0.0), Vector3(0.394, 0.032, 0.394), col.darkened(0.24))
		&"cap":
			_box(st, Vector3(0.0, 0.365, 0.005), Vector3(0.386, 0.105, 0.392), col)
			_box(st, Vector3(0.0, 0.325, -0.245), Vector3(0.28, 0.028, 0.15), col.darkened(0.14))
		_:
			# headband
			_box(st, Vector3(0.0, 0.275, 0.005), Vector3(0.388, 0.056, 0.394), col)

	return _commit_mesh(st, key, &"visitor_hat_vc", 0.88)


## Violão acústico leve (acoplado ao tronco de Leo do Violão, pivô no centro do bojo).
static func get_guitar_mesh() -> ArrayMesh:
	if _cache.has(&"v_guitar"):
		return _cache[&"v_guitar"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var spruce := Color(0.84, 0.62, 0.32)
	var mahogany := Color(0.54, 0.28, 0.14)
	var neck := Color(0.28, 0.18, 0.11)
	var dark := Color(0.12, 0.10, 0.09)

	_box(st, Vector3(0.0, -0.08, 0.0), Vector3(0.32, 0.24, 0.09), spruce)
	_box(st, Vector3(0.0, 0.09, 0.0), Vector3(0.25, 0.16, 0.09), spruce)
	_box(st, Vector3(0.0, 0.0, 0.025), Vector3(0.336, 0.38, 0.05), mahogany)
	_box(st, Vector3(0.0, 0.04, -0.050), Vector3(0.09, 0.09, 0.018), dark)
	_box(st, Vector3(0.0, -0.11, -0.050), Vector3(0.11, 0.032, 0.020), neck)
	_box(st, Vector3(0.0, 0.35, -0.005), Vector3(0.056, 0.38, 0.036), neck)
	_box(st, Vector3(0.0, 0.57, -0.005), Vector3(0.082, 0.09, 0.042), mahogany)

	return _commit_mesh(st, &"v_guitar", &"visitor_prop_vc", 0.68)


## Câmera fotográfica compacta pendurada no peito da Bia Fotógrafa.
static func get_camera_prop_mesh() -> ArrayMesh:
	if _cache.has(&"v_camera"):
		return _cache[&"v_camera"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var body_c := Color(0.20, 0.22, 0.24)
	var silver := Color(0.76, 0.78, 0.80)
	var lens := Color(0.14, 0.18, 0.24)

	_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.14, 0.09, 0.065), body_c)
	_box(st, Vector3(0.0, 0.048, 0.0), Vector3(0.132, 0.024, 0.060), silver)
	_box(st, Vector3(0.0, 0.0, -0.055), Vector3(0.068, 0.068, 0.055), lens)

	return _commit_mesh(st, &"v_camera", &"visitor_prop_vc", 0.55)


## Coraçãozinho low-poly flutuante para reação fofa do mascote Pipoca.
static func get_heart_mesh() -> ArrayMesh:
	if _cache.has(&"v_heart"):
		return _cache[&"v_heart"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pink := Color(1.0, 0.32, 0.42)
	var pink_hi := Color(1.0, 0.52, 0.58)
	_box(st, Vector3(-0.045, 0.035, 0.0), Vector3(0.082, 0.082, 0.044), pink_hi)
	_box(st, Vector3(0.045, 0.035, 0.0), Vector3(0.082, 0.082, 0.044), pink_hi)
	_box(st, Vector3(0.0, -0.015, 0.0), Vector3(0.14, 0.085, 0.048), pink)
	_box(st, Vector3(0.0, -0.072, 0.0), Vector3(0.075, 0.055, 0.042), pink)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, mat)
	_cache[&"v_heart"] = mesh
	return mesh


## Caminha e tigela do Pipoca perto da Recepção/Cantina (pivô y = 0).
static func get_pet_bed_and_bowl_mesh() -> ArrayMesh:
	if _cache.has(&"pet_bed_bowl"):
		return _cache[&"pet_bed_bowl"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wood := Color(0.46, 0.31, 0.19)
	var cushion := Color(0.84, 0.46, 0.26)
	var bolster := Color(0.72, 0.36, 0.20)
	var bowl := Color(0.74, 0.78, 0.82)
	var water := Color(0.32, 0.68, 0.86)
	var kibble := Color(0.48, 0.30, 0.16)

	_box(st, Vector3(0.0, 0.035, 0.0), Vector3(0.86, 0.07, 0.72), wood)
	_box(st, Vector3(0.0, 0.088, 0.0), Vector3(0.70, 0.055, 0.56), cushion)
	_box(st, Vector3(0.0, 0.12, 0.29), Vector3(0.82, 0.11, 0.11), bolster)
	_box(st, Vector3(-0.37, 0.12, -0.02), Vector3(0.11, 0.11, 0.52), bolster)
	_box(st, Vector3(0.37, 0.12, -0.02), Vector3(0.11, 0.11, 0.52), bolster)

	# Tigelas de água e ração ao lado
	_box(st, Vector3(0.62, 0.048, -0.14), Vector3(0.24, 0.096, 0.24), bowl)
	_box(st, Vector3(0.62, 0.098, -0.14), Vector3(0.17, 0.020, 0.17), water)
	_box(st, Vector3(0.62, 0.048, 0.16), Vector3(0.24, 0.096, 0.24), bowl)
	_box(st, Vector3(0.62, 0.100, 0.16), Vector3(0.17, 0.028, 0.17), kibble)

	return _commit_mesh(st, &"pet_bed_bowl", &"pet_prop_vc", 0.86)


## Tronco do mascote Pipoca (vira-lata caramelo, peito creme, coleira vermelha e plaquinha dourada).
static func get_pet_body_mesh() -> ArrayMesh:
	if _cache.has(&"pet_body"):
		return _cache[&"pet_body"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var caramel := Color(0.84, 0.58, 0.28)
	var cream := Color(0.95, 0.88, 0.72)
	var collar := Color(0.86, 0.24, 0.22)
	var tag := Color(0.96, 0.82, 0.28)

	_box(st, Vector3(0.0, 0.31, 0.0), Vector3(0.24, 0.22, 0.48), caramel)
	_box(st, Vector3(0.0, 0.295, -0.225), Vector3(0.20, 0.17, 0.07), cream)
	_box(st, Vector3(0.0, 0.195, 0.02), Vector3(0.18, 0.03, 0.34), cream)
	_box(st, Vector3(0.0, 0.365, -0.20), Vector3(0.264, 0.058, 0.076), collar)
	_box(st, Vector3(0.0, 0.312, -0.252), Vector3(0.048, 0.052, 0.024), tag)

	return _commit_mesh(st, &"pet_body", &"pet_vc", 0.86)


## Cabeça do Pipoca (pivô no pescoço, frente -Z).
static func get_pet_head_mesh() -> ArrayMesh:
	if _cache.has(&"pet_head"):
		return _cache[&"pet_head"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var caramel := Color(0.85, 0.60, 0.30)
	var cream := Color(0.95, 0.87, 0.72)
	var nose := Color(0.14, 0.11, 0.10)
	var eye := Color(0.10, 0.09, 0.08)
	var tongue := Color(0.95, 0.48, 0.54)

	_box(st, Vector3(0.0, 0.09, -0.04), Vector3(0.22, 0.20, 0.22), caramel)
	_box(st, Vector3(0.0, 0.045, -0.175), Vector3(0.125, 0.095, 0.11), cream)
	_box(st, Vector3(0.0, 0.075, -0.236), Vector3(0.054, 0.040, 0.032), nose)
	_box(st, Vector3(0.0, -0.004, -0.195), Vector3(0.044, 0.024, 0.040), tongue)
	_box(st, Vector3(-0.058, 0.12, -0.156), Vector3(0.034, 0.042, 0.024), eye)
	_box(st, Vector3(0.058, 0.12, -0.156), Vector3(0.034, 0.042, 0.024), eye)

	return _commit_mesh(st, &"pet_head", &"pet_vc", 0.84)


## Orelha caidinha articulada do Pipoca.
static func get_pet_ear_mesh() -> ArrayMesh:
	if _cache.has(&"pet_ear"):
		return _cache[&"pet_ear"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_box(st, Vector3(0.0, -0.068, 0.0), Vector3(0.054, 0.145, 0.092), Color(0.68, 0.42, 0.18))
	return _commit_mesh(st, &"pet_ear", &"pet_vc", 0.88)


## Patinha articulada do Pipoca (pivô em y = 0.22, patinha toca exatamente y = 0.0).
static func get_pet_leg_mesh() -> ArrayMesh:
	if _cache.has(&"pet_leg"):
		return _cache[&"pet_leg"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var caramel := Color(0.82, 0.56, 0.27)
	var paw := Color(0.95, 0.89, 0.76)
	_box(st, Vector3(0.0, -0.09, 0.0), Vector3(0.070, 0.18, 0.074), caramel)
	_box(st, Vector3(0.0, -0.19, -0.012), Vector3(0.078, 0.06, 0.096), paw)

	return _commit_mesh(st, &"pet_leg", &"pet_vc", 0.86)


## Rabinho articulado do Pipoca (pivô na garupa, pontinha creme).
static func get_pet_tail_mesh() -> ArrayMesh:
	if _cache.has(&"pet_tail"):
		return _cache[&"pet_tail"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var caramel := Color(0.84, 0.58, 0.28)
	var cream := Color(0.96, 0.90, 0.76)
	_box(st, Vector3(0.0, 0.09, 0.035), Vector3(0.056, 0.18, 0.056), caramel)
	_box(st, Vector3(0.0, 0.195, 0.050), Vector3(0.062, 0.06, 0.062), cream)

	return _commit_mesh(st, &"pet_tail", &"pet_vc", 0.86)


static func clear_cache() -> void:
	_cache.clear()


static func _commit_mesh(
	st: SurfaceTool, cache_key: StringName, mat_key: StringName, roughness: float
) -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(mat_key, roughness, false))
	_cache[cache_key] = mesh
	return mesh


static func _sloped_wall(
	st: SurfaceTool, side: float, length_z: float, half_w: float, peak_h: float, thick: float, col_out: Color, col_in: Color
) -> void:
	var hz: float = length_z * 0.5
	var bot_out := Vector3(side * half_w, 0.03, 0.0)
	var top_out := Vector3(side * 0.03, peak_h, 0.0)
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
		_quad(st, bo_f, bo_b, to_b, to_f, col_out)
		_quad(st, bi_b, bi_f, ti_f, ti_b, col_in)
		_quad(st, bi_f, bo_f, to_f, ti_f, col_out.darkened(0.08))
		_quad(st, bo_b, bi_b, ti_b, to_b, col_out.darkened(0.08))
	else:
		_quad(st, bo_b, bo_f, to_f, to_b, col_out)
		_quad(st, bi_f, bi_b, ti_b, ti_f, col_in)
		_quad(st, bo_f, bi_f, ti_f, to_f, col_out.darkened(0.08))
		_quad(st, bi_b, bo_b, to_b, ti_b, col_out.darkened(0.08))


static func _back_gable(
	st: SurfaceTool, z_pos: float, half_w: float, peak_h: float, thick: float, col_out: Color, col_in: Color
) -> void:
	var zo: float = z_pos + thick * 0.5
	var zi: float = z_pos - thick * 0.5
	_tri(st, Vector3(-half_w, 0.03, zo), Vector3(half_w, 0.03, zo), Vector3(0.0, peak_h, zo), col_out)
	_tri(st, Vector3(half_w, 0.03, zi), Vector3(-half_w, 0.03, zi), Vector3(0.0, peak_h, zi), col_in)


static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.001:
		return
	var z_axis: Vector3 = dir / length
	var up_ref: Vector3 = Vector3.UP if absf(z_axis.y) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = up_ref.cross(z_axis).normalized() * radius
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized() * radius
	var a0: Vector3 = a - x_axis - y_axis
	var a1: Vector3 = a + x_axis - y_axis
	var a2: Vector3 = a + x_axis + y_axis
	var a3: Vector3 = a - x_axis + y_axis
	var b0: Vector3 = b - x_axis - y_axis
	var b1: Vector3 = b + x_axis - y_axis
	var b2: Vector3 = b + x_axis + y_axis
	var b3: Vector3 = b - x_axis + y_axis
	_quad(st, a0, a1, b1, b0, color)
	_quad(st, a1, a2, b2, b1, color.darkened(0.05))
	_quad(st, a2, a3, b3, b2, color.lightened(0.04))
	_quad(st, a3, a0, b0, b3, color.darkened(0.05))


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


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
