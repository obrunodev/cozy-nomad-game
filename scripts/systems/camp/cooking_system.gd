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


func can_cook(recipe: RecipeData, inventory: Inventory) -> bool:
	if recipe == null or inventory == null:
		return false
	if not inventory.has_item(recipe.ingredient_id, recipe.ingredient_qty):
		return false
	if not recipe.extra_ingredient_id.is_empty() and recipe.extra_ingredient_qty > 0:
		if recipe.extra_ingredient_id == recipe.ingredient_id:
			return inventory.has_item(recipe.ingredient_id, recipe.ingredient_qty + recipe.extra_ingredient_qty)
		if not inventory.has_item(recipe.extra_ingredient_id, recipe.extra_ingredient_qty):
			return false
	return true


func cook(
	recipe: RecipeData, inventory: Inventory, needs: NeedsSimulator, perfect: bool = false
) -> bool:
	if not can_cook(recipe, inventory) or needs == null:
		return false
	if not inventory.remove_item(recipe.ingredient_id, recipe.ingredient_qty):
		return false
	if not recipe.extra_ingredient_id.is_empty() and recipe.extra_ingredient_qty > 0:
		if not inventory.remove_item(recipe.extra_ingredient_id, recipe.extra_ingredient_qty):
			inventory.add_item(recipe.ingredient_id, recipe.ingredient_qty)
			return false
	var comfort_gain: float = recipe.comfort_restore * (1.35 if perfect else 1.0)
	needs.apply_meal(recipe.hunger_restore, comfort_gain, recipe.energy_restore)
	if not recipe.buff_id.is_empty() and recipe.buff_duration_hours > 0.0:
		needs.buffs.apply_buff(recipe.buff_id, recipe.buff_duration_hours)
	if perfect:
		needs.buffs.apply_buff(CookingBuffs.BUFF_WELL_FED, CookingBuffs.WELL_FED_DURATION_HOURS)
	return true
