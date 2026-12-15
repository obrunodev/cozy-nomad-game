class_name ValleyWorld
extends Node3D
## Cena raiz da Fase 1 ("Camping Recanto do Pinhal"): orquestra terreno com texturas nítidas,
## água, ponte sólida, estruturas do camping, cerca/lotes/mirante, pontos cênicos e floresta densa.

const BRIDGE_SCENE: PackedScene = preload("res://scenes/world/valley_bridge.tscn")
const SCENIC_SPOT_SCENE: PackedScene = preload("res://scenes/world/scenic_spot.tscn")
const TERRAIN_SHADER: Shader = preload("res://assets/materials/terrain_splat.gdshader")
const WATER_SHADER: Shader = preload("res://assets/materials/water_cozy.gdshader")

var layout: ValleyLayout = null
var terrain: TerrainGenerator = null
var terrain_textures: TerrainTextures = null
var prop_scatter: PropScatter = null
var campground_details: CampgroundDetails = null
var bridge: ValleyBridge = null
var village: VillageDistrict = null
var wildlife: AmbientWildlife = null
var scenic_nodes: Array[ScenicSpot] = []
var terrain_body: StaticBody3D = null
var terrain_mesh_instance: MeshInstance3D = null
var water_mesh_instance: MeshInstance3D = null
var world_environment: WorldEnvironment = null
var sun_light: DirectionalLight3D = null

var _built: bool = false


func _ready() -> void:
	if not _built:
		build_world()


## Monta todos os subsistemas estáticos do camping em ordem determinística.
func build_world() -> void:
	if _built:
		return
	_built = true

	layout = ValleyLayout.new()
	terrain = TerrainGenerator.new()
	terrain.generate(layout)

	terrain_textures = TerrainTextures.new()
	terrain_textures.generate_all()

	_setup_default_day_atmosphere()
	_build_terrain_nodes()
	_build_water_node()
	_build_bridge_node()
	_build_village_node()
	_build_campground_details()
	_build_scenic_spots()
	_build_vegetation()
	_build_wildlife()


func get_surface_mask() -> SurfaceMask:
	return terrain.surface_mask if terrain != null else null


func height_at(world_x: float, world_z: float) -> float:
	if terrain == null:
		return 0.0
	return terrain.height_at(world_x, world_z)


func _setup_default_day_atmosphere() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.28, 0.56, 0.88)
	sky_mat.sky_horizon_color = Color(0.76, 0.86, 0.94)
	sky_mat.ground_bottom_color = Color(0.24, 0.30, 0.22)
	sky_mat.ground_horizon_color = Color(0.64, 0.72, 0.66)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.85, 0.92)
	env.fog_density = 0.0012

	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = env
	add_child(world_environment)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.95, 0.86)
	sun_light.light_energy = 1.25
	sun_light.shadow_enabled = true
	sun_light.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	add_child(sun_light)


func _build_terrain_nodes() -> void:
	var splat_textures: Array[ImageTexture] = terrain.surface_mask.build_splat_textures()
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("splat_a", splat_textures[0])
	mat.set_shader_parameter("splat_b", splat_textures[1])
	mat.set_shader_parameter("tex_grass", terrain_textures.grass_albedo_h)
	mat.set_shader_parameter("tex_forest", terrain_textures.forest_albedo_h)
	mat.set_shader_parameter("tex_dirt", terrain_textures.dirt_albedo_h)
	mat.set_shader_parameter("tex_gravel", terrain_textures.gravel_albedo_h)
	mat.set_shader_parameter("tex_sand", terrain_textures.sand_albedo_h)

	terrain_mesh_instance = MeshInstance3D.new()
	terrain_mesh_instance.name = "TerrainMesh"
	terrain_mesh_instance.mesh = terrain.build_terrain_mesh()
	terrain_mesh_instance.material_override = mat
	add_child(terrain_mesh_instance)

	terrain_body = StaticBody3D.new()
	terrain_body.name = "TerrainBody"
	terrain_body.collision_layer = PhysicsLayers.TERRAIN
	terrain_body.collision_mask = 0

	var col := CollisionShape3D.new()
	col.name = "TerrainCollision"
	col.shape = terrain.build_collision_shape()
	col.scale = Vector3(terrain.cell_size, 1.0, terrain.cell_size)
	terrain_body.add_child(col)
	add_child(terrain_body)


func _build_water_node() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(ValleyLayout.WORLD_SIZE, ValleyLayout.WORLD_SIZE)
	plane.subdivide_width = 72
	plane.subdivide_depth = 72

	var water_mat := ShaderMaterial.new()
	water_mat.shader = WATER_SHADER

	water_mesh_instance = MeshInstance3D.new()
	water_mesh_instance.name = "WaterSurface"
	water_mesh_instance.mesh = plane
	water_mesh_instance.material_override = water_mat
	water_mesh_instance.position = Vector3(0.0, ValleyLayout.WATER_Y, 0.0)
	water_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mesh_instance)


func _build_bridge_node() -> void:
	var inst: Node = BRIDGE_SCENE.instantiate()
	bridge = inst as ValleyBridge
	bridge.name = "ValleyBridge"
	bridge.position = layout.bridge_center_world()
	bridge.build(layout.bridge_length() + 1.0, ValleyLayout.BRIDGE_WIDTH)
	add_child(bridge)


func _build_village_node() -> void:
	village = VillageDistrict.new()
	village.name = "VillageDistrict"
	add_child(village)
	village.build()


func _build_campground_details() -> void:
	campground_details = CampgroundDetails.new()
	campground_details.name = "CampgroundDetails"
	add_child(campground_details)
	campground_details.build(terrain, layout)


func _build_scenic_spots() -> void:
	var spots_root := Node3D.new()
	spots_root.name = "ScenicSpots"
	add_child(spots_root)
	scenic_nodes.clear()

	for entry: Dictionary in layout.scenic_spots:
		var pos2: Vector2 = entry["pos"]
		var sid: StringName = entry["id"]
		var sname: String = String(entry["name"])
		var srad: float = float(entry["radius"])
		var raw_tags: Variant = entry["tags"]
		var typed_tags: Array[StringName] = []
		if raw_tags is Array:
			var arr: Array = raw_tags
			for t: Variant in arr:
				typed_tags.append(StringName(String(t)))

		var inst: Node = SCENIC_SPOT_SCENE.instantiate()
		var spot: ScenicSpot = inst as ScenicSpot
		spot.name = "Scenic_" + String(sid)
		var sy: float = terrain.height_at(pos2.x, pos2.y)
		var spot_pos := Vector3(pos2.x, sy, pos2.y)
		var look_target := Vector3(0.0, sy, 0.0)
		if spot_pos.distance_to(look_target) > 1.0:
			spot.look_at_from_position(spot_pos, look_target, Vector3.UP)
		else:
			spot.position = spot_pos
		spot.configure(sid, sname, srad, typed_tags)
		spots_root.add_child(spot)
		scenic_nodes.append(spot)


func _build_vegetation() -> void:
	var veg_root := Node3D.new()
	veg_root.name = "Vegetation"
	add_child(veg_root)

	prop_scatter = PropScatter.new()
	prop_scatter.populate(veg_root, terrain, layout)


func _build_wildlife() -> void:
	wildlife = AmbientWildlife.new()
	wildlife.name = "AmbientWildlife"
	add_child(wildlife)
	wildlife.setup(terrain, layout, prop_scatter)
