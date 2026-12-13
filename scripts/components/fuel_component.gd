class_name FuelComponent
extends RefCounted
## Controle puro de combustível do veículo (consumo por distância, abastecimento e custo).

var capacity_liters: float = 42.0
var fuel_liters: float = 42.0
var consumption_per_km: float = 7.5


func setup(p_capacity: float, p_consumption_per_km: float, p_initial_liters: float = -1.0) -> void:
	capacity_liters = maxf(1.0, p_capacity)
	consumption_per_km = maxf(0.0, p_consumption_per_km)
	fuel_liters = capacity_liters if p_initial_liters < 0.0 else clampf(p_initial_liters, 0.0, capacity_liters)


func consume_distance_meters(meters: float) -> void:
	if meters <= 0.0 or consumption_per_km <= 0.0:
		return
	var liters_used: float = (meters / 1000.0) * consumption_per_km
	fuel_liters = maxf(0.0, fuel_liters - liters_used)


func refuel_liters(liters: float) -> float:
	if liters <= 0.0:
		return 0.0
	var added: float = minf(liters, capacity_liters - fuel_liters)
	fuel_liters = clampf(fuel_liters + added, 0.0, capacity_liters)
	return added


func refuel_full() -> float:
	return refuel_liters(capacity_liters - fuel_liters)


func liters_missing() -> float:
	return maxf(0.0, capacity_liters - fuel_liters)


func cost_to_fill(price_per_liter: float = 2.0) -> int:
	return int(ceilf(liters_missing() * price_per_liter))


func ratio() -> float:
	return clampf(fuel_liters / maxf(capacity_liters, 0.001), 0.0, 1.0)


func is_empty() -> bool:
	return fuel_liters <= 0.01
