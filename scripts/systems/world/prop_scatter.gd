class_name PropScatter
extends RefCounted
## Distribui vegetação e pedras via MultiMeshInstance3D respeitando estritamente a SurfaceMask.

const SCATTER_SEED: int = 990123

var pine_multimesh: MultiMeshInstance3D = null
var round_tree_multimesh: MultiMeshInstance3D = null
var rock_multimesh: MultiMeshInstance3D = null
var grass_multimesh: MultiMeshInstance3D = null
var collider_body: StaticBody3D = null

var tree_transforms: Array[Transform3D] = []
var rock_transforms: Array[Transform3D] = []
var grass_transforms: Array[Transform3D] = []


func populate(parent: Node3D, terrain: TerrainGenerator, layout: ValleyLayout) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCATTER_SEED

	var mask: SurfaceMask = terrain.surface_mask
	var pine_xforms: Array[Transform3D] = []
	var round_xforms: Array[Transform3D] = []
	rock_transforms.clear()
	grass_transforms.clear()
	tree_transforms.clear()

	# 1) Árvores (Pinheiros e Copas Redondas) em grade jittered para distribuição natural sem sobreposição
	var tree_spacing: float = 15.0
	var half: float = ValleyLayout.HALF_SIZE - 18.0
	var z: float = -half
	while z <= half:
		var x: float = -half
		while x <= half:
			var jx: float = x + rng.randf_range(-5.5, 5.5)
			var jz: float = z + rng.randf_range(-5.5, 5.5)
			var surf: int = mask.get_surface_at(jx, jz)
			if surf == SurfaceMask.SurfaceType.FOREST_FLOOR or surf == SurfaceMask.SurfaceType.NATURAL_GRASS:
				var density_chance: float = 0.72 if surf == SurfaceMask.SurfaceType.FOREST_FLOOR else 0.14
				if rng.randf() <= density_chance and _can_place_tree(jx, jz, terrain, layout):
					var y: float = terrain.height_at(jx, jz)
					var s: float = rng.randf_range(0.84, 1.24)
					var rot_y: float = rng.randf_range(0.0, TAU)
					var xf := Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3(s, s, s)), Vector3(jx, y - 0.08, jz))
					if surf == SurfaceMask.SurfaceType.FOREST_FLOOR and rng.randf() < 0.72:
						pine_xforms.append(xf)
					else:
						round_xforms.append(xf)
					tree_transforms.append(xf)
			x += tree_spacing
		z += tree_spacing

	# 2) Pedras estilizadas perto de margens, floresta e encostas suaves
	for _i: int in 900:
		var rx: float = rng.randf_range(-half, half)
		var rz: float = rng.randf_range(-half, half)
		var surf: int = mask.get_surface_at(rx, rz)
		if (
			surf != SurfaceMask.SurfaceType.FOREST_FLOOR
			and surf != SurfaceMask.SurfaceType.SAND_BANK
			and surf != SurfaceMask.SurfaceType.NATURAL_GRASS
		):
			continue
		if not mask.is_footprint_allowed_for_vegetation(rx, rz, 1.3, 1.4):
			continue
		if layout.is_under_bridge_span(rx, rz, -5.0, 12.0):
			continue
		if _inside_scenic_clearing(rx, rz, layout, 0.70):
			continue
		if terrain.slope_at(rx, rz) > 0.48:
			continue
		var ry: float = terrain.height_at(rx, rz)
		var rs: float = rng.randf_range(0.65, 1.45)
		var rxf := Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.75, 1.15), rs)),
			Vector3(rx, ry - 0.06, rz)
		)
		rock_transforms.append(rxf)
		if rock_transforms.size() >= 280:
			break

	# 3) Tufos de grama estilizada (somente em grama/floresta, zero em estrada/areia/água/platô)
	var grass_allowed := PackedInt32Array([
		SurfaceMask.SurfaceType.NATURAL_GRASS,
		SurfaceMask.SurfaceType.FOREST_FLOOR,
	])
	for _i: int in 7500:
		var gx: float = rng.randf_range(-half, half)
		var gz: float = rng.randf_range(-half, half)
		if not mask.is_footprint_within_types(gx, gz, 1.2, grass_allowed):
			continue
		if layout.is_under_bridge_span(gx, gz, -4.0, 10.0):
			continue
		if terrain.slope_at(gx, gz) > 0.52:
			continue
		var gy: float = terrain.height_at(gx, gz)
		var gs: float = rng.randf_range(0.80, 1.35)
		var gxf := Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(gs, gs, gs)),
			Vector3(gx, gy - 0.02, gz)
		)
		grass_transforms.append(gxf)
		if grass_transforms.size() >= 3200:
			break

	pine_multimesh = _create_multimesh("PineTrees", PropMeshes.get_pine_tree_mesh(), pine_xforms, 680.0)
	round_tree_multimesh = _create_multimesh("RoundTrees", PropMeshes.get_round_tree_mesh(), round_xforms, 680.0)
	rock_multimesh = _create_multimesh("Rocks", PropMeshes.get_rock_mesh(), rock_transforms, 300.0)
	grass_multimesh = _create_multimesh("GrassTufts", PropMeshes.get_grass_tuft_mesh(), grass_transforms, 130.0)
	grass_multimesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	parent.add_child(pine_multimesh)
	parent.add_child(round_tree_multimesh)
	parent.add_child(rock_multimesh)
	parent.add_child(grass_multimesh)

	collider_body = _build_static_colliders(tree_transforms, rock_transforms)
	parent.add_child(collider_body)


func get_all_multimeshes() -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for mm: MultiMeshInstance3D in [pine_multimesh, round_tree_multimesh, rock_multimesh, grass_multimesh]:
		if mm != null:
			out.append(mm)
	return out


func _can_place_tree(x: float, z: float, terrain: TerrainGenerator, layout: ValleyLayout) -> bool:
	if not terrain.surface_mask.is_footprint_allowed_for_vegetation(x, z, 2.2, 1.8):
		return false
	if layout.is_under_bridge_span(x, z, -6.0, 14.0):
		return false
	if _inside_scenic_clearing(x, z, layout, 0.78):
		return false
	if terrain.slope_at(x, z) > 0.42:
		return false
	return true


func _inside_scenic_clearing(x: float, z: float, layout: ValleyLayout, ratio: float) -> bool:
	var p := Vector2(x, z)
	for spot: Dictionary in layout.scenic_spots:
		var center: Vector2 = spot["pos"]
		var r: float = float(spot["radius"]) * ratio
		if p.distance_to(center) < r:
			return true
	return false


func _create_multimesh(
	node_name: String, mesh: ArrayMesh, xforms: Array[Transform3D], vis_end: float
) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 20.0
	return mmi


func _build_static_colliders(
	trees: Array[Transform3D], rocks: Array[Transform3D]
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "VegetationColliders"
	body.collision_layer = PhysicsLayers.WORLD_SOLID
	body.collision_mask = 0

	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.36
	trunk_shape.height = 2.6

	for xf: Transform3D in trees:
		var col := CollisionShape3D.new()
		col.shape = trunk_shape
		col.position = xf.origin + Vector3(0.0, 1.3, 0.0)
		body.add_child(col)

	var rock_shape := SphereShape3D.new()
	rock_shape.radius = 0.88
	for xf: Transform3D in rocks:
		var col := CollisionShape3D.new()
		col.shape = rock_shape
		var scale_avg: float = xf.basis.get_scale().x
		col.position = xf.origin + Vector3(0.0, 0.42 * scale_avg, 0.0)
		# Jolt exige escala uniforme em SphereShape3D dentro de CompoundShape
		col.scale = Vector3(scale_avg, scale_avg, scale_avg)
		body.add_child(col)

	return body
