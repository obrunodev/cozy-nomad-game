class_name SignalCoverage
extends RefCounted
## Calcula disponibilidade de sinal de internet/Wi-Fi no vale (vilarejo e Mirante do Pinhal).

const VILLAGE_SIGNAL_RADIUS: float = 82.0
const OVERLOOK_POS: Vector2 = Vector2(315.0, -275.0)
const OVERLOOK_SIGNAL_RADIUS: float = 38.0


static func has_signal_at(world_pos: Vector3) -> bool:
	var p := Vector2(world_pos.x, world_pos.z)
	if p.distance_to(ValleyLayout.VILLAGE_CENTER) <= VILLAGE_SIGNAL_RADIUS:
		return true
	if p.distance_to(OVERLOOK_POS) <= OVERLOOK_SIGNAL_RADIUS:
		return true
	return false


static func signal_zone_name(world_pos: Vector3) -> String:
	var p := Vector2(world_pos.x, world_pos.z)
	if p.distance_to(ValleyLayout.VILLAGE_CENTER) <= VILLAGE_SIGNAL_RADIUS:
		return "Wi-Fi do Vilarejo"
	if p.distance_to(OVERLOOK_POS) <= OVERLOOK_SIGNAL_RADIUS:
		return "Torre do Mirante"
	return "Sem rede"
