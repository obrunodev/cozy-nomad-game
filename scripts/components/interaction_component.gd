class_name InteractionComponent
extends Node
## Detecta o alvo interativo mais próximo validando distância, |dy| e raycast contra world_solid.

@export var max_distance: float = 3.4
@export var max_height_delta: float = 2.2

var current_target: Node = null
var current_prompt: String = ""


func update_target(actor: Node3D, look_origin: Vector3, look_forward: Vector3) -> void:
	var best_node: Node = null
	var best_score: float = 1e9
	var space: PhysicsDirectSpaceState3D = actor.get_world_3d().direct_space_state
	var candidates: Array[Node] = actor.get_tree().get_nodes_in_group(&"interactables")

	for node: Node in candidates:
		if not is_instance_valid(node) or node == actor:
			continue
		if not node.has_method(&"get_interaction_position") or not node.has_method(&"interact"):
			continue
		if node.has_method(&"can_interact") and not bool(node.call(&"can_interact", actor)):
			continue

		var target_pos: Vector3 = node.call(&"get_interaction_position")
		var diff: Vector3 = target_pos - actor.global_position
		var dist: float = diff.length()
		if dist > max_distance:
			continue
		if absf(diff.y) > max_height_delta:
			continue

		# Validação de linha de visão contra paredes sólidas (nunca interagir através de paredes)
		var q := PhysicsRayQueryParameters3D.create(look_origin, target_pos, PhysicsLayers.WORLD_SOLID)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var hit_col: Variant = hit.get("collider", null)
			if hit_col is Node and not _is_same_or_descendant(hit_col as Node, node):
				continue

		var dir_to_target: Vector3 = (target_pos - look_origin).normalized()
		var align_penalty: float = (1.0 - clampf(look_forward.dot(dir_to_target), -1.0, 1.0)) * 1.4
		var score: float = dist + align_penalty
		if score < best_score:
			best_score = score
			best_node = node

	current_target = best_node
	if current_target != null and current_target.has_method(&"get_interaction_prompt"):
		current_prompt = String(current_target.call(&"get_interaction_prompt"))
	else:
		current_prompt = ""


func trigger_interaction(actor: Node) -> bool:
	if current_target == null or not is_instance_valid(current_target):
		return false
	if current_target.has_method(&"interact"):
		current_target.call(&"interact", actor)
		return true
	return false


func _is_same_or_descendant(hit_node: Node, candidate: Node) -> bool:
	var cur: Node = hit_node
	while cur != null:
		if cur == candidate:
			return true
		cur = cur.get_parent()
	return false
