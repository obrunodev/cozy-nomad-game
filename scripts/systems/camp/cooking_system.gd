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
	]


func get_recipe(recipe_id: StringName) -> RecipeData:
	for r: RecipeData in recipes:
		if r.recipe_id == recipe_id:
			return r
	return null


func can_cook(recipe: RecipeData, inventory: Inventory) -> bool:
	if recipe == null or inventory == null:
		return false
	return inventory.has_item(recipe.ingredient_id, recipe.ingredient_qty)


func cook(recipe: RecipeData, inventory: Inventory, needs: NeedsSimulator) -> bool:
	if not can_cook(recipe, inventory) or needs == null:
		return false
	if not inventory.remove_item(recipe.ingredient_id, recipe.ingredient_qty):
		return false
	needs.apply_meal(recipe.hunger_restore, recipe.comfort_restore, recipe.energy_restore)
	return true
