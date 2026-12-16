class_name ShopSystem
extends RefCounted
## Loja da mercearia de estrada (lógica pura de catálogo, compra e consumo de lanches).

const SELL_PRICES: Dictionary[StringName, int] = {
	&"forest_mushroom": 10,
	&"wild_herb": 8,
	&"wild_berry": 7,
	&"firewood": 5,
	&"fish_lambari": 14,
	&"fish_tilapia": 22,
	&"fish_trout": 34,
	&"fish_catfish": 38,
	&"fish_golden_carp": 65,
}

var catalog: Array[ItemData] = []
var forage_items: Array[ItemData] = []
var fish_items: Array[ItemData] = []
var reward_items: Array[ItemData] = []


func _init() -> void:
	catalog = [
		ItemData.make(&"ramen_pack", "Lámen de Trilha", ItemData.ItemCategory.INGREDIENT, 12),
		ItemData.make(&"canned_beans", "Feijão Enlatado", ItemData.ItemCategory.INGREDIENT, 16),
		ItemData.make(&"coffee_grounds", "Café Moído Especial", ItemData.ItemCategory.INGREDIENT, 14),
		ItemData.make(&"marshmallow_pack", "Pacote de Marshmallow", ItemData.ItemCategory.INGREDIENT, 12),
		ItemData.make(&"forest_mushroom", "Cogumelos da Mata", ItemData.ItemCategory.INGREDIENT, 18),
		ItemData.make(&"wild_herb", "Ervas para Chá", ItemData.ItemCategory.INGREDIENT, 14),
		ItemData.make(&"trail_mix", "Mix de Castanhas", ItemData.ItemCategory.SNACK, 10, 22.0, 4.0, 5.0),
		ItemData.make(&"pet_treat", "Petisco pro Pipoca", ItemData.ItemCategory.COLLECTIBLE, 12),
		ItemData.make(&"fishing_rod", "Vara de Pesca Telescópica", ItemData.ItemCategory.EQUIPMENT, FishingSystem.ROD_PRICE),
		ItemData.make(&"bike_pannier", "Upgrade Bike: Alforje & Cestinha", ItemData.ItemCategory.EQUIPMENT, 120),
		ItemData.make(&"tent_igloo", "Upgrade: Barraca Iglu Conforto", ItemData.ItemCategory.EQUIPMENT, 180),
		ItemData.make(&"fuel_can", "Galão Reserva (15L)", ItemData.ItemCategory.EQUIPMENT, 30),
	]
	for prop_item: ItemData in CampPropCatalog.create_shop_items():
		catalog.append(prop_item)
	forage_items = [
		ItemData.make(&"wild_berry", "Amoras Silvestres", ItemData.ItemCategory.SNACK, 12, 14.0, 8.0, 2.0),
		ItemData.make(&"firewood", "Lenha / Galhos Secos", ItemData.ItemCategory.COLLECTIBLE, 10),
	]
	fish_items = FishingSystem.create_fish_item_data()
	reward_items = CampPropCatalog.create_reward_items()


func get_item(item_id: StringName) -> ItemData:
	var norm_id: StringName = CampPropCatalog.normalize_id(item_id)
	for item: ItemData in catalog:
		if item.item_id == norm_id:
			return item
	for f_item: ItemData in forage_items:
		if f_item.item_id == norm_id:
			return f_item
	for fish_item: ItemData in fish_items:
		if fish_item.item_id == norm_id:
			return fish_item
	for r_item: ItemData in reward_items:
		if r_item.item_id == norm_id:
			return r_item
	return null


func get_sell_price(item_id: StringName) -> int:
	return int(SELL_PRICES.get(item_id, 0))


func get_sellable_items() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for item_id: StringName in SELL_PRICES.keys():
		var item: ItemData = get_item(item_id)
		if item != null:
			out.append(item)
	return out


func get_edible_snacks() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for item: ItemData in catalog:
		if item.category == ItemData.ItemCategory.SNACK:
			out.append(item)
	for f_item: ItemData in forage_items:
		if f_item.category == ItemData.ItemCategory.SNACK:
			out.append(f_item)
	return out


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
	if item_id == &"bike_pannier":
		if not needs.try_spend_money(cost):
			return false
		inventory.set_capacity(maxi(24, inventory.max_units))
		return true
	if (item_id == &"fishing_rod" or CampPropCatalog.is_extra_prop(item_id)) and inventory.has_item(item.item_id):
		return false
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
	if item == null or item.category != ItemData.ItemCategory.SNACK or inventory == null or needs == null:
		return false
	if not inventory.remove_item(item_id, 1):
		return false
	needs.apply_meal(item.hunger_restore, item.comfort_restore, item.energy_restore)
	return true


func sell_item(
	item_id: StringName, inventory: Inventory, needs: NeedsSimulator, qty: int = 1
) -> bool:
	if qty <= 0 or inventory == null or needs == null:
		return false
	var unit_price: int = get_sell_price(item_id)
	if unit_price <= 0:
		return false
	if not inventory.remove_item(item_id, qty):
		return false
	needs.add_money(unit_price * qty)
	return true
