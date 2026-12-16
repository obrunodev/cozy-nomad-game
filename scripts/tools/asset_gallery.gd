extends TestRunner
## Galeria isolada de assets 3D (--gallery): valida contrato 1 u = 1 m, pivô y = 0, frente -Z e captura fotos.

const PINE_SCENE: PackedScene = preload("res://scenes/props/pine_tree.tscn")
const ROUND_TREE_SCENE: PackedScene = preload("res://scenes/props/round_tree.tscn")
const ROCK_SCENE: PackedScene = preload("res://scenes/props/rock_prop.tscn")
const SCENIC_SCENE: PackedScene = preload("res://scenes/world/scenic_spot.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BICYCLE_SCENE: PackedScene = preload("res://scenes/vehicles/bicycle.tscn")
const TENT_SCENE: PackedScene = preload("res://scenes/camp/tent.tscn")
const STOVE_SCENE: PackedScene = preload("res://scenes/camp/camp_stove.tscn")
const OLD_CAR_SCENE: PackedScene = preload("res://scenes/vehicles/old_car.tscn")
const FOLDING_CHAIR_SCENE: PackedScene = preload("res://scenes/camp/folding_chair.tscn")
const CAMP_LIGHTS_SCENE: PackedScene = preload("res://scenes/camp/camp_lights.tscn")
const CAMP_RADIO_SCENE: PackedScene = preload("res://scenes/camp/camp_radio.tscn")
const TRIPOD_SCENE: PackedScene = preload("res://scenes/camp/camera_tripod.tscn")
const PLAQUE_SCENE: PackedScene = preload("res://scenes/camp/vibetube_plaque.tscn")

var _stage: Node3D = null
var _cam: Camera3D = null


func run() -> void:
	_stage = Node3D.new()
	_stage.name = "GalleryStage"
	main.add_child(_stage)

	_setup_isolated_studio()
	_setup_meter_grid_floor()

	var entries: Array[Dictionary] = [
		{"name": "Player_175cm", "node": _make_player_sample(), "x": -12.8, "min_h": 1.65, "max_h": 1.85},
		{"name": "Bicycle", "node": _make_bicycle_sample(), "x": -10.4, "min_h": 0.95, "max_h": 1.20},
		{"name": "OldCar", "node": _make_old_car_sample(), "x": -7.4, "min_h": 1.40, "max_h": 1.75},
		{"name": "CampStove", "node": STOVE_SCENE.instantiate(), "x": -4.6, "min_h": 0.45, "max_h": 0.80},
		{"name": "CampTent_Solo", "node": _make_tent_sample(0), "x": -2.2, "min_h": 1.12, "max_h": 1.38},
		{"name": "CampTent_Igloo", "node": _make_tent_sample(1), "x": 0.8, "min_h": 1.35, "max_h": 1.65},
		{"name": "RockProp", "node": ROCK_SCENE.instantiate(), "x": 3.6, "min_h": 0.90, "max_h": 1.35},
		{"name": "ScenicSpot", "node": _make_scenic_sample(), "x": 6.2, "min_h": 1.90, "max_h": 2.30},
		{"name": "RoundTree", "node": ROUND_TREE_SCENE.instantiate(), "x": 9.4, "min_h": 4.80, "max_h": 6.20},
		{"name": "PineTree", "node": PINE_SCENE.instantiate(), "x": 13.4, "min_h": 6.50, "max_h": 7.60},
		{"name": "Player_Wardrobe", "node": _make_wardrobe_player_sample(), "x": 16.8, "min_h": 1.72, "max_h": 2.02},
		{"name": "Bike_Pannier", "node": _make_pannier_bicycle_sample(), "x": 18.8, "min_h": 0.95, "max_h": 1.22},
		{"name": "FoldingChair", "node": FOLDING_CHAIR_SCENE.instantiate(), "x": 20.6, "min_h": 0.78, "max_h": 0.96},
		{"name": "CampRadio", "node": CAMP_RADIO_SCENE.instantiate(), "x": 22.0, "min_h": 0.35, "max_h": 0.56},
		{"name": "VibeTubePlaque", "node": PLAQUE_SCENE.instantiate(), "x": 23.4, "min_h": 0.85, "max_h": 1.05},
		{"name": "CameraTripod", "node": TRIPOD_SCENE.instantiate(), "x": 25.0, "min_h": 1.32, "max_h": 1.56},
		{"name": "CampLights", "node": CAMP_LIGHTS_SCENE.instantiate(), "x": 27.6, "min_h": 1.98, "max_h": 2.26},
	]

	for entry: Dictionary in entries:
		var node: Node3D = entry["node"] as Node3D
		node.position = Vector3(float(entry["x"]), 0.0, 0.0)
		_stage.add_child(node)

	await wait_frames(2)

	for entry: Dictionary in entries:
		var ename: String = String(entry["name"])
		var node: Node3D = entry["node"] as Node3D
		var vroot: Node = node.get_node_or_null("VisualRoot")
		check(vroot != null, "Gallery %s possui filho VisualRoot" % ename)
		var aabb: AABB = _compute_visual_aabb(node)
		check(aabb.size.y > 0.01, "Gallery %s possui geometria visual válida" % ename)
		check_near(aabb.position.y, 0.0, 0.05, "Gallery %s pivô apoiado em y = 0" % ename)
		var min_h: float = float(entry["min_h"])
		var max_h: float = float(entry["max_h"])
		check(
			aabb.size.y >= min_h and aabb.size.y <= max_h,
			"Gallery %s altura dentro de [%.2f, %.2f] m (obtido %.2f m)" % [ename, min_h, max_h, aabb.size.y]
		)

	# Regressão anti-z-fighting e folga de chapéus/cosméticos (#17)
	var head_aabb: AABB = EntityMeshes.get_player_head_mesh().get_aabb()
	var hair_aabb: AABB = EntityMeshes.get_player_hair_mesh().get_aabb()
	check(
		hair_aabb.position.z <= -0.17,
		"Avatar: frente do cabelo sobressai da testa sem z-fighting (hair_z=%.3f vs head_z=-0.160)" % hair_aabb.position.z
	)
	check(
		absf(hair_aabb.position.x - head_aabb.position.x) >= 0.01,
		"Avatar: laterais do cabelo afastadas da cabeça sem z-fighting (delta_x=%.3f)" % absf(hair_aabb.position.x - head_aabb.position.x)
	)
	for hat_id: StringName in [&"trail_cap", &"nomad_beanie", &"explorer_hat", &"vibetube_cap"]:
		var hm: ArrayMesh = AvatarCosmeticsMeshes.get_hat_mesh(hat_id)
		check(hm != null, "Malha do chapéu '%s' disponível" % String(hat_id))
		if hm != null:
			var ha: AABB = hm.get_aabb()
			check(ha.end.y >= hair_aabb.end.y + 0.014, "Chapéu '%s' mantém folga >= 1,4 cm acima do cabelo" % String(hat_id))

	var wp: PlayerController = entries[10]["node"] as PlayerController
	if wp != null and wp.avatar_rig != null:
		var h_mi: MeshInstance3D = wp.avatar_rig.hair_hat_slot.get_node_or_null("PlayerHatMesh") as MeshInstance3D
		var c_mi: MeshInstance3D = wp.avatar_rig.torso_pivot.get_node_or_null("RaincoatExtrasMesh") as MeshInstance3D
		check(
			h_mi != null and c_mi != null
			and h_mi.layers == PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
			and c_mi.layers == PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN,
			"Player_Wardrobe herda layer oculto da 1ª pessoa no chapéu e capa"
		)

	if not is_headless and not shots_dir.is_empty():
		# Foto 1: vista frontal (câmera em -Z olhando para +Z, vendo a frente -Z de cada asset)
		_cam.position = Vector3(0.5, 4.0, -16.5)
		_cam.look_at(Vector3(0.5, 2.4, 0.0), Vector3.UP)
		_cam.reset_physics_interpolation()
		await take_shot("gallery_01_front")

		# Foto 2: vista lateral/3/4 confirmando pivô y = 0 na grade de 1 m e frente -Z
		_cam.position = Vector3(-14.5, 3.6, -9.0)
		_cam.look_at(Vector3(0.5, 2.1, 0.0), Vector3.UP)
		_cam.reset_physics_interpolation()
		await take_shot("gallery_02_side")

		# Foto 3: close-up dos novos assets da Issue #17 (Wardrobe, Alforje e props do cantinho)
		_cam.position = Vector3(22.2, 2.8, -9.2)
		_cam.look_at(Vector3(22.2, 1.15, 0.0), Vector3.UP)
		_cam.reset_physics_interpolation()
		await take_shot("gallery_03_issue17")

	finish()


func _make_player_sample() -> Node3D:
	var p: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	p.process_mode = Node.PROCESS_MODE_DISABLED
	return p


func _make_bicycle_sample() -> Node3D:
	var b: BicycleController = BICYCLE_SCENE.instantiate() as BicycleController
	b.process_mode = Node.PROCESS_MODE_DISABLED
	return b


func _make_wardrobe_player_sample() -> Node3D:
	var p: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var app := AvatarAppearanceData.create_default()
	AvatarCosmeticsHelper.equip_cosmetic(app, &"raincoat_yellow")
	AvatarCosmeticsHelper.equip_cosmetic(app, &"explorer_hat")
	AvatarCosmeticsHelper.equip_cosmetic(app, &"mustard_retro")
	p.appearance = app
	return p


func _make_pannier_bicycle_sample() -> Node3D:
	var b: BicycleController = BICYCLE_SCENE.instantiate() as BicycleController
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b.pannier_equipped = true
	return b


func _make_old_car_sample() -> Node3D:
	var c: VehicleController = OLD_CAR_SCENE.instantiate() as VehicleController
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c.freeze = true
	return c


func _make_tent_sample(tier: int) -> Node3D:
	var t: CampTent = TENT_SCENE.instantiate() as CampTent
	t.tent_tier = tier
	return t


func _make_scenic_sample() -> Node3D:
	var spot: ScenicSpot = SCENIC_SCENE.instantiate() as ScenicSpot
	spot.configure(&"gallery_sample", "Mirante Teste", 12.0, [&"vista"])
	return spot


func _setup_isolated_studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.76, 0.84, 0.90)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.86, 0.90)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var we := WorldEnvironment.new()
	we.environment = env
	_stage.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-40.0, -145.0, 0.0)
	_stage.add_child(sun)

	_cam = Camera3D.new()
	_cam.fov = 52.0
	_stage.add_child(_cam)
	_cam.current = true


func _setup_meter_grid_floor() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(56.0, 20.0)

	var grid_shader := Shader.new()
	grid_shader.code = """
shader_type spatial;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 g1 = abs(fract(wp.xz - 0.5) - 0.5) / fwidth(wp.xz);
	float line1 = 1.0 - min(min(g1.x, g1.y), 1.0);
	vec2 g5 = abs(fract(wp.xz * 0.2 - 0.5) - 0.5) / fwidth(wp.xz * 0.2);
	float line5 = 1.0 - min(min(g5.x, g5.y), 1.0);
	vec3 col = vec3(0.86, 0.85, 0.82);
	col = mix(col, vec3(0.58, 0.60, 0.62), line1 * 0.55);
	col = mix(col, vec3(0.26, 0.30, 0.36), line5 * 0.85);
	// Linha vermelha suave marcando Z = 0 e seta de frente -Z
	if (abs(wp.z) < 0.04) {
		col = vec3(0.76, 0.28, 0.24);
	}
	ALBEDO = col;
	ROUGHNESS = 0.92;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = grid_shader

	var mi := MeshInstance3D.new()
	mi.mesh = floor_mesh
	mi.position = Vector3(7.0, 0.0, 0.0)
	mi.material_override = mat
	_stage.add_child(mi)


func _compute_visual_aabb(root: Node3D) -> AABB:
	var merged := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var local_aabb: AABB = mi.get_aabb()
			var rel_xf: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
			var world_aabb: AABB = rel_xf * local_aabb
			if not has_any:
				merged = world_aabb
				has_any = true
			else:
				merged = merged.merge(world_aabb)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return merged
