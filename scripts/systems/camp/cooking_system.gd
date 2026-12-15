class_name CookingSystem
extends RefCounted
## Motor puro de receitas do fogareiro/fogueira (testável headless sem SceneTree).

var recipes: Array[RecipeData] = []


func _init() -> void:
	recipes = [
		RecipeData.make(&"hot_ramen", "Lámen Quente de Trilha", &"ramen_pack", 1, 42.0, 18.0, 4.0),
		RecipeData.make(&"camp_beans", "Feijão de Acampamento", &"canned_beans", 1, 52.0, 22.0, 5.0),
		RecipeData.make(&"mushroom_stew", "Ensopado de Cogumelos", &"forest_mushroom", 2, 48.0, 28.0, 6.0),
		RecipeData.make(&"warm_tea", "Chá Quente de Ervas", &"wild_herb", 1, 10.0, 24.0, 16.0),
		RecipeData.make(
			&"morning_coffee",
			"Café Coado da Manhã",
			&"coffee_grounds",
			1,
			4.0,
			14.0,
			28.0,
			&"",
			0,
			CookingBuffs.BUFF_MORNING_COFFEE,
			CookingBuffs.MORNING_COFFEE_DURATION_HOURS,
			&"stove"
		),
		RecipeData.make(
			&"berry_herb_tea",
			"Chá de Amoras & Ervas",
			&"wild_berry",
			1,
			20.0,
			34.0,
			16.0,
			&"wild_herb",
			1,
			&"",
			0.0,
			&"stove"
		),
		RecipeData.make(
			&"roasted_marshmallow",
			"Marshmallow na Brasa",
			&"marshmallow_pack",
			1,
			10.0,
			26.0,
			4.0,
			&"",
			0,
			&"",
			0.0,
			&"firepit"
		),
		RecipeData.make(
			&"grilled_fish",
			"Peixe Grelhado na Brasa",
			&"fish_lambari",
			1,
			58.0,
			30.0,
			10.0,
			&"",
			0,
			&"",
			0.0,
			&"stove",
			FishingSystem.FISH_GROUP_IDS
		),
	]


func get_recipe(recipe_id: StringName) -> RecipeData:
	for r: RecipeData in recipes:
		if r.recipe_id == recipe_id:
			return r
	return null


func get_recipes_for_station(station_kind: StringName) -> Array[RecipeData]:
	var out: Array[RecipeData] = []
	for r: RecipeData in recipes:
		if r.station_kind == station_kind or r.station_kind == &"any":
			out.append(r)
	return out


func count_group_items(recipe: RecipeData, inventory: Inventory) -> int:
	if recipe == null or inventory == null:
		return 0
	if recipe.ingredient_group.is_empty():
		return inventory.get_count(recipe.ingredient_id)
	var total: int = 0
	for item_id: StringName in recipe.ingredient_group:
		total += inventory.get_count(item_id)
	return total


func can_cook(recipe: RecipeData, inventory: Inventory) -> bool:
	if recipe == null or inventory == null:
		return false
	var primary_id: StringName = _resolve_primary_ingredient(recipe, inventory)
	if primary_id.is_empty() or not inventory.has_item(primary_id, recipe.ingredient_qty):
		return false
	if not recipe.extra_ingredient_id.is_empty() and recipe.extra_ingredient_qty > 0:
		if recipe.extra_ingredient_id == primary_id:
			return inventory.has_item(primary_id, recipe.ingredient_qty + recipe.extra_ingredient_qty)
		if not inventory.has_item(recipe.extra_ingredient_id, recipe.extra_ingredient_qty):
			return false
	return true


func cook(
	recipe: RecipeData, inventory: Inventory, needs: NeedsSimulator, perfect: bool = false
) -> bool:
	if not can_cook(recipe, inventory) or needs == null:
		return false
	var primary_id: StringName = _resolve_primary_ingredient(recipe, inventory)
	if primary_id.is_empty() or not inventory.remove_item(primary_id, recipe.ingredient_qty):
		return false
	if not recipe.extra_ingredient_id.is_empty() and recipe.extra_ingredient_qty > 0:
		if not inventory.remove_item(recipe.extra_ingredient_id, recipe.extra_ingredient_qty):
			inventory.add_item(primary_id, recipe.ingredient_qty)
			return false
	var comfort_gain: float = recipe.comfort_restore * (1.35 if perfect else 1.0)
	needs.apply_meal(recipe.hunger_restore, comfort_gain, recipe.energy_restore)
	if not recipe.buff_id.is_empty() and recipe.buff_duration_hours > 0.0:
		needs.buffs.apply_buff(recipe.buff_id, recipe.buff_duration_hours)
	if perfect:
		needs.buffs.apply_buff(CookingBuffs.BUFF_WELL_FED, CookingBuffs.WELL_FED_DURATION_HOURS)
	return true


func cook_any_fish(inventory: Inventory, needs: NeedsSimulator, perfect: bool = false) -> bool:
	return cook(get_recipe(&"grilled_fish"), inventory, needs, perfect)


func _resolve_primary_ingredient(recipe: RecipeData, inventory: Inventory) -> StringName:
	if recipe.ingredient_group.is_empty():
		return recipe.ingredient_id
	var best_id: StringName = &""
	var best_price: int = 1 << 30
	for cand_id: StringName in recipe.ingredient_group:
		if not inventory.has_item(cand_id, recipe.ingredient_qty):
			continue
		var price_val: int = int(ShopSystem.SELL_PRICES.get(cand_id, 999999))
		if best_id.is_empty() or price_val < best_price:
			best_id = cand_id
			best_price = price_val
	return best_id
