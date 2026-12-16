class_name CampFoldingChair
extends RelaxSpot
## Cadeira dobrável portátil montável no acampamento (reutiliza RelaxSpot da Issue #13).

@onready var visual_root: Node3D = %VisualRoot


func _ready() -> void:
	super._ready()
	interact_offset = Vector3(0.0, 0.50, 0.0)
	solid_body = get_node_or_null("StaticBody3D") as StaticBody3D
	configure(
		&"folding_chair",
		"[E] Sentar na Cadeira Dobrável",
		10.5,
		0.0,
		false,
		Vector3(0.0, 0.45, -0.02),
		0.0,
		Vector3(0.0, 0.05, -0.82)
	)
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "FoldingChairMesh"
		mi.mesh = CampExtraMeshes.get_folding_chair_mesh()
		visual_root.add_child(mi)
