class_name JobPropNode
extends Node3D
## Prop físico interativo associado a um bico ativo (lampião de ponte, feixe de lenha ou caixa de entrega).

signal interacted(prop: JobPropNode, actor: Node)

var prop_kind: StringName = &""
var step_index: int = 0
var prompt_text: String = "[E] Interagir"
var interact_offset: Vector3 = Vector3(0.0, 0.40, 0.0)
var interactable_now: bool = false
var is_lit: bool = false

var bulb_mesh: MeshInstance3D = null
var omni_light: OmniLight3D = null


func _ready() -> void:
	add_to_group(&"interactables")


func get_interaction_position() -> Vector3:
	return to_global(interact_offset)


func get_interaction_prompt() -> String:
	return prompt_text


func can_interact(_actor: Node) -> bool:
	return interactable_now


func interact(actor: Node) -> void:
	if not interactable_now:
		return
	interacted.emit(self, actor)
