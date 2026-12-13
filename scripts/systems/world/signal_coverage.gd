class_name SignalCoverage
extends RefCounted
## Calcula disponibilidade de sinal de internet/Wi-Fi no camping (Varanda da Recepção e Mirante da Serra).

const RECEPTION_WIFI_CENTER: Vector2 = Vector2(-20.0, 52.0)
const RECEPTION_WIFI_RADIUS: float = 34.0
const OVERLOOK_SIGNAL_RADIUS: float = 18.0


static func has_signal_at(world_pos: Vector3) -> bool:
	var p := Vector2(world_pos.x, world_pos.z)
	if p.distance_to(RECEPTION_WIFI_CENTER) <= RECEPTION_WIFI_RADIUS:
		return true
	if p.distance_to(ValleyLayout.OVERLOOK_POS) <= OVERLOOK_SIGNAL_RADIUS:
		return true
	return false


static func signal_zone_name(world_pos: Vector3) -> String:
	var p := Vector2(world_pos.x, world_pos.z)
	if p.distance_to(RECEPTION_WIFI_CENTER) <= RECEPTION_WIFI_RADIUS:
		return "Wi-Fi da Recepção"
	if p.distance_to(ValleyLayout.OVERLOOK_POS) <= OVERLOOK_SIGNAL_RADIUS:
		return "Sinal do Mirante"
	return "Sem rede"
