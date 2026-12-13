class_name ValleyBridge
extends Node3D
## Ponte sólida autossuficiente sobre o Riacho das Pedras (estilo madeira/pedra aprovado).
## Pivô no centro da superfície do tabuleiro (y = 0 local = BRIDGE_DECK_Y no mundo).

@export var span_length: float = 23.0
@export var deck_width: float = 5.4
@export var deck_thickness: float = 0.42
@export var railing_height: float = 1.02
@export var pillar_depth: float = 6.2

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
		&"bridge_strip", Color(0.38, 0.35, 0.31), 0.86
	)
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(
		&"bridge_wood", Color(0.37, 0.25, 0.16), 0.90
	)
	var mat_stone: StandardMaterial3D = WorldMaterials.get_solid_material(
		&"bridge_stone", Color(0.50, 0.50, 0.48), 0.92
	)

	# 1) Tabuleiro sólido: face superior levemente elevada (+0.022 m) para transição limpa sem z-fighting com o terreno
	var deck_top_y: float = 0.022
	var deck_bottom_y: float = deck_top_y - deck_thickness
	_add_solid_part(
		visual_root,
		deck_body,
		Vector3(0.0, deck_top_y - deck_thickness * 0.5, 0.0),
		Vector3(span_length, deck_thickness, deck_width),
		mat_deck
	)

	# Prancha central de rodagem embutida no tabuleiro e elevada +1.4 cm (sem faces coplanares)
	var strip_thick: float = 0.034
	var strip_mesh := MeshInstance3D.new()
	var strip_box := BoxMesh.new()
	strip_box.size = Vector3(span_length - 0.12, strip_thick, maxf(deck_width - 1.2, 2.6))
	strip_mesh.mesh = strip_box
	strip_mesh.material_override = mat_asphalt_strip
	strip_mesh.position = Vector3(0.0, deck_top_y + 0.014 - strip_thick * 0.5, 0.0)
	visual_root.add_child(strip_mesh)

	# Rampas sólidas curtas nas 2 cabeceiras (3.6°) conectando tabuleiro ao terreno sem degrau nem z-fighting
	var ramp_len: float = 0.72
	var ramp_thick: float = 0.24
	var ramp_angle: float = 0.062
	var ramp_width: float = deck_width - 0.04
	for end_side: float in [-1.0, 1.0]:
		var rot_z: float = -end_side * ramp_angle
		var edge_x: float = end_side * (span_length * 0.5)
		var ramp_basis := Basis(Vector3.BACK, rot_z)
		# Alinha exatamente a quina superior interna do prisma inclinado em (edge_x, deck_top_y)
		var inner_top_local := Vector3(-end_side * ramp_len * 0.5, ramp_thick * 0.5, 0.0)
		var ramp_center := Vector3(edge_x, deck_top_y, 0.0) - ramp_basis * inner_top_local
		var ramp_xform := Transform3D(ramp_basis, ramp_center)
		_add_solid_part_xform(
			visual_root,
			deck_body,
			ramp_xform,
			Vector3(ramp_len, ramp_thick, ramp_width),
			mat_deck
		)

	# 2) Guarda-corpos sólidos laterais (parede física contínua + trilhos e postes sem faces coplanares)
	var rail_thick: float = 0.24
	var rail_z: float = deck_width * 0.5 - rail_thick * 0.5
	var post_count: int = maxi(5, int(roundf(span_length / 2.8)) + 1)
	var post_bottom_y: float = deck_top_y + 0.06
	var post_top_y: float = deck_top_y + railing_height + 0.06
	var post_height: float = post_top_y - post_bottom_y
	for side: float in [-1.0, 1.0]:
		var z_pos: float = side * rail_z
		var rail_col := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(span_length, railing_height, rail_thick)
		rail_col.shape = rail_shape
		rail_col.position = Vector3(0.0, deck_top_y + railing_height * 0.5, z_pos)
		solid_body.add_child(rail_col)

		# Meio-fio de pedra embutido 4 cm no tabuleiro e recuado 4 cm nas pontas
		var curb_h: float = 0.30
		_add_visual_box(
			visual_root,
			Vector3(0.0, deck_top_y - 0.04 + curb_h * 0.5, z_pos),
			Vector3(span_length - 0.08, curb_h, rail_thick + 0.06),
			mat_stone
		)
		_add_visual_box(
			visual_root,
			Vector3(0.0, deck_top_y + 0.58, z_pos),
			Vector3(span_length - 0.12, 0.12, rail_thick * 0.8),
			mat_wood
		)
		_add_visual_box(
			visual_root,
			Vector3(0.0, deck_top_y + railing_height - 0.07, z_pos),
			Vector3(span_length - 0.12, 0.14, rail_thick),
			mat_wood
		)

		# Postes nascem dentro do meio-fio e sobressaem 6 cm acima do corrimão (zero coplanaridade no topo/base)
		for i: int in post_count:
			var t: float = float(i) / float(post_count - 1)
			var px: float = lerpf(-span_length * 0.5 + 0.25, span_length * 0.5 - 0.25, t)
			_add_visual_box(
				visual_root,
				Vector3(px, post_bottom_y + post_height * 0.5, z_pos),
				Vector3(0.20, post_height, rail_thick + 0.04),
				mat_wood
			)

	# 3) Cabeceiras sólidas nas pontas (descem para dentro do terreno) + pilares proporcionais ao vão
	var abutment_h: float = 3.2
	for end_side: float in [-1.0, 1.0]:
		var ax: float = end_side * (span_length * 0.5 - 0.9)
		_add_solid_part(
			visual_root,
			solid_body,
			Vector3(ax, deck_bottom_y - abutment_h * 0.5 + 0.05, 0.0),
			Vector3(2.2, abutment_h, deck_width + 0.5),
			mat_stone
		)

	var pillar_xs: Array[float] = [-span_length * 0.24, span_length * 0.24]
	if span_length > 40.0:
		pillar_xs = [-span_length * 0.30, -span_length * 0.10, span_length * 0.10, span_length * 0.30]
	for px: float in pillar_xs:
		for z_side: float in [-1.0, 1.0]:
			var pz: float = z_side * (deck_width * 0.5 - 0.85)
			_add_solid_part(
				visual_root,
				solid_body,
				Vector3(px, deck_bottom_y - pillar_depth * 0.5 + 0.05, pz),
				Vector3(0.95, pillar_depth, 0.95),
				mat_stone
			)
		_add_visual_box(
			visual_root,
			Vector3(px, deck_bottom_y - 0.30, 0.0),
			Vector3(0.85, 0.56, deck_width - 0.5),
			mat_wood
		)

	# 4) 2 pequenas lanternas quentes apoiadas nos postes extremos das entradas da ponte
	var mat_bulb := StandardMaterial3D.new()
	mat_bulb.albedo_color = Color(1.0, 0.90, 0.64)
	mat_bulb.emission_enabled = true
	mat_bulb.emission = Color(1.0, 0.80, 0.44)
	mat_bulb.emission_energy_multiplier = 1.6
	for end_side: float in [-1.0, 1.0]:
		var lx: float = end_side * (span_length * 0.5 - 0.25)
		_add_visual_box(visual_root, Vector3(lx, post_top_y + 0.11, rail_z), Vector3(0.24, 0.24, 0.24), mat_bulb)
		var light := OmniLight3D.new()
		light.position = Vector3(lx, post_top_y + 0.26, 0.0)
		light.light_color = Color(1.0, 0.80, 0.50)
		light.light_energy = 1.4
		light.omni_range = 10.5
		light.distance_fade_enabled = true
		light.distance_fade_begin = 34.0
		light.shadow_enabled = false
		visual_root.add_child(light)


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


func _add_solid_part_xform(
	visual_parent: Node3D,
	body: StaticBody3D,
	xform: Transform3D,
	size: Vector3,
	mat: StandardMaterial3D
) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.transform = xform
	visual_parent.add_child(mi)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.transform = xform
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
