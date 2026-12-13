class_name ShopSystem
extends RefCounted
## Loja da mercearia de estrada (lógica pura de catálogo, compra e consumo de lanches).

var catalog: Array[ItemData] = []


func _init() -> void:
	catalog = [
		ItemData.make(&"ramen_pack", "Lámen de Trilha", ItemData.ItemCategory.INGREDIENT, 12),
		ItemData.make(&"canned_beans", "Feijão Enlatado", ItemData.ItemCategory.INGREDIENT, 16),
		ItemData.make(&"forest_mushroom", "Cogumelos da Mata", ItemData.ItemCategory.INGREDIENT, 18),
		ItemData.make(&"wild_herb", "Ervas para Chá", ItemData.ItemCategory.INGREDIENT, 14),
		ItemData.make(&"trail_mix", "Mix de Castanhas", ItemData.ItemCategory.SNACK, 10, 22.0, 4.0, 5.0),
		ItemData.make(&"tent_igloo", "Upgrade: Barraca Iglu Conforto", ItemData.ItemCategory.EQUIPMENT, 180),
		ItemData.make(&"fuel_can", "Galão Reserva (15L)", ItemData.ItemCategory.EQUIPMENT, 30),
	]


func get_item(item_id: StringName) -> ItemData:
	for item: ItemData in catalog:
		if item.item_id == item_id:
			return item
	return null


func get_effective_price(item: ItemData, price_mult: float = 1.0) -> int:
	if item == null:
		return 0
	var mult: float = clampf(price_mult, 0.1, 2.0)
	return maxi(1, int(roundf(float(item.price) * mult)))


func buy_item(
	item_id: StringName, inventory: Inventory, needs: NeedsSimulator, price_mult: float = 1.0
) -> bool:
	var item: ItemData = get_item(item_id)
	if item == null or inventory == null or needs == null:
		return false
	var cost: int = get_effective_price(item, price_mult)
	if item_id == &"tent_igloo":
		if inventory.has_item(&"tent_igloo"):
			return false
		if not needs.try_spend_money(cost):
			return false
		# Substitui a barraca básica na mochila sem ocupar espaço extra
		if inventory.has_item(&"tent"):
			inventory.remove_item(&"tent", 1)
		elif inventory.free_units() < 1:
			needs.add_money(cost)
			return false
		inventory.add_item(&"tent_igloo", 1)
		return true
	if inventory.free_units() < 1:
		return false
	if not needs.try_spend_money(cost):
		return false
	if not inventory.add_item(item.item_id, 1):
		needs.add_money(cost)
		return false
	return true


func eat_snack(item_id: StringName, inventory: Inventory, needs: NeedsSimulator) -> bool:
	var item: ItemData = get_item(item_id)
	if item == null or item.category != ItemData.ItemCategory.SNACK:
		return false
	if not inventory.remove_item(item_id, 1):
		return false
	needs.apply_meal(item.hunger_restore, item.comfort_restore, item.energy_restore)
	return true
