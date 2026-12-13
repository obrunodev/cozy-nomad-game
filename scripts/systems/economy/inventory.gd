class_name Inventory
extends RefCounted
## Mochila / porta-malas do jogador (lógica pura em RAM com limite de capacidade por veículo).

var max_units: int = 16
var items: Dictionary[StringName, int] = {}


func setup_starter_pack() -> void:
	items.clear()
	max_units = 16
	items[&"tent"] = 1
	items[&"camp_stove"] = 1
	items[&"ramen_pack"] = 2
	items[&"canned_beans"] = 2
	items[&"trail_mix"] = 2


func set_capacity(new_max_units: int) -> void:
	max_units = maxi(8, new_max_units)


func total_units() -> int:
	var sum: int = 0
	for qty: int in items.values():
		sum += qty
	return sum


func free_units() -> int:
	return maxi(0, max_units - total_units())


func get_count(item_id: StringName) -> int:
	return int(items.get(item_id, 0))


func has_item(item_id: StringName, amount: int = 1) -> bool:
	return get_count(item_id) >= amount


func add_item(item_id: StringName, amount: int = 1) -> bool:
	if item_id.is_empty() or amount <= 0:
		return false
	if total_units() + amount > max_units:
		return false
	items[item_id] = get_count(item_id) + amount
	return true


func remove_item(item_id: StringName, amount: int = 1) -> bool:
	if amount <= 0 or not has_item(item_id, amount):
		return false
	var next_qty: int = get_count(item_id) - amount
	if next_qty <= 0:
		items.erase(item_id)
	else:
		items[item_id] = next_qty
	return true


func to_dict() -> Dictionary[String, Variant]:
	var serialized: Dictionary[String, int] = {}
	for key: StringName in items.keys():
		serialized[String(key)] = items[key]
	var out: Dictionary[String, Variant] = {
		"max_units": max_units,
		"items": serialized,
	}
	return out


func from_dict(data: Dictionary) -> void:
	max_units = maxi(8, int(data.get("max_units", max_units)))
	items.clear()
	var raw_items: Variant = data.get("items", {})
	if raw_items is Dictionary:
		var dict: Dictionary = raw_items
		for k: Variant in dict.keys():
			if k is String:
				var qty: int = maxi(0, int(dict[k]))
				if qty > 0:
					items[StringName(String(k))] = qty
