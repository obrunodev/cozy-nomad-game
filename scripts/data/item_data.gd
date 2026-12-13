class_name ItemData
extends Resource
## Definição de item de mochila, ingrediente, refeição ou equipamento de acampamento.

enum ItemCategory {
	EQUIPMENT = 0,
	INGREDIENT = 1,
	SNACK = 2,
	MEAL = 3,
	COLLECTIBLE = 4,
}

@export var item_id: StringName = &""
@export var display_name: String = ""
@export var category: ItemCategory = ItemCategory.INGREDIENT
@export var price: int = 10
@export var hunger_restore: float = 0.0
@export var comfort_restore: float = 0.0
@export var energy_restore: float = 0.0
@export var stackable: bool = true


static func make(
	p_id: StringName,
	p_name: String,
	p_category: ItemCategory,
	p_price: int,
	p_hunger: float = 0.0,
	p_comfort: float = 0.0,
	p_energy: float = 0.0
) -> ItemData:
	var d := ItemData.new()
	d.item_id = p_id
	d.display_name = p_name
	d.category = p_category
	d.price = p_price
	d.hunger_restore = p_hunger
	d.comfort_restore = p_comfort
	d.energy_restore = p_energy
	d.stackable = p_category != ItemCategory.EQUIPMENT
	return d
