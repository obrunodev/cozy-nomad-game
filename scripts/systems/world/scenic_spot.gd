class_name ScenicSpot
extends Node3D
## Ponto cênico demarcado do vale (gera tags especiais para clipes do VibeTube e referência visual).

@export var spot_id: StringName = &"scenic_spot"
@export var display_name: String = "Ponto Cênico"
@export var spot_radius: float = 18.0
@export var tags: Array[StringName] = []

@onready var visual_root: Node3D = %VisualRoot
@onready var title_label: Label3D = %TitleLabel
@onready var detect_area: Area3D = %DetectArea
@onready var detect_shape: CollisionShape3D = %DetectShape


func _ready() -> void:
	_ensure_visual()
	_sync_nodes()


func configure(
	p_id: StringName, p_name: String, p_radius: float, p_tags: Array[StringName]
) -> void:
	spot_id = p_id
	display_name = p_name
	spot_radius = p_radius
	tags.clear()
	for t: StringName in p_tags:
		tags.append(t)
	if is_node_ready():
		_sync_nodes()


func _ensure_visual() -> void:
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "SignMesh"
		mi.mesh = PropMeshes.get_scenic_sign_mesh()
		visual_root.add_child(mi)


func _sync_nodes() -> void:
	if title_label != null:
		title_label.text = display_name
	if detect_area != null:
		detect_area.collision_layer = PhysicsLayers.INTERACTABLES
		detect_area.collision_mask = 0
		detect_area.monitoring = false
		detect_area.monitorable = true
	if detect_shape != null:
		var sphere := SphereShape3D.new()
		sphere.radius = spot_radius
		detect_shape.shape = sphere
