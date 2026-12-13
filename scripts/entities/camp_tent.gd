class_name CampTent
extends Node3D
## Wrapper da Barraca de Acampamento (pivô y = 0, frente -Z aberta, luz interna suave).

signal interaction_requested(tent: CampTent, actor: Node)

const FOOTPRINT_SIZE: Vector3 = Vector3(2.2, 1.50, 2.6)

@onready var visual_root: Node3D = %VisualRoot
@onready var inside_anchor: Marker3D = %InsideAnchor
@onready var exit_anchor: Marker3D = %ExitAnchor
@onready var lantern_light: OmniLight3D = %LanternLight


func _ready() -> void:
	add_to_group(&"interactables")
	_ensure_visual()


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.75, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Entrar na barraca / Recolher"


func can_interact(_actor: Node) -> bool:
	return true


func interact(actor: Node) -> void:
	interaction_requested.emit(self, actor)


func set_lantern_enabled(enabled: bool) -> void:
	if lantern_light != null:
		lantern_light.visible = enabled


func _ensure_visual() -> void:
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "TentMesh"
		mi.mesh = CampMeshes.get_tent_mesh()
		visual_root.add_child(mi)
