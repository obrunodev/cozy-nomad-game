class_name VillageStation
extends Node3D
## Ponto de serviço interativo do vilarejo (Mercearia, Mural, Posto, Wi-Fi, Oficina).
## Regra do Módulo Sólido: visual e colisão nascem da mesma definição.

signal station_interacted(station_id: StringName, actor: Node)

@export var station_id: StringName = &"shop"
@export var prompt_text: String = "[E] Interagir"

var interact_offset: Vector3 = Vector3(0.0, 1.1, -2.0)


func _ready() -> void:
	add_to_group(&"interactables")


func get_interaction_position() -> Vector3:
	return to_global(interact_offset)


func get_interaction_prompt() -> String:
	return prompt_text


func can_interact(_actor: Node) -> bool:
	return true


func interact(actor: Node) -> void:
	station_interacted.emit(station_id, actor)
