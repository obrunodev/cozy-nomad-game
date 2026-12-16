class_name ForageNode
extends Node3D
## Ponto de coleta interativo na mata (cogumelos, ervas, amoras ou lenha). Pivô em y = 0.

signal collected_requested(node: ForageNode, actor: Node)

@export var forage_id: String = ""
@export var item_id: StringName = &""
@export var display_name: String = "Recurso"
@export var quantity: int = 1

var collected: bool = false
var _mesh_instance: MeshInstance3D = null


func _ready() -> void:
	add_to_group(&"interactables")
	_ensure_visual()


func configure(p_id: String, p_item_id: StringName, p_name: String, p_qty: int = 1) -> void:
	forage_id = p_id
	item_id = p_item_id
	display_name = p_name
	quantity = maxi(1, p_qty)
	if is_node_ready():
		_ensure_visual()


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.35, 0.0)


func get_interaction_prompt() -> String:
	var verb: String = "Recolher" if item_id == &"firewood" else "Colher"
	return "[E] %s %s" % [verb, display_name]


func can_interact(_actor: Node) -> bool:
	return not collected


func interact(actor: Node) -> void:
	if collected:
		return
	collected_requested.emit(self, actor)


## Executa micro-pop curto (~0,15 s) ao ser coletado antes de liberar o nó (limpeza imediata em headless).
func play_collect_pop_and_free() -> void:
	collected = true
	if is_in_group(&"interactables"):
		remove_from_group(&"interactables")
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		if get_parent() != null:
			get_parent().remove_child(self)
		queue_free()
		return
	var target: Node3D = _mesh_instance if _mesh_instance != null else self
	var tw: Tween = create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(target, ^"scale", Vector3(1.22, 1.28, 1.22), 0.045)
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_IN)
	tw.tween_property(target, ^"scale", Vector3(0.02, 0.02, 0.02), 0.105)
	tw.tween_callback(queue_free)


func _ensure_visual() -> void:
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "VisualMesh"
		add_child(_mesh_instance)
	match item_id:
		&"forest_mushroom":
			_mesh_instance.mesh = PropMeshes.get_forage_mushroom_mesh()
		&"wild_herb":
			_mesh_instance.mesh = PropMeshes.get_forage_herb_mesh()
		&"wild_berry":
			_mesh_instance.mesh = PropMeshes.get_forage_berry_mesh()
		_:
			_mesh_instance.mesh = PropMeshes.get_forage_firewood_mesh()
