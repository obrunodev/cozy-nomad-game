class_name PropScatter
extends RefCounted
## Distribui floresta natural em bosques agrupados, sub-bosque (arbustos, samambaias, tocos, troncos) e clusters de pedras.
## Respeita estritamente a SurfaceMask (zero vazamento em estradas, água, ponte, lotes ou portaria).

const SCATTER_SEED: int = 990123

var pine_multimesh: MultiMeshInstance3D = null
var round_tree_multimesh: MultiMeshInstance3D = null
var bush_multimesh: MultiMeshInstance3D = null
var fern_multimesh: MultiMeshInstance3D = null
var rock_multimesh: MultiMeshInstance3D = null
var stump_multimesh: MultiMeshInstance3D = null
var log_multimesh: MultiMeshInstance3D = null
var grass_multimesh: MultiMeshInstance3D = null
var flower_multimesh: MultiMeshInstance3D = null
var collider_body: StaticBody3D = null

var tree_transforms: Array[Transform3D] = []
var rock_transforms: Array[Transform3D] = []
var grass_transforms: Array[Transform3D] = []


func populate(parent: Node3D, terrain: TerrainGenerator, layout: ValleyLayout) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCATTER_SEED

	var clump_noise := FastNoiseLite.new()
	clump_noise.seed = SCATTER_SEED + 41
	clump_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	clump_noise.frequency = 0.042

	var mask: SurfaceMask = terrain.surface_mask
	var pine_xforms: Array[Transform3D] = []
	var pine_colors: Array[Color] = []
	var round_xforms: Array[Transform3D] = []
	var round_colors: Array[Color] = []
	var bush_xforms: Array[Transform3D] = []
	var bush_colors: Array[Color] = []
	var fern_xforms: Array[Transform3D] = []
	var stump_xforms: Array[Transform3D] = []
	var log_xforms: Array[Transform3D] = []
	var flower_xforms: Array[Transform3D] = []

	tree_transforms.clear()
	rock_transforms.clear()
	grass_transforms.clear()

	# 1) Árvores em bosques densos (espaçamento 4.8-5.6 m) + parede florestal fechada fora da cerca
	var half: float = ValleyLayout.HALF_SIZE - 5.0
	var tree_step: float = 5.4
	var z: float = -half
	while z <= half:
		var x: float = -half
		while x <= half:
			var jx: float = x + rng.randf_range(-2.1, 2.1)
			var jz: float = z + rng.randf_range(-2.1, 2.1)
			var outside_fence: bool = not layout.is_inside_fence(jx, jz, -1.5)
			var clump_val: float = clump_noise.get_noise_2d(jx, jz) * 0.5 + 0.5
			var surf: int = mask.get_surface_at(jx, jz)

			var chance: float = 0.0
			if outside_fence:
				# Cinturão denso de floresta ao redor de toda a cerca (fecha horizonte 360°)
				chance = 0.86 if (surf == SurfaceMask.SurfaceType.FOREST_FLOOR or surf == SurfaceMask.SurfaceType.NATURAL_GRASS) else 0.0
			elif surf == SurfaceMask.SurfaceType.FOREST_FLOOR:
				chance = lerpf(0.24, 0.78, smoothstep(0.22, 0.76, clump_val))
			elif surf == SurfaceMask.SurfaceType.NATURAL_GRASS:
				chance = 0.28 if clump_val > 0.58 else 0.05

			if chance > 0.0 and rng.randf() <= chance and _can_place_tree(jx, jz, terrain, layout, outside_fence):
				var y: float = terrain.height_at(jx, jz)
				# 3 portes orgânicos: mudas (18%), médias (54%), altas de copa dominante (28%)
				var tier_roll: float = rng.randf()
				var s: float = 1.0
				if outside_fence:
					s = rng.randf_range(0.95, 1.55)
				elif tier_roll < 0.18:
					s = rng.randf_range(0.56, 0.76)
				elif tier_roll < 0.72:
					s = rng.randf_range(0.84, 1.16)
				else:
					s = rng.randf_range(1.18, 1.48)

				var rot_y: float = rng.randf_range(0.0, TAU)
				var xf := Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3(s, s, s)), Vector3(jx, y - 0.10, jz))
				var tint := Color(
					rng.randf_range(0.86, 1.06),
					rng.randf_range(0.88, 1.08),
					rng.randf_range(0.85, 1.04)
				)
				if outside_fence or (surf == SurfaceMask.SurfaceType.FOREST_FLOOR and rng.randf() < 0.72):
					pine_xforms.append(xf)
					pine_colors.append(tint)
				else:
					round_xforms.append(xf)
					round_colors.append(tint)
				tree_transforms.append(xf)
			x += tree_step
		z += tree_step

	# 2) Sub-bosque: arbustos agrupados ao pé das árvores e formando divisórias naturais entre lotes
	for txf: Transform3D in tree_transforms:
		if not layout.is_inside_fence(txf.origin.x, txf.origin.z, -8.0):
			continue
		if rng.randf() > 0.58:
			continue
		var sub_count: int = 1 if rng.randf() < 0.65 else 2
		for _b: int in sub_count:
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = rng.randf_range(1.2, 2.9)
			var bx: float = txf.origin.x + cos(ang) * dist
			var bz: float = txf.origin.z + sin(ang) * dist
			if not _can_place_understory(bx, bz, terrain, layout, 0.9):
				continue
			var by: float = terrain.height_at(bx, bz)
			var bs: float = rng.randf_range(0.72, 1.32)
			bush_xforms.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(bs, bs * rng.randf_range(0.82, 1.15), bs)),
				Vector3(bx, by - 0.06, bz)
			))
			bush_colors.append(Color(rng.randf_range(0.85, 1.08), rng.randf_range(0.88, 1.10), rng.randf_range(0.84, 1.04)))
			if bush_xforms.size() >= 320:
				break
		if bush_xforms.size() >= 320:
			break

	# 3) Samambaias concentradas perto do riacho, poço e sombra úmida das árvores
	for _i: int in 900:
		var fx: float = rng.randf_range(ValleyLayout.FENCE_MIN_X - 4.0, ValleyLayout.FENCE_MAX_X + 4.0)
		var fz: float = rng.randf_range(ValleyLayout.FENCE_MIN_Z - 4.0, ValleyLayout.FENCE_MAX_Z + 4.0)
		var wdist: float = layout.water_distance(fx, fz)
		var surf: int = mask.get_surface_at(fx, fz)
		if wdist > 14.0 and surf != SurfaceMask.SurfaceType.FOREST_FLOOR:
			continue
		if wdist > 14.0 and rng.randf() > 0.35:
			continue
		if not _can_place_understory(fx, fz, terrain, layout, 0.65):
			continue
		var fy: float = terrain.height_at(fx, fz)
		var fs: float = rng.randf_range(0.75, 1.35)
		fern_xforms.append(Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fs, fs, fs)),
			Vector3(fx, fy - 0.03, fz)
		))
		if fern_xforms.size() >= 220:
			break

	# 4) Pedras em aglomerados orgânicos (clusters de 2-4 rochas junto ao riacho, encostas e bosque)
	for _c: int in 240:
		var cx: float = rng.randf_range(-half + 6.0, half - 6.0)
		var cz: float = rng.randf_range(-half + 6.0, half - 6.0)
		var wdist: float = layout.water_distance(cx, cz)
		var slope: float = terrain.slope_at(cx, cz)
		# Favorece margens do riacho, encostas do mirante e chão de floresta
		if wdist > 10.0 and slope < 0.08 and rng.randf() > 0.32:
			continue
		if not _can_place_rock(cx, cz, terrain, layout):
			continue
		var cluster_n: int = rng.randi_range(2, 4)
		for k: int in cluster_n:
			var ang: float = rng.randf_range(0.0, TAU)
			var rdist: float = 0.0 if k == 0 else rng.randf_range(0.8, 2.3)
			var rx: float = cx + cos(ang) * rdist
			var rz: float = cz + sin(ang) * rdist
			if not _can_place_rock(rx, rz, terrain, layout):
				continue
			var ry: float = terrain.height_at(rx, rz)
			var rs: float = rng.randf_range(0.85, 1.45) if k == 0 else rng.randf_range(0.38, 0.82)
			rock_transforms.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.70, 1.05), rs)),
				Vector3(rx, ry - 0.08, rz)
			))
			if rock_transforms.size() >= 210:
				break
		if rock_transforms.size() >= 210:
			break

	# 5) Tocos e troncos caídos nas bordas da mata (dá história e escala natural)
	for _s: int in 260:
		var sx: float = rng.randf_range(ValleyLayout.FENCE_MIN_X + 3.0, ValleyLayout.FENCE_MAX_X - 3.0)
		var sz: float = rng.randf_range(ValleyLayout.FENCE_MIN_Z + 3.0, ValleyLayout.FENCE_MAX_Z - 3.0)
		if mask.get_surface_at(sx, sz) != SurfaceMask.SurfaceType.FOREST_FLOOR:
			continue
		if not _can_place_understory(sx, sz, terrain, layout, 1.5):
			continue
		var sy: float = terrain.height_at(sx, sz)
		if stump_xforms.size() < 26 and rng.randf() < 0.58:
			var ss: float = rng.randf_range(0.80, 1.25)
			stump_xforms.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ss, ss, ss)),
				Vector3(sx, sy - 0.04, sz)
			))
		elif log_xforms.size() < 20:
			var ls: float = rng.randf_range(0.85, 1.18)
			log_xforms.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, ls, ls)),
				Vector3(sx, sy - 0.05, sz)
			))
		if stump_xforms.size() >= 26 and log_xforms.size() >= 20:
			break

	var grass_colors: Array[Color] = []
	var flower_colors: Array[Color] = []

	# 6) Grama leve em pequenas moitinhas orgânicas (perto de árvores, bordas e manchas naturais)
	var grass_allowed := PackedInt32Array([
		SurfaceMask.SurfaceType.NATURAL_GRASS,
		SurfaceMask.SurfaceType.FOREST_FLOOR,
	])
	for _c: int in 2600:
		var cx: float = rng.randf_range(ValleyLayout.FENCE_MIN_X - 6.0, ValleyLayout.FENCE_MAX_X + 6.0)
		var cz: float = rng.randf_range(ValleyLayout.FENCE_MIN_Z - 6.0, ValleyLayout.FENCE_MAX_Z + 6.0)
		var clump_g: float = clump_noise.get_noise_2d(cx * 1.4, cz * 1.4) * 0.5 + 0.5
		if clump_g < 0.34 and rng.randf() > 0.25:
			continue
		if not mask.is_footprint_within_types(cx, cz, 0.85, grass_allowed):
			continue
		if layout.is_under_bridge_span(cx, cz, -2.0, 5.0):
			continue
		if _inside_camp_lot_core(cx, cz, layout, 4.0):
			continue
		if _inside_convivencia_core(cx, cz, layout):
			continue
		if Vector2(cx - 59.2, cz + 51.4).length() < 4.6:
			continue
		if terrain.slope_at(cx, cz) > 0.48:
			continue

		var patch_n: int = rng.randi_range(2, 4)
		var is_meadow: bool = mask.get_surface_at(cx, cz) == SurfaceMask.SurfaceType.NATURAL_GRASS
		for _p: int in patch_n:
			var ang: float = rng.randf_range(0.0, TAU)
			var rad: float = rng.randf_range(0.15, 0.85)
			var gx: float = cx + cos(ang) * rad
			var gz: float = cz + sin(ang) * rad
			if not mask.is_footprint_within_types(gx, gz, 0.55, grass_allowed):
				continue
			if _inside_camp_lot_core(gx, gz, layout, 3.8):
				continue
			var gy: float = terrain.height_at(gx, gz)
			var gs: float = rng.randf_range(0.72, 1.18)
			var gxf := Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(gs, gs * rng.randf_range(0.82, 1.12), gs)),
				Vector3(gx, gy - 0.015, gz)
			)
			var gtint := Color(
				rng.randf_range(0.90, 1.08),
				rng.randf_range(0.92, 1.08),
				rng.randf_range(0.88, 1.04)
			)
			if is_meadow and rng.randf() < 0.16 and flower_xforms.size() < 480:
				flower_xforms.append(gxf)
				flower_colors.append(gtint)
			elif grass_transforms.size() < 2300:
				grass_transforms.append(gxf)
				grass_colors.append(gtint)
		if grass_transforms.size() >= 2300 and flower_xforms.size() >= 480:
			break

	pine_multimesh = _create_multimesh("PineTrees", PropMeshes.get_pine_tree_mesh(), pine_xforms, 320.0, pine_colors)
	round_tree_multimesh = _create_multimesh("RoundTrees", PropMeshes.get_round_tree_mesh(), round_xforms, 320.0, round_colors)
	bush_multimesh = _create_multimesh("Bushes", PropMeshes.get_bush_mesh(), bush_xforms, 170.0, bush_colors)
	fern_multimesh = _create_multimesh("Ferns", PropMeshes.get_fern_mesh(), fern_xforms, 110.0)
	fern_multimesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rock_multimesh = _create_multimesh("Rocks", PropMeshes.get_rock_mesh(), rock_transforms, 200.0)
	stump_multimesh = _create_multimesh("Stumps", PropMeshes.get_stump_mesh(), stump_xforms, 160.0)
	log_multimesh = _create_multimesh("FallenLogs", PropMeshes.get_fallen_log_mesh(), log_xforms, 160.0)
	grass_multimesh = _create_multimesh("GrassTufts", PropMeshes.get_grass_tuft_mesh(), grass_transforms, 68.0, grass_colors)
	grass_multimesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flower_multimesh = _create_multimesh("Wildflowers", PropMeshes.get_wildflower_tuft_mesh(), flower_xforms, 64.0, flower_colors)
	flower_multimesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for mmi: MultiMeshInstance3D in get_all_multimeshes():
		parent.add_child(mmi)

	collider_body = _build_static_colliders(tree_transforms, rock_transforms, stump_xforms)
	parent.add_child(collider_body)


func get_all_multimeshes() -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	var all_list: Array[MultiMeshInstance3D] = [
		pine_multimesh, round_tree_multimesh, bush_multimesh, fern_multimesh,
		rock_multimesh, stump_multimesh, log_multimesh, grass_multimesh, flower_multimesh,
	]
	for mm: MultiMeshInstance3D in all_list:
		if mm != null:
			out.append(mm)
	return out


func _can_place_tree(
	x: float, z: float, terrain: TerrainGenerator, layout: ValleyLayout, outside_fence: bool
) -> bool:
	var margin: float = 1.6 if outside_fence else 1.8
	if not terrain.surface_mask.is_footprint_allowed_for_vegetation(x, z, 1.3, margin):
		return false
	if layout.is_under_bridge_span(x, z, -3.5, 8.0):
		return false
	if not outside_fence:
		# Mantém faixa limpa ao longo da própria cerca (evita tronco atravessando mourão)
		if absf(layout.fence_signed_distance(x, z)) < 2.2:
			return false
		if _inside_camp_lot_core(x, z, layout, 5.4):
			return false
		if _inside_scenic_clearing(x, z, layout, 0.85):
			return false
		if _inside_convivencia_core(x, z, layout):
			return false
		if layout.village_rect_distance(x, z) < 3.5:
			return false
	else:
		if absf(layout.fence_signed_distance(x, z)) < 2.4:
			return false
	if terrain.slope_at(x, z) > (0.70 if outside_fence else 0.44):
		return false
	return true


func _can_place_understory(
	x: float, z: float, terrain: TerrainGenerator, layout: ValleyLayout, radius: float
) -> bool:
	if not terrain.surface_mask.is_footprint_allowed_for_vegetation(x, z, radius, 0.9):
		return false
	if layout.is_under_bridge_span(x, z, -2.5, 6.0):
		return false
	if _inside_camp_lot_core(x, z, layout, 4.6):
		return false
	if _inside_scenic_clearing(x, z, layout, 0.72):
		return false
	if _inside_convivencia_core(x, z, layout):
		return false
	if Vector2(x - 59.2, z + 51.4).length() < 4.6:
		return false
	if layout.village_rect_distance(x, z) < 2.2:
		return false
	if terrain.slope_at(x, z) > 0.50:
		return false
	return true


func _can_place_rock(x: float, z: float, terrain: TerrainGenerator, layout: ValleyLayout) -> bool:
	var surf: int = terrain.surface_mask.get_surface_at(x, z)
	if (
		surf != SurfaceMask.SurfaceType.FOREST_FLOOR
		and surf != SurfaceMask.SurfaceType.SAND_BANK
		and surf != SurfaceMask.SurfaceType.NATURAL_GRASS
	):
		return false
	if not terrain.surface_mask.is_footprint_allowed_for_vegetation(x, z, 0.95, 1.0):
		return false
	if layout.is_under_bridge_span(x, z, -3.0, 6.0):
		return false
	if _inside_camp_lot_core(x, z, layout, 4.8):
		return false
	if _inside_scenic_clearing(x, z, layout, 0.68):
		return false
	if _inside_convivencia_core(x, z, layout):
		return false
	if Vector2(x - 59.2, z + 51.4).length() < 4.6:
		return false
	if layout.village_rect_distance(x, z) < 2.5:
		return false
	if terrain.slope_at(x, z) > 0.56:
		return false
	return true


func _inside_camp_lot_core(x: float, z: float, layout: ValleyLayout, pad_r: float) -> bool:
	var p := Vector2(x, z)
	for lot: Dictionary in layout.camp_lots:
		var center: Vector2 = lot["pos"]
		if p.distance_to(center) < pad_r:
			return true
	return false


func _inside_convivencia_core(x: float, z: float, layout: ValleyLayout) -> bool:
	return layout.convivencia_rect_distance(x, z) <= 1.2


func _inside_scenic_clearing(x: float, z: float, layout: ValleyLayout, ratio: float) -> bool:
	var p := Vector2(x, z)
	for spot: Dictionary in layout.scenic_spots:
		var center: Vector2 = spot["pos"]
		var r: float = float(spot["radius"]) * ratio
		if p.distance_to(center) < r:
			return true
	return false


func _create_multimesh(
	node_name: String,
	mesh: ArrayMesh,
	xforms: Array[Transform3D],
	vis_end: float,
	colors: Array[Color] = []
) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var use_col: bool = colors.size() == xforms.size() and not colors.is_empty()
	mm.use_colors = use_col
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if use_col:
			mm.set_instance_color(i, colors[i])
	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 16.0
	return mmi


func _build_static_colliders(
	trees: Array[Transform3D], rocks: Array[Transform3D], stumps: Array[Transform3D]
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "VegetationColliders"
	body.collision_layer = PhysicsLayers.WORLD_SOLID
	body.collision_mask = 0

	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.34
	trunk_shape.height = 2.6

	for xf: Transform3D in trees:
		var col := CollisionShape3D.new()
		col.shape = trunk_shape
		col.position = xf.origin + Vector3(0.0, 1.3, 0.0)
		body.add_child(col)

	var rock_shape := SphereShape3D.new()
	rock_shape.radius = 0.85
	for xf: Transform3D in rocks:
		var col := CollisionShape3D.new()
		col.shape = rock_shape
		var scale_avg: float = xf.basis.get_scale().x
		col.position = xf.origin + Vector3(0.0, 0.40 * scale_avg, 0.0)
		# Jolt exige escala uniforme em SphereShape3D dentro de CompoundShape
		col.scale = Vector3(scale_avg, scale_avg, scale_avg)
		body.add_child(col)

	var stump_shape := CylinderShape3D.new()
	stump_shape.radius = 0.42
	stump_shape.height = 0.60
	for xf: Transform3D in stumps:
		var col := CollisionShape3D.new()
		col.shape = stump_shape
		col.position = xf.origin + Vector3(0.0, 0.30, 0.0)
		body.add_child(col)

	return body
