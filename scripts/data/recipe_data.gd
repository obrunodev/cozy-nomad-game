class_name RecipeData
extends Resource
## Definição de receita simples preparada no fogareiro/fogueira.

@export var recipe_id: StringName = &""
@export var display_name: String = ""
@export var ingredient_id: StringName = &""
@export var ingredient_qty: int = 1
@export var hunger_restore: float = 35.0
@export var comfort_restore: float = 15.0
@export var energy_restore: float = 0.0


static func make(
	p_id: StringName,
	p_name: String,
	p_ingredient: StringName,
	p_qty: int,
	p_hunger: float,
	p_comfort: float,
	p_energy: float = 0.0
) -> RecipeData:
	var r := RecipeData.new()
	r.recipe_id = p_id
	r.display_name = p_name
	r.ingredient_id = p_ingredient
	r.ingredient_qty = p_qty
	r.hunger_restore = p_hunger
	r.comfort_restore = p_comfort
	r.energy_restore = p_energy
	return r
