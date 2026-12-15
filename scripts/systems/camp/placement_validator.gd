class_name PlacementValidator
extends RefCounted
## Valida espaço livre para montar barraca ou fogareiro (modo híbrido: lotes preparados + clareiras livres).
## Usa SurfaceMask + raycast na camada TERRAIN (decks) + inclinação + intersect_shape() (Jolt).

const MAX_CAMP_SLOPE: float = 0.11

static var ALLOWED_SURFACES: PackedInt32Array = PackedInt32Array([
	SurfaceMask.SurfaceType.NATURAL_GRASS,
	SurfaceMask.SurfaceType.FOREST_FLOOR,
	SurfaceMask.SurfaceType.SAND_BANK,
])


class ValidationResult:
	extends RefCounted
	var valid: bool = false
	var reason: String = ""
	var ground_y: float = 0.0
	var max_slope: float = 0.0


## Valida se um objeto com caixa (footprint_size) orientado em (world_pos, yaw) pode ser montado.
static func validate_placement(
	world_3d: World3D,
	terrain: TerrainGenerator,
	layout: ValleyLayout,
	world_xz: Vector2,
	yaw: float,
	footprint_size: Vector3,
	exclude_rids: Array[RID] = [],
	occupied_lots: Array[StringName] = []
) -> ValidationResult:
	var res := ValidationResult.new()
	if terrain == null or layout == null or terrain.surface_mask == null:
		res.reason = "Terreno indisponível"
		return res

	var mask: SurfaceMask = terrain.surface_mask
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state if world_3d != null else null
	var hx: float = footprint_size.x * 0.5
	var hz: float = footprint_size.z * 0.5
	var rot := Basis(Vector3.UP, yaw)

	var sample_local: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(-hx, 0.0, -hz),
		Vector3(hx, 0.0, -hz),
		Vector3(-hx, 0.0, hz),
		Vector3(hx, 0.0, hz),
	]

	var center_y: float = _surface_height_at(space, terrain, world_xz.x, world_xz.y)
	res.ground_y = center_y

	# 1) Dentro da cerca + superfície válida (lote preparado OU clareira natural livre) + fora da ponte e água
	var min_y: float = center_y
	var max_y: float = center_y
	var all_in_lot: bool = true
	for lp: Vector3 in sample_local:
		var wp: Vector3 = rot * lp + Vector3(world_xz.x, 0.0, world_xz.y)
		if not layout.is_inside_fence(wp.x, wp.z, 2.2):
			res.reason = "Fora da área cercada do camping"
			return res
		if layout.is_under_bridge_span(wp.x, wp.z, -3.0, 5.0):
			res.reason = "Muito perto da ponte"
			return res
		var lot: Dictionary = layout.get_camp_lot_at(wp.x, wp.z, 0.5)
		var in_lot: bool = not lot.is_empty()
		if in_lot and occupied_lots.has(lot["id"] as StringName):
			res.reason = "Lote ocupado por campista visitante"
			return res
		if not in_lot:
			all_in_lot = false
		var surf: int = mask.get_surface_at(wp.x, wp.z)
		if not in_lot and not ALLOWED_SURFACES.has(surf):
			res.reason = _surface_reject_reason(surf)
			return res
		if in_lot and (surf == SurfaceMask.SurfaceType.WATER or surf == SurfaceMask.SurfaceType.DIRT_ROAD):
			res.reason = _surface_reject_reason(surf)
			return res
		var hy: float = _surface_height_at(space, terrain, wp.x, wp.z)
		if hy <= ValleyLayout.WATER_Y + 0.25:
			res.reason = "Solo muito próximo ou dentro da água"
			return res
		min_y = minf(min_y, hy)
		max_y = maxf(max_y, hy)

	# 2) Inclinação máxima nos 4 cantos (<= 11%; decks nivelados têm 0%)
	var diag_span: float = maxf(Vector2(footprint_size.x, footprint_size.z).length(), 1.0)
	var corner_slope: float = (max_y - min_y) / diag_span
	var local_slope: float = 0.0 if all_in_lot else terrain.slope_at(world_xz.x, world_xz.y, maxf(hx, hz))
	res.max_slope = maxf(corner_slope, local_slope)
	if res.max_slope > MAX_CAMP_SLOPE:
		res.reason = "Terreno inclinado demais (%.0f%%)" % (res.max_slope * 100.0)
		return res

	# 3) Espaço livre físico real via direct_space_state.intersect_shape() (Jolt)
	if space != null:
		var box := BoxShape3D.new()
		box.size = Vector3(
			maxf(footprint_size.x, 0.5),
			maxf(footprint_size.y - 0.16, 0.4),
			maxf(footprint_size.z, 0.5)
		)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = box
		query.transform = Transform3D(
			rot,
			Vector3(world_xz.x, center_y + 0.14 + box.size.y * 0.5, world_xz.y)
		)
		query.collision_mask = PhysicsLayers.PLACEMENT_BLOCKERS
		query.exclude = exclude_rids
		var hits: Array[Dictionary] = space.intersect_shape(query, 1)
		if not hits.is_empty():
			res.reason = "Espaço bloqueado por obstáculo"
			return res

	res.valid = true
	res.reason = "Lote pronto para acampar" if all_in_lot else "Clareira livre para acampar"
	return res


## Consulta altura real na camada TERRAIN (suporta decks de madeira elevados dos lotes!).
static func _surface_height_at(
	space: PhysicsDirectSpaceState3D, terrain: TerrainGenerator, x: float, z: float
) -> float:
	var base_y: float = terrain.height_at(x, z)
	if space == null:
		return base_y
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(x, base_y + 4.0, z), Vector3(x, base_y - 2.0, z), PhysicsLayers.TERRAIN
	)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		return maxf(base_y, (hit["position"] as Vector3).y)
	return base_y


static func _surface_reject_reason(surf: int) -> String:
	match surf:
		SurfaceMask.SurfaceType.ASPHALT, SurfaceMask.SurfaceType.DIRT_ROAD:
			return "Não pode montar na estrada ou trilha"
		SurfaceMask.SurfaceType.WATER:
			return "Não pode montar na água"
		SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING:
			return "Área reservada da portaria"
		_:
			return "Superfície inválida"
