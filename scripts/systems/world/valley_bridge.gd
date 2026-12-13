class_name ValleyBridge
extends Node3D
## Ponte sólida autossuficiente sobre o rio (Regra do Módulo Sólido: visual e colisão nascem juntos).
## Pivô no centro da superfície do tabuleiro (y = 0 local = BRIDGE_DECK_Y no mundo).

@export var span_length: float = 68.8
@export var deck_width: float = 8.4
@export var deck_thickness: float = 0.48
@export var railing_height: float = 1.05
@export var pillar_depth: float = 7.6

var _built: bool = false


func _ready() -> void:
	if not _built:
		build(span_length, deck_width)


## Constrói tabuleiro (camada terrain), guarda-corpos e pilares (camada world_solid) do mesmo transform.
func build(p_span_length: float, p_deck_width: float) -> void:
	for child: Node in get_children():
		child.queue_free()
	span_length = p_span_length
	deck_width = p_deck_width
	_built = true

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	var deck_body := StaticBody3D.new()
	deck_body.name = "DeckCollision"
	deck_body.collision_layer = PhysicsLayers.TERRAIN
	deck_body.collision_mask = 0
	add_child(deck_body)

	var solid_body := StaticBody3D.new()
	solid_body.name = "StructureCollision"
	solid_body.collision_layer = PhysicsLayers.WORLD_SOLID
	solid_body.collision_mask = 0
	add_child(solid_body)

	var mat_deck: StandardMaterial3D = WorldMaterials.get_solid_material(
		&"bridge_deck", Color(0.46, 0.34, 0.23), 0.88
	)
	var mat_asphalt_strip: StandardMaterial3D = WorldMaterials.get_solid_material(
		&"bridge_strip", Color(0.32, 0.33, 0.35), 0.82
	)
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(
		&"bridge_wood", Color(0.37, 0.25, 0.16), 0.90
	)
	var mat_stone: StandardMaterial3D = WorldMaterials.get_solid_material(
		&"bridge_stone", Color(0.50, 0.50, 0.48), 0.92
	)

	# 1) Tabuleiro sólido: face superior exatamente em y = 0.0 local
	_add_solid_part(
		visual_root,
		deck_body,
		Vector3(0.0, -deck_thickness * 0.5, 0.0),
		Vector3(span_length, deck_thickness, deck_width),
		mat_deck
	)

	# Faixa de rodagem central apenas visual levemente acima (2 cm) para leitura limpa da pista
	var strip_mesh := MeshInstance3D.new()
	var strip_box := BoxMesh.new()
	strip_box.size = Vector3(span_length - 0.1, 0.04, deck_width - 1.6)
	strip_mesh.mesh = strip_box
	strip_mesh.material_override = mat_asphalt_strip
	strip_mesh.position = Vector3(0.0, 0.005, 0.0)
	visual_root.add_child(strip_mesh)

	# 2) Guarda-corpos sólidos laterais (parede física contínua + trilhos e postes visuais)
	var rail_thick: float = 0.28
	var rail_z: float = deck_width * 0.5 - rail_thick * 0.5
	for side: float in [-1.0, 1.0]:
		var z_pos: float = side * rail_z
		# Collider contínuo intransponível ao longo de todo o guarda-corpo
		var rail_col := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(span_length, railing_height, rail_thick)
		rail_col.shape = rail_shape
		rail_col.position = Vector3(0.0, railing_height * 0.5, z_pos)
		solid_body.add_child(rail_col)

		# Meio-fio baixo de pedra + 2 vigas longitudinais de madeira
		_add_visual_box(
			visual_root,
			Vector3(0.0, 0.14, z_pos),
			Vector3(span_length, 0.28, rail_thick + 0.08),
			mat_stone
		)
		_add_visual_box(
			visual_root,
			Vector3(0.0, 0.62, z_pos),
			Vector3(span_length, 0.14, rail_thick * 0.8),
			mat_wood
		)
		_add_visual_box(
			visual_root,
			Vector3(0.0, railing_height - 0.08, z_pos),
			Vector3(span_length, 0.16, rail_thick),
			mat_wood
		)

		# Postes espaçados ao longo do vão
		var post_count: int = 13
		for i: int in post_count:
			var t: float = float(i) / float(post_count - 1)
			var px: float = lerpf(-span_length * 0.5 + 0.3, span_length * 0.5 - 0.3, t)
			_add_visual_box(
				visual_root,
				Vector3(px, railing_height * 0.5, z_pos),
				Vector3(0.24, railing_height, rail_thick + 0.04),
				mat_wood
			)

	# 3) Cabeceiras sólidas nas pontas (descem para dentro do terreno) + 4 pares de pilares abaixo do leito
	var abutment_h: float = 3.2
	for end_side: float in [-1.0, 1.0]:
		var ax: float = end_side * (span_length * 0.5 - 1.2)
		_add_solid_part(
			visual_root,
			solid_body,
			Vector3(ax, -deck_thickness - abutment_h * 0.5 + 0.05, 0.0),
			Vector3(2.8, abutment_h, deck_width + 0.6),
			mat_stone
		)

	var pillar_xs: Array[float] = [-21.0, -7.0, 7.0, 21.0]
	for px: float in pillar_xs:
		for z_side: float in [-1.0, 1.0]:
			var pz: float = z_side * (deck_width * 0.5 - 1.1)
			_add_solid_part(
				visual_root,
				solid_body,
				Vector3(px, -deck_thickness - pillar_depth * 0.5 + 0.05, pz),
				Vector3(1.15, pillar_depth, 1.15),
				mat_stone
			)
		# Viga transversal sob o tabuleiro ligando o par de pilares
		_add_visual_box(
			visual_root,
			Vector3(px, -deck_thickness - 0.35, 0.0),
			Vector3(1.0, 0.65, deck_width - 0.6),
			mat_wood
		)


func _add_solid_part(
	visual_parent: Node3D,
	body: StaticBody3D,
	pos: Vector3,
	size: Vector3,
	mat: StandardMaterial3D
) -> void:
	_add_visual_box(visual_parent, pos, size, mat)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)


func _add_visual_box(
	visual_parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D
) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	visual_parent.add_child(mi)
