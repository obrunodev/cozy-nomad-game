class_name PropWrapper
extends Node3D
## Wrapper padrão de prop 3D (1 u = 1 m, pivô y = 0, frente -Z).
## Preenche %VisualRoot com o bloco estilizado padrão caso nenhum .glb tenha sido colocado lá.

@export_enum("pine_tree", "round_tree", "rock", "grass_tuft", "human_ref")
var default_mesh_kind: String = "pine_tree"

@onready var visual_root: Node3D = %VisualRoot


func _ready() -> void:
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "StylizedMesh"
		mi.mesh = _resolve_mesh(default_mesh_kind)
		visual_root.add_child(mi)


func _resolve_mesh(kind: String) -> ArrayMesh:
	match kind:
		"pine_tree":
			return PropMeshes.get_pine_tree_mesh()
		"round_tree":
			return PropMeshes.get_round_tree_mesh()
		"rock":
			return PropMeshes.get_rock_mesh()
		"grass_tuft":
			return PropMeshes.get_grass_tuft_mesh()
		"human_ref":
			return PropMeshes.get_human_scale_ref_mesh()
		_:
			return PropMeshes.get_pine_tree_mesh()
