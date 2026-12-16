class_name CampDecorProp
extends Node3D
## Prop decorativo colocável no acampamento (ex.: Placa de 1.000 inscritos do VibeTube).

signal status_message(text: String)

@export var prop_id: StringName = &"vibetube_plaque"
@onready var visual_root: Node3D = %VisualRoot


func _ready() -> void:
	add_to_group(&"interactables")
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "DecorPropMesh"
		mi.mesh = CampExtraMeshes.get_vibetube_plaque_mesh()
		visual_root.add_child(mi)


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.70, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Placa 1K VibeTube"


func can_interact(_actor: Node) -> bool:
	return true


func interact(_actor: Node) -> void:
	status_message.emit("🏆 Placa Oficial de 1.000 Inscritos VibeTube! (Recolha em [B])")
