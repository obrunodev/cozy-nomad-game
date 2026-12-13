class_name CampTent
extends Node3D
## Wrapper da Barraca de Acampamento com suporte a progressão:
## Tier 0 = Barraca Clássica Solo (inicial) · Tier 1 = Barraca Iglu Conforto (upgrade).

signal interaction_requested(tent: CampTent, actor: Node)

const FOOTPRINT_SIZE: Vector3 = Vector3(2.2, 1.50, 2.6)

@export var tent_tier: int = 0

@onready var visual_root: Node3D = %VisualRoot
@onready var inside_anchor: Marker3D = %InsideAnchor
@onready var exit_anchor: Marker3D = %ExitAnchor
@onready var lantern_light: OmniLight3D = %LanternLight


func _ready() -> void:
	add_to_group(&"interactables")
	_apply_tier_visual()


func set_tent_tier(tier: int) -> void:
	tent_tier = maxi(0, tier)
	if is_node_ready():
		_apply_tier_visual()


func get_shelter_quality() -> float:
	return 1.25 if tent_tier >= 1 else 1.0


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.70, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Entrar na barraca iglu / Recolher" if tent_tier >= 1 else "[E] Entrar na barraca simples / Recolher"


func can_interact(_actor: Node) -> bool:
	return true


func interact(actor: Node) -> void:
	interaction_requested.emit(self, actor)


func set_lantern_enabled(enabled: bool) -> void:
	if lantern_light != null:
		lantern_light.visible = enabled


func _apply_tier_visual() -> void:
	if visual_root == null:
		return
	for ch: Node in visual_root.get_children():
		ch.queue_free()
	var mi := MeshInstance3D.new()
	mi.name = "TentMesh"
	mi.mesh = CampMeshes.get_tent_mesh_for_tier(tent_tier)
	visual_root.add_child(mi)

	if inside_anchor != null:
		inside_anchor.position = Vector3(0.0, 0.62, 0.35) if tent_tier >= 1 else Vector3(0.0, 0.50, 0.32)
	if lantern_light != null:
		if tent_tier >= 1:
			lantern_light.position = Vector3(0.0, 1.15, -0.08)
			lantern_light.light_energy = 1.25
			lantern_light.omni_range = 6.2
		else:
			lantern_light.position = Vector3(0.0, 0.96, -0.22)
			lantern_light.light_energy = 0.88
			lantern_light.omni_range = 4.6
