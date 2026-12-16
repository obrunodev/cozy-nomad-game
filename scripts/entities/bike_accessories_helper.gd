class_name BikeAccessoriesHelper
extends RefCounted
## Constrói e alterna acessórios visuais da bicicleta: caixote de entrega e upgrade Alforje & Cestinha (#17).

static var _cache: Dictionary[StringName, ArrayMesh] = {}


static func build_accessories(bike: BicycleController) -> void:
	if bike == null or bike.bike_pivot == null:
		return

	# Caixote de madeira para bicos de entrega
	var crate := MeshInstance3D.new()
	crate.name = "DeliveryCargoCrate"
	crate.mesh = EntityMeshes.get_delivery_crate_mesh()
	crate.position = Vector3(0.0, 0.75, 0.56)
	crate.visible = false
	bike.bike_pivot.add_child(crate)
	bike.cargo_crate_mesh = crate

	# Cestinha frontal no guidão (acompanha o esterço via fork_pivot, acima do farol)
	var basket := MeshInstance3D.new()
	basket.name = "FrontHandlebarBasket"
	basket.mesh = get_front_basket_mesh()
	basket.position = Vector3(0.0, 0.30, -0.17)
	basket.visible = bike.pannier_equipped
	if bike.fork_pivot != null:
		bike.fork_pivot.add_child(basket)
	else:
		bike.bike_pivot.add_child(basket)

	# Alforjes reforçados laterais no bagageiro traseiro
	var bags := MeshInstance3D.new()
	bags.name = "RearPannierUpgrade"
	bags.mesh = get_rear_panniers_mesh()
	bags.position = Vector3(0.0, 0.56, 0.58)
	bags.visible = bike.pannier_equipped
	bike.bike_pivot.add_child(bags)

	bike.pannier_nodes = [basket, bags]


static func set_pannier_visible(bike: BicycleController, enabled: bool) -> void:
	if bike == null:
		return
	bike.pannier_equipped = enabled
	for n: Node3D in bike.pannier_nodes:
		if is_instance_valid(n):
			n.visible = enabled


static func get_front_basket_mesh() -> ArrayMesh:
	if _cache.has(&"bike_front_basket"):
		return _cache[&"bike_front_basket"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wicker := Color(0.76, 0.58, 0.34)
	var rim := Color(0.56, 0.38, 0.20)
	var strap := Color(0.28, 0.20, 0.14)
	var blanket := Color(0.86, 0.44, 0.24)

	# Base, paredes com espessura real e borda da cestinha
	_box(st, Vector3(0.0, 0.015, 0.0), Vector3(0.28, 0.03, 0.20), rim)
	_box(st, Vector3(0.0, 0.095, -0.09), Vector3(0.28, 0.14, 0.025), wicker)
	_box(st, Vector3(0.0, 0.095, 0.09), Vector3(0.28, 0.14, 0.025), wicker)
	_box(st, Vector3(-0.13, 0.095, 0.0), Vector3(0.025, 0.14, 0.16), wicker)
	_box(st, Vector3(0.13, 0.095, 0.0), Vector3(0.025, 0.14, 0.16), wicker)
	_box(st, Vector3(0.0, 0.168, 0.0), Vector3(0.30, 0.024, 0.22), rim)
	# Mantinha enrolada e presilhas de couro no guidão
	_box(st, Vector3(0.0, 0.09, 0.0), Vector3(0.21, 0.10, 0.13), blanket)
	_box(st, Vector3(-0.07, 0.11, 0.115), Vector3(0.03, 0.06, 0.035), strap)
	_box(st, Vector3(0.07, 0.11, 0.115), Vector3(0.03, 0.06, 0.035), strap)

	return _commit_mesh(st, &"bike_front_basket", &"bike_acc_vc", 0.84)


static func get_rear_panniers_mesh() -> ArrayMesh:
	if _cache.has(&"bike_rear_panniers"):
		return _cache[&"bike_rear_panniers"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var canvas := Color(0.84, 0.62, 0.22)
	var flap := Color(0.46, 0.28, 0.14)
	var pocket := Color(0.70, 0.48, 0.16)
	var buckle := Color(0.84, 0.78, 0.60)

	# Alforjes largos posicionados fora das bolsas finas originais (±0.16, 0.12 -> ±0.22, 0.15 sem z-fighting)
	for side: float in [-1.0, 1.0]:
		var cx: float = side * 0.225
		_box(st, Vector3(cx, 0.0, 0.0), Vector3(0.15, 0.30, 0.36), canvas)
		_box(st, Vector3(cx + side * 0.01, 0.125, 0.0), Vector3(0.15, 0.065, 0.37), flap)
		_box(st, Vector3(cx + side * 0.082, -0.02, 0.0), Vector3(0.028, 0.18, 0.24), pocket)
		_box(st, Vector3(cx + side * 0.085, 0.09, 0.0), Vector3(0.022, 0.04, 0.05), buckle)

	return _commit_mesh(st, &"bike_rear_panniers", &"bike_acc_vc", 0.86)


static func _commit_mesh(st: SurfaceTool, key: StringName, mat_key: StringName, roughness: float) -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(mat_key, roughness, false))
	_cache[key] = mesh
	return mesh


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
