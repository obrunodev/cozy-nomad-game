class_name PlacementValidator
extends RefCounted
## Valida espaço livre para montar barraca ou fogareiro usando SurfaceMask + inclinação + intersect_shape (Jolt).
## NUNCA usa Area3D contra StaticBody3D (no Jolt Area3D ignora estáticos por padrão).

const MAX_CAMP_SLOPE: float = 0.105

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
	exclude_rids: Array[RID] = []
) -> ValidationResult:
	var res := ValidationResult.new()
	if terrain == null or layout == null or terrain.surface_mask == null:
		res.reason = "Terreno indisponível"
		return res

	var mask: SurfaceMask = terrain.surface_mask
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

	var center_y: float = terrain.height_at(world_xz.x, world_xz.y)
	res.ground_y = center_y

	# 1) Superfície válida na SurfaceMask + acima da água + fora da ponte
	var min_y: float = center_y
	var max_y: float = center_y
	for lp: Vector3 in sample_local:
		var wp: Vector3 = rot * lp + Vector3(world_xz.x, 0.0, world_xz.y)
		if not mask.is_inside_world(wp.x, wp.z, 12.0):
			res.reason = "Fora dos limites do vale"
			return res
		if layout.is_under_bridge_span(wp.x, wp.z, -4.0, 8.0):
			res.reason = "Muito perto da ponte"
			return res
		var surf: int = mask.get_surface_at(wp.x, wp.z)
		if not ALLOWED_SURFACES.has(surf):
			res.reason = _surface_reject_reason(surf)
			return res
		var hy: float = terrain.height_at(wp.x, wp.z)
		if hy <= ValleyLayout.WATER_Y + 0.25:
			res.reason = "Solo muito próximo ou dentro da água"
			return res
		min_y = minf(min_y, hy)
		max_y = maxf(max_y, hy)

	# 2) Inclinação máxima nos 4 cantos (<= ~10%)
	var diag_span: float = maxf(Vector2(footprint_size.x, footprint_size.z).length(), 1.0)
	var corner_slope: float = (max_y - min_y) / diag_span
	var local_slope: float = terrain.slope_at(world_xz.x, world_xz.y, maxf(hx, hz))
	res.max_slope = maxf(corner_slope, local_slope)
	if res.max_slope > MAX_CAMP_SLOPE:
		res.reason = "Terreno inclinado demais (%.0f%%)" % (res.max_slope * 100.0)
		return res

	# 3) Espaço livre físico real via direct_space_state.intersect_shape() (Jolt)
	if world_3d != null:
		var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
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
	res.reason = "Local livre para acampar"
	return res


static func _surface_reject_reason(surf: int) -> String:
	match surf:
		SurfaceMask.SurfaceType.ASPHALT, SurfaceMask.SurfaceType.DIRT_ROAD:
			return "Não pode montar na estrada"
		SurfaceMask.SurfaceType.WATER:
			return "Não pode montar na água"
		SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING:
			return "Área reservada do vilarejo"
		_:
			return "Superfície inválida"
