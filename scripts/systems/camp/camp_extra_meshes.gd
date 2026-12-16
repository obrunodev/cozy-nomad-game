class_name CampExtraMeshes
extends RefCounted
## Malhas procedurais dos equipamentos extras personalizáveis do acampamento (Issue #17).
## Contrato: 1 u = 1 m, pivô no centro da base (y = 0), frente -Z, zero faces coplanares.

static var _cache: Dictionary[StringName, ArrayMesh] = {}


## Cadeira dobrável acolhedora (~0.66 x 0.88 x 0.64 m, pivô y = 0, frente -Z).
static func get_folding_chair_mesh() -> ArrayMesh:
	if _cache.has(&"folding_chair"):
		return _cache[&"folding_chair"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var metal := Color(0.28, 0.30, 0.33)
	var foot := Color(0.14, 0.15, 0.16)
	var canvas := Color(0.76, 0.42, 0.24)
	var canvas_dark := Color(0.60, 0.31, 0.18)
	var wood := Color(0.56, 0.38, 0.22)

	for sx: float in [-0.26, 0.26]:
		# Pernas em X com raios levemente distintos para evitar coplanaridade no cruzamento
		_strut(st, Vector3(sx, 0.02, -0.22), Vector3(sx, 0.42, 0.22), 0.016, metal)
		_strut(st, Vector3(sx, 0.02, 0.22), Vector3(sx, 0.42, -0.22), 0.014, metal)
		_box(st, Vector3(sx, 0.022, -0.22), Vector3(0.045, 0.044, 0.045), foot)
		_box(st, Vector3(sx, 0.022, 0.22), Vector3(0.045, 0.044, 0.045), foot)
		# Hastes do encosto e apoios de braço
		_strut(st, Vector3(sx, 0.40, 0.22), Vector3(sx, 0.87, 0.27), 0.017, metal)
		_strut(st, Vector3(sx, 0.41, -0.18), Vector3(sx, 0.59, -0.18), 0.015, metal)
		_box(st, Vector3(sx, 0.605, 0.03), Vector3(0.068, 0.038, 0.46), wood)

	# Assento e encosto em lona com espessura real
	_box(st, Vector3(0.0, 0.435, 0.0), Vector3(0.50, 0.048, 0.44), canvas)
	_box(st, Vector3(0.0, 0.435, -0.22), Vector3(0.51, 0.056, 0.055), canvas_dark)
	_box(st, Vector3(0.0, 0.69, 0.245), Vector3(0.49, 0.28, 0.046), canvas)
	_box(st, Vector3(0.0, 0.83, 0.265), Vector3(0.50, 0.05, 0.055), canvas_dark)
	# Porta-copo lateral direito
	_box(st, Vector3(0.30, 0.54, -0.14), Vector3(0.09, 0.11, 0.09), canvas_dark)

	return _commit_mesh(st, &"folding_chair", &"camp_extra_vc", 0.86)


## Hastes e fio do varal de luzinhas (~2.32 x 2.14 x 0.20 m, pivô y = 0).
static func get_camp_lights_mesh(include_unlit_bulbs: bool = false) -> ArrayMesh:
	var key: StringName = &"camp_lights_preview" if include_unlit_bulbs else &"camp_lights"
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stake := Color(0.24, 0.25, 0.27)
	var wood := Color(0.44, 0.30, 0.18)
	var wire := Color(0.14, 0.13, 0.12)
	var socket := Color(0.20, 0.20, 0.22)
	var bulb := Color(1.0, 0.90, 0.56)

	for sx: float in [-1.10, 1.10]:
		_box(st, Vector3(sx, 0.09, 0.0), Vector3(0.11, 0.18, 0.11), stake)
		_box(st, Vector3(sx, 1.11, 0.0), Vector3(0.075, 2.04, 0.075), wood)
		_box(st, Vector3(sx, 2.13, 0.0), Vector3(0.12, 0.05, 0.12), stake)

	var pa := Vector3(-1.08, 2.03, 0.0)
	var pb := Vector3(1.08, 2.03, 0.0)
	var segs: int = 6
	var prev_pt: Vector3 = pa
	for i: int in range(1, segs + 1):
		var t: float = float(i) / float(segs)
		var pt: Vector3 = pa.lerp(pb, t)
		pt.y -= sin(t * PI) * 0.28
		_strut(st, prev_pt, pt, 0.012, wire)
		if i < segs:
			_box(st, pt + Vector3(0.0, -0.045, 0.0), Vector3(0.046, 0.055, 0.046), socket)
			if include_unlit_bulbs:
				_box(st, pt + Vector3(0.0, -0.105, 0.0), Vector3(0.09, 0.10, 0.09), bulb)
		prev_pt = pt

	return _commit_mesh(st, key, &"camp_extra_vc", 0.84)


## Rádio portátil retrô (~0.40 x 0.36 x 0.22 m, pivô y = 0, frente -Z).
static func get_camp_radio_mesh() -> ArrayMesh:
	if _cache.has(&"camp_radio"):
		return _cache[&"camp_radio"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var feet := Color(0.15, 0.15, 0.16)
	var wood := Color(0.56, 0.34, 0.18)
	var cream := Color(0.92, 0.87, 0.74)
	var grille := Color(0.28, 0.24, 0.20)
	var brass := Color(0.86, 0.70, 0.30)
	var dial_glow := Color(0.98, 0.82, 0.42)
	var chrome := Color(0.76, 0.78, 0.80)

	# Pés tocando y = 0
	for sx: float in [-0.14, 0.14]:
		for sz: float in [-0.06, 0.06]:
			_box(st, Vector3(sx, 0.015, sz), Vector3(0.05, 0.03, 0.045), feet)

	# Caixa de madeira + painel creme frontal recuado em degrau limpo
	_box(st, Vector3(0.0, 0.145, 0.0), Vector3(0.38, 0.23, 0.18), wood)
	_box(st, Vector3(0.0, 0.145, -0.095), Vector3(0.34, 0.19, 0.022), cream)
	_box(st, Vector3(-0.06, 0.145, -0.112), Vector3(0.17, 0.14, 0.016), grille)
	_box(st, Vector3(0.095, 0.185, -0.112), Vector3(0.095, 0.048, 0.016), dial_glow)
	_box(st, Vector3(0.095, 0.11, -0.116), Vector3(0.048, 0.048, 0.022), brass)

	# Alça superior + antena telescópica
	_box(st, Vector3(-0.12, 0.285, 0.0), Vector3(0.026, 0.055, 0.032), chrome)
	_box(st, Vector3(0.12, 0.285, 0.0), Vector3(0.026, 0.055, 0.032), chrome)
	_box(st, Vector3(0.0, 0.32, 0.0), Vector3(0.28, 0.028, 0.036), wood.darkened(0.12))
	_strut(st, Vector3(0.14, 0.26, 0.05), Vector3(0.17, 0.47, 0.07), 0.008, chrome)
	_box(st, Vector3(0.17, 0.475, 0.07), Vector3(0.022, 0.022, 0.022), brass)

	return _commit_mesh(st, &"camp_radio", &"camp_extra_vc", 0.72)


## Tripé de celular (~0.58 x 1.44 x 0.58 m, pivô y = 0, câmera apontando para -Z).
static func get_camera_tripod_mesh() -> ArrayMesh:
	if _cache.has(&"camera_tripod"):
		return _cache[&"camera_tripod"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var metal := Color(0.20, 0.22, 0.25)
	var silver := Color(0.68, 0.70, 0.74)
	var foot := Color(0.12, 0.12, 0.13)
	var phone_body := Color(0.14, 0.15, 0.18)
	var screen_col := Color(0.32, 0.62, 0.86)
	var lens := Color(0.08, 0.10, 0.14)

	var leg_pts: Array[Vector3] = [
		Vector3(0.0, 0.02, -0.28),
		Vector3(-0.24, 0.02, 0.22),
		Vector3(0.24, 0.02, 0.22),
	]
	var hub := Vector3(0.0, 1.02, 0.0)
	for lp: Vector3 in leg_pts:
		_strut(st, lp, hub, 0.016, metal)
		_box(st, lp, Vector3(0.048, 0.040, 0.048), foot)
		_strut(st, lp.lerp(hub, 0.42), Vector3(0.0, 0.46, 0.0), 0.010, silver)

	# Coluna central + cabeça + garra + celular horizontal apontando lente para -Z
	_box(st, hub, Vector3(0.09, 0.06, 0.09), metal.darkened(0.12))
	_strut(st, hub, Vector3(0.0, 1.30, 0.0), 0.018, silver)
	_box(st, Vector3(0.0, 1.31, 0.0), Vector3(0.08, 0.055, 0.08), metal)
	_box(st, Vector3(0.0, 1.38, -0.02), Vector3(0.05, 0.12, 0.04), metal)
	_box(st, Vector3(0.0, 1.38, -0.042), Vector3(0.18, 0.10, 0.024), phone_body)
	_box(st, Vector3(0.0, 1.38, -0.025), Vector3(0.155, 0.082, 0.012), screen_col)
	_box(st, Vector3(-0.05, 1.40, -0.058), Vector3(0.038, 0.038, 0.016), lens)

	return _commit_mesh(st, &"camera_tripod", &"camp_extra_vc", 0.52)


## Placa decorativa 1.000 inscritos do VibeTube (~0.52 x 0.96 x 0.36 m, pivô y = 0, frente -Z).
static func get_vibetube_plaque_mesh() -> ArrayMesh:
	if _cache.has(&"vibetube_plaque"):
		return _cache[&"vibetube_plaque"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var easel := Color(0.46, 0.31, 0.18)
	var frame := Color(0.24, 0.16, 0.10)
	var gold := Color(0.94, 0.76, 0.28)
	var badge := Color(0.94, 0.32, 0.26)
	var play_white := Color(0.98, 0.96, 0.92)

	# Cavalete de madeira apoiado em y = 0
	_strut(st, Vector3(-0.20, 0.015, -0.10), Vector3(-0.04, 0.94, 0.03), 0.020, easel)
	_strut(st, Vector3(0.20, 0.015, -0.10), Vector3(0.04, 0.94, 0.03), 0.020, easel)
	_strut(st, Vector3(0.0, 0.015, 0.18), Vector3(0.0, 0.84, 0.03), 0.018, easel)
	_box(st, Vector3(0.0, 0.49, -0.03), Vector3(0.48, 0.045, 0.08), easel)

	# Moldura, placa dourada e emblema VibeTube na frente (-Z)
	_box(st, Vector3(0.0, 0.68, -0.025), Vector3(0.44, 0.33, 0.045), frame)
	_box(st, Vector3(0.0, 0.68, -0.052), Vector3(0.37, 0.26, 0.018), gold)
	_box(st, Vector3(0.0, 0.70, -0.066), Vector3(0.14, 0.10, 0.016), badge)
	_box(st, Vector3(0.005, 0.70, -0.078), Vector3(0.045, 0.045, 0.012), play_white)

	return _commit_mesh(st, &"vibetube_plaque", &"camp_extra_vc", 0.50)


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
