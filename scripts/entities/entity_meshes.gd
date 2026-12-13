class_name EntityMeshes
extends RefCounted
## Malhas estilizadas de personagem, mochila e bicicleta (1 u = 1 m, pivô y = 0, frente -Z).

static var _cache: Dictionary[StringName, ArrayMesh] = {}


static func get_player_body_mesh() -> ArrayMesh:
	if _cache.has(&"player_body"):
		return _cache[&"player_body"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pants := Color(0.24, 0.34, 0.48)
	var boots := Color(0.28, 0.20, 0.14)
	var jacket := Color(0.84, 0.45, 0.24)
	var skin := Color(0.92, 0.77, 0.64)
	var hair := Color(0.24, 0.17, 0.12)
	var eyes := Color(0.12, 0.14, 0.18)

	# Botas (base exata em y = 0.0)
	_box(st, Vector3(-0.12, 0.08, -0.02), Vector3(0.16, 0.16, 0.24), boots)
	_box(st, Vector3(0.12, 0.08, -0.02), Vector3(0.16, 0.16, 0.24), boots)
	# Pernas
	_box(st, Vector3(-0.12, 0.48, 0.0), Vector3(0.15, 0.64, 0.17), pants)
	_box(st, Vector3(0.12, 0.48, 0.0), Vector3(0.15, 0.64, 0.17), pants)
	# Tronco / Jaqueta aconchegante
	_box(st, Vector3(0.0, 1.09, 0.0), Vector3(0.46, 0.58, 0.24), jacket)
	# Braços laterais
	_box(st, Vector3(-0.30, 1.05, 0.0), Vector3(0.13, 0.50, 0.15), jacket.darkened(0.08))
	_box(st, Vector3(0.30, 1.05, 0.0), Vector3(0.13, 0.50, 0.15), jacket.darkened(0.08))
	# Cabeça até y = 1.75 m
	_box(st, Vector3(0.0, 1.55, 0.0), Vector3(0.32, 0.34, 0.32), skin)
	# Gorro/cabelo estilizado no topo (y até 1.75 m)
	_box(st, Vector3(0.0, 1.71, 0.01), Vector3(0.34, 0.08, 0.34), hair)
	_box(st, Vector3(0.0, 1.59, 0.15), Vector3(0.33, 0.22, 0.06), hair)
	# Olhos voltados para frente -Z
	_box(st, Vector3(-0.07, 1.56, -0.165), Vector3(0.04, 0.05, 0.02), eyes)
	_box(st, Vector3(0.07, 1.56, -0.165), Vector3(0.04, 0.05, 0.02), eyes)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"player_vc", 0.86, false))
	_cache[&"player_body"] = mesh
	return mesh


## Mochila de acampamento (pivô local acoplado em %BackpackSlot nas costas do personagem).
static func get_backpack_mesh() -> ArrayMesh:
	if _cache.has(&"backpack"):
		return _cache[&"backpack"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pack_green := Color(0.25, 0.48, 0.32)
	var strap := Color(0.38, 0.26, 0.16)
	var tent_roll := Color(0.86, 0.66, 0.26)

	_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.36, 0.44, 0.20), pack_green)
	_box(st, Vector3(0.0, -0.08, 0.11), Vector3(0.26, 0.18, 0.06), pack_green.darkened(0.10))
	# Rolo da barraca amarrado no topo da mochila
	_box(st, Vector3(0.0, 0.27, 0.0), Vector3(0.42, 0.13, 0.13), tent_roll)
	# Cintas
	_box(st, Vector3(-0.11, 0.05, 0.105), Vector3(0.04, 0.36, 0.02), strap)
	_box(st, Vector3(0.11, 0.05, 0.105), Vector3(0.04, 0.36, 0.02), strap)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"player_vc", 0.88, false))
	_cache[&"backpack"] = mesh
	return mesh


## Bicicleta estilizada (1 u = 1 m, pneus tocando y = 0, frente em -Z).
static func get_bicycle_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle"):
		return _cache[&"bicycle"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tire := Color(0.14, 0.15, 0.16)
	var rim := Color(0.76, 0.78, 0.80)
	var frame := Color(0.86, 0.35, 0.24)
	var saddle := Color(0.24, 0.18, 0.13)
	var bag := Color(0.32, 0.50, 0.35)
	var lamp := Color(0.98, 0.92, 0.65)

	# Roda dianteira (-Z) e roda traseira (+Z), raio 0.34 m -> centro em y = 0.34 m (base em y = 0.0)
	_wheel(st, Vector3(0.0, 0.34, -0.56), 0.34, 0.07, 12, tire, rim)
	_wheel(st, Vector3(0.0, 0.34, 0.56), 0.34, 0.07, 12, tire, rim)

	# Quadro principal estilizado
	_box(st, Vector3(0.0, 0.58, 0.0), Vector3(0.06, 0.06, 0.98), frame)
	_box(st, Vector3(0.0, 0.72, -0.05), Vector3(0.06, 0.06, 0.72), frame)
	# Garfo dianteiro e tubo de direção (-Z)
	_box(st, Vector3(-0.055, 0.54, -0.50), Vector3(0.04, 0.44, 0.05), frame)
	_box(st, Vector3(0.055, 0.54, -0.50), Vector3(0.04, 0.44, 0.05), frame)
	_box(st, Vector3(0.0, 0.86, -0.44), Vector3(0.06, 0.36, 0.06), frame)
	# Guidão + manoplas
	_box(st, Vector3(0.0, 1.03, -0.44), Vector3(0.64, 0.05, 0.05), rim)
	_box(st, Vector3(-0.30, 1.03, -0.44), Vector3(0.12, 0.065, 0.065), saddle)
	_box(st, Vector3(0.30, 1.03, -0.44), Vector3(0.12, 0.065, 0.065), saddle)
	# Farol dianteiro (-Z)
	_box(st, Vector3(0.0, 0.94, -0.51), Vector3(0.09, 0.09, 0.08), lamp)
	# Tubo do selim + selim
	_box(st, Vector3(0.0, 0.74, 0.22), Vector3(0.055, 0.38, 0.055), frame)
	_box(st, Vector3(0.0, 0.94, 0.24), Vector3(0.17, 0.07, 0.28), saddle)
	# Garfo traseiro + bagageiro + alforjes laterais nômades
	_box(st, Vector3(-0.06, 0.50, 0.42), Vector3(0.04, 0.36, 0.34), frame)
	_box(st, Vector3(0.06, 0.50, 0.42), Vector3(0.04, 0.36, 0.34), frame)
	_box(st, Vector3(0.0, 0.73, 0.56), Vector3(0.24, 0.05, 0.42), rim)
	_box(st, Vector3(-0.16, 0.58, 0.58), Vector3(0.12, 0.26, 0.30), bag)
	_box(st, Vector3(0.16, 0.58, 0.58), Vector3(0.12, 0.26, 0.30), bag)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"bike_vc", 0.45, false))
	_cache[&"bicycle"] = mesh
	return mesh


## 1º Carro Velho Compacto (4.1 x 1.56 x 1.78 m, pivô y = 0 tocando pneus no chão, frente -Z).
static func get_old_car_mesh() -> ArrayMesh:
	if _cache.has(&"old_car"):
		return _cache[&"old_car"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var body_paint := Color(0.28, 0.56, 0.62)
	var roof_paint := Color(0.92, 0.88, 0.78)
	var bumper := Color(0.28, 0.29, 0.31)
	var glass := Color(0.68, 0.82, 0.90)
	var tire := Color(0.13, 0.14, 0.15)
	var rim := Color(0.76, 0.76, 0.74)
	var headlight := Color(1.0, 0.95, 0.74)
	var taillight := Color(0.86, 0.22, 0.20)
	var rack := Color(0.32, 0.24, 0.17)

	# 4 rodas (raio 0.34 m -> centro y = 0.34 m, base exata y = 0.0)
	for sx: float in [-0.82, 0.82]:
		for sz: float in [-1.26, 1.26]:
			_wheel(st, Vector3(sx, 0.34, sz), 0.34, 0.22, 12, tire, rim)

	# Chassi / lataria inferior (frente em -Z, comprimento 4.05 m, largura 1.76 m)
	_box(st, Vector3(0.0, 0.62, 0.0), Vector3(1.74, 0.56, 3.96), body_paint)
	# Capô frontal (-Z) levemente rebaixado + para-choques
	_box(st, Vector3(0.0, 0.42, -2.02), Vector3(1.78, 0.22, 0.16), bumper)
	_box(st, Vector3(0.0, 0.42, 2.02), Vector3(1.78, 0.22, 0.16), bumper)
	# Cabine / teto estilo perua/hatch retrô aconchegante (altura total 1.54 m)
	_box(st, Vector3(0.0, 1.18, 0.24), Vector3(1.56, 0.58, 2.18), roof_paint)
	# Para-brisa (-Z) e vidro traseiro (+Z) e janelas laterais
	_box(st, Vector3(0.0, 1.16, -0.86), Vector3(1.42, 0.44, 0.06), glass)
	_box(st, Vector3(0.0, 1.16, 1.34), Vector3(1.42, 0.44, 0.06), glass)
	_box(st, Vector3(-0.79, 1.16, 0.24), Vector3(0.06, 0.42, 1.88), glass)
	_box(st, Vector3(0.79, 1.16, 0.24), Vector3(0.06, 0.42, 1.88), glass)
	# Bagageiro de teto para barraca/equipamentos
	_box(st, Vector3(0.0, 1.51, 0.30), Vector3(1.26, 0.07, 1.44), rack)
	# Faróis (-Z) e lanternas traseiras (+Z)
	_box(st, Vector3(-0.60, 0.68, -1.99), Vector3(0.28, 0.18, 0.06), headlight)
	_box(st, Vector3(0.60, 0.68, -1.99), Vector3(0.28, 0.18, 0.06), headlight)
	_box(st, Vector3(-0.62, 0.68, 1.99), Vector3(0.26, 0.16, 0.06), taillight)
	_box(st, Vector3(0.62, 0.68, 1.99), Vector3(0.26, 0.16, 0.06), taillight)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"car_vc", 0.34, false))
	_cache[&"old_car"] = mesh
	return mesh


static func clear_cache() -> void:
	_cache.clear()


static func _wheel(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	width: float,
	sides: int,
	tire_col: Color,
	rim_col: Color
) -> void:
	var hw: float = width * 0.5
	var step: float = TAU / float(sides)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var y0: float = sin(a0) * radius
		var z0: float = cos(a0) * radius
		var y1: float = sin(a1) * radius
		var z1: float = cos(a1) * radius

		var l0: Vector3 = center + Vector3(-hw, y0, z0)
		var l1: Vector3 = center + Vector3(-hw, y1, z1)
		var r0: Vector3 = center + Vector3(hw, y0, z0)
		var r1: Vector3 = center + Vector3(hw, y1, z1)
		var cl: Vector3 = center + Vector3(-hw, 0.0, 0.0)
		var cr: Vector3 = center + Vector3(hw, 0.0, 0.0)

		# Banda de rodagem
		_tri(st, l0, r0, r1, tire_col)
		_tri(st, l0, r1, l1, tire_col)
		# Faces laterais (calota/aro estilizado)
		_tri(st, cl, l1, l0, rim_col)
		_tri(st, cr, r0, r1, rim_col)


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
	# Winding horário (CW) visto de fora no Godot 4
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
