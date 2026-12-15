class_name AtmosphereJuice
extends Node3D
## Noite mágica e juice sensorial: vagalumes (sem OmniLight3D), céu estrelado + estrela cadente rara,
## fagulhas da fogueira coletiva, vapor de madrugada (04:00-07:00), respingos e resposta sutil a eventos raros.

const FIREFLY_COUNT: int = 54
const FIREPIT_SPARK_COUNT: int = 24
const SPLASH_PARTICLE_COUNT: int = 20
const BREATH_PARTICLE_COUNT: int = 10
const STAR_COUNT: int = 160
const SHOOTING_STAR_WINDOW_SEC: float = 10.0

var fireflies_mmi: MultiMeshInstance3D = null
var stars_mmi: MultiMeshInstance3D = null
var shooting_star_mesh: MeshInstance3D = null
var firepit_sparks: CPUParticles3D = null
var breath_particles: CPUParticles3D = null
var splash_particles: CPUParticles3D = null
var rare_visuals: RareNightVisuals = null
var owl_silhouette: Node3D = null
var rare_eyes_node: Node3D = null

var _world: ValleyWorld = null
var _player: PlayerController = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _splash_sfx: AudioStreamPlayer3D = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _elapsed: float = 0.0
var _fireflies: Array[Dictionary] = []
var _firefly_clusters: Array[Vector3] = []
var _star_dirs: Array[Vector3] = []
var _stars_mat: StandardMaterial3D = null

var _shooting_star_active: bool = false
var _shooting_star_t: float = 0.0
var _shooting_star_start: Vector3 = Vector3.ZERO
var _shooting_star_end: Vector3 = Vector3.ZERO
var _shooting_star_cooldown: float = 65.0
var _last_shooting_star_age: float = 999.0

var _breath_cycle: float = 0.0
var _splash_sfx_cooldown: float = 0.0


func _ready() -> void:
	_rng.seed = 202614
	if not Events.rare_night_event_triggered.is_connected(_on_rare_night_event_triggered):
		Events.rare_night_event_triggered.connect(_on_rare_night_event_triggered)


func _exit_tree() -> void:
	if Events.rare_night_event_triggered.is_connected(_on_rare_night_event_triggered):
		Events.rare_night_event_triggered.disconnect(_on_rare_night_event_triggered)


func setup(
	world: ValleyWorld,
	player: PlayerController,
	_camp: CampManager,
	lighting: WorldLighting,
	weather: WeatherSystem
) -> void:
	_world = world
	_player = player
	_lighting = lighting
	_weather = weather

	_build_fireflies()
	_build_stars_and_shooting_star()
	_build_firepit_sparks()
	_build_breath_and_splashes()
	rare_visuals = RareNightVisuals.new()
	rare_visuals.name = "RareNightVisuals"
	add_child(rare_visuals)
	rare_visuals.setup(_world, _player)
	owl_silhouette = rare_visuals.owl_silhouette
	rare_eyes_node = rare_visuals.rare_eyes_node
	step_juice(0.016)


func is_fireflies_active() -> bool:
	var h: float = _current_hour()
	var night_win: bool = h >= 19.5 or h <= 4.5
	return night_win and not _is_raining()


func is_shooting_star_recent(max_age: float = SHOOTING_STAR_WINDOW_SEC) -> bool:
	return _last_shooting_star_age <= max_age


func is_stargazing_night_active() -> bool:
	var d: int = _lighting.day_count if _lighting != null else 1
	var h: float = _current_hour()
	var eff_day: int = d - 1 if (h < 6.0 and d > 1) else d
	return CampingSchedule.is_stargazing_night(eff_day)


func get_shooting_star_cooldown_range() -> Vector2:
	if is_stargazing_night_active():
		return Vector2(35.0, 55.0)
	return Vector2(105.0, 165.0)


func get_firefly_cluster_positions() -> Array[Vector3]:
	return _firefly_clusters


func is_breath_vapor_active() -> bool:
	var h: float = _current_hour()
	return h >= 4.0 and h <= 7.0


func trigger_shooting_star_now(viewer_pos: Vector3 = Vector3.ZERO, forward_dir: Vector3 = Vector3.FORWARD) -> void:
	var vp: Vector3 = viewer_pos if viewer_pos != Vector3.ZERO else _resolve_viewer_pos()
	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z)
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var dir_a: Vector3 = (fwd * 1.0 - right * 0.42 + Vector3(0.0, 0.42, 0.0)).normalized()
	var dir_b: Vector3 = (fwd * 0.96 + right * 0.44 + Vector3(0.0, 0.22, 0.0)).normalized()
	_shooting_star_start = vp + dir_a * 210.0
	_shooting_star_end = vp + dir_b * 210.0
	_shooting_star_t = 0.0
	_shooting_star_active = true
	_last_shooting_star_age = 0.0
	if shooting_star_mesh != null:
		shooting_star_mesh.visible = true


func _process(delta: float) -> void:
	step_juice(delta)


func step_juice(delta: float) -> void:
	_elapsed += delta
	_last_shooting_star_age += delta
	_splash_sfx_cooldown = maxf(0.0, _splash_sfx_cooldown - delta)

	var viewer_pos: Vector3 = _resolve_viewer_pos()
	_step_fireflies(viewer_pos)
	_step_stars_and_shooting_star(delta, viewer_pos)
	_step_firepit_sparks(viewer_pos)
	_step_breath_vapor(delta)
	_step_water_splashes(delta)
	if rare_visuals != null:
		rare_visuals.step(delta, viewer_pos)


func _step_fireflies(viewer_pos: Vector3) -> void:
	if fireflies_mmi == null or fireflies_mmi.multimesh == null:
		return
	var active: bool = is_fireflies_active()
	fireflies_mmi.visible = active
	if not active:
		return
	var mm: MultiMesh = fireflies_mmi.multimesh
	for i: int in _fireflies.size():
		var ff: Dictionary = _fireflies[i]
		var anc: Vector3 = ff["anchor"]
		if Vector2(anc.x - viewer_pos.x, anc.z - viewer_pos.z).length_squared() > 85.0 * 85.0:
			continue
		var ph: float = float(ff["phase"]) + _elapsed * float(ff["speed"])
		var pos := Vector3(
			anc.x + sin(ph) * 1.45,
			anc.y + sin(ph * 1.7) * 0.38,
			anc.z + cos(ph * 0.9) * 1.45
		)
		var pulse: float = 0.28 + 0.72 * pow(0.5 + 0.5 * sin(_elapsed * float(ff["blink_hz"]) + float(ff["phase"])), 2.0)
		var sc: float = 0.055 * (0.65 + 0.55 * pulse)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(sc, sc, sc)), pos))
		mm.set_instance_color(i, Color(1.0, 0.92, 0.36, pulse * 0.95))


func _step_stars_and_shooting_star(delta: float, viewer_pos: Vector3) -> void:
	var h: float = _current_hour()
	var night_alpha: float = 0.0
	if h >= 20.5 or h <= 4.5:
		night_alpha = 1.0
	elif h > 19.0 and h < 20.5:
		night_alpha = (h - 19.0) / 1.5
	elif h > 4.5 and h < 5.8:
		night_alpha = 1.0 - ((h - 4.5) / 1.3)

	var weather_mult: float = 1.0
	if _weather != null:
		if _weather.current_weather == WeatherSystem.WeatherKind.RAIN:
			weather_mult = 0.0
		elif _weather.current_weather == WeatherSystem.WeatherKind.CLOUDY:
			weather_mult = 0.25

	var final_star_alpha: float = night_alpha * weather_mult
	if stars_mmi != null:
		stars_mmi.visible = final_star_alpha > 0.03
		if stars_mmi.visible:
			stars_mmi.global_position = Vector3(viewer_pos.x, 0.0, viewer_pos.z)
			if _stars_mat != null:
				_stars_mat.albedo_color = Color(0.95, 0.97, 1.0, final_star_alpha * 0.88)

	if night_alpha > 0.65 and not _is_raining():
		_shooting_star_cooldown -= delta
		if _shooting_star_cooldown <= 0.0:
			var rng_cd: Vector2 = get_shooting_star_cooldown_range()
			_shooting_star_cooldown = _rng.randf_range(rng_cd.x, rng_cd.y)
			var fwd: Vector3 = _player.get_aim_forward() if (_player != null and is_instance_valid(_player)) else Vector3.FORWARD
			trigger_shooting_star_now(viewer_pos, fwd)
	elif _shooting_star_cooldown > 55.0 and is_stargazing_night_active():
		_shooting_star_cooldown = _rng.randf_range(35.0, 55.0)

	if _shooting_star_active and shooting_star_mesh != null:
		_shooting_star_t += delta / 1.35
		if _shooting_star_t >= 1.0:
			_shooting_star_active = false
			shooting_star_mesh.visible = false
		else:
			var cur_pos: Vector3 = _shooting_star_start.lerp(_shooting_star_end, _shooting_star_t)
			var dir: Vector3 = (_shooting_star_end - _shooting_star_start).normalized()
			shooting_star_mesh.visible = true
			if cur_pos.distance_to(cur_pos + dir) > 0.01:
				shooting_star_mesh.look_at_from_position(cur_pos, cur_pos + dir, Vector3.UP)


func _step_firepit_sparks(viewer_pos: Vector3) -> void:
	if firepit_sparks == null:
		return
	var fire_pos := Vector3(-18.5, ValleyLayout.CONVIVENCIA_Y + 0.35, 20.5)
	var near: bool = fire_pos.distance_squared_to(viewer_pos) <= 85.0 * 85.0
	firepit_sparks.visible = near
	firepit_sparks.emitting = near


func _step_breath_vapor(delta: float) -> void:
	if breath_particles == null:
		return
	var active: bool = is_breath_vapor_active() and _player != null and is_instance_valid(_player)
	if active and (_player.current_state == PlayerController.PlayerState.CAMP_SHELTER or _player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE):
		active = false
	if not active:
		breath_particles.emitting = false
		return

	_breath_cycle = fmod(_breath_cycle + delta, 2.6)
	var puffing: bool = _breath_cycle <= 0.42
	var mouth_pos: Vector3 = _player.global_position + Vector3(0.0, 1.40, 0.0)
	if _player.current_state == PlayerController.PlayerState.SITTING_RELAX and _player.camera_pivot != null:
		mouth_pos = _player.camera_pivot.global_position + Vector3(0.0, -0.16, 0.0)
	var fwd: Vector3 = _player.get_aim_forward().normalized()
	breath_particles.global_position = mouth_pos + fwd * 0.24
	breath_particles.direction = (fwd + Vector3(0.0, 0.22, 0.0)).normalized()
	breath_particles.emitting = puffing


func _step_water_splashes(delta: float) -> void:
	if splash_particles == null or _player == null or not is_instance_valid(_player):
		return
	var st: PlayerController.PlayerState = _player.current_state
	var can_splash_state: bool = (st == PlayerController.PlayerState.ON_FOOT or st == PlayerController.PlayerState.RIDING_BIKE or st == PlayerController.PlayerState.CAMERA_MODE)
	if not can_splash_state:
		splash_particles.emitting = false
		return

	var pos: Vector3 = _player.global_position
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	if st == PlayerController.PlayerState.RIDING_BIKE and _player.active_bike is BicycleController:
		speed = absf((_player.active_bike as BicycleController).forward_speed)

	var in_shallow_water: bool = (
		_world != null and _world.layout != null
		and _world.layout.water_distance(pos.x, pos.z) <= 0.9
		and pos.y <= ValleyLayout.WATER_Y + 0.18
	)
	var wet_moving: bool = speed > 0.65 and (_is_raining() or in_shallow_water)
	splash_particles.global_position = Vector3(pos.x, pos.y + 0.04, pos.z)
	splash_particles.emitting = wet_moving

	if wet_moving and _splash_sfx != null and _splash_sfx_cooldown <= 0.0 and DisplayServer.get_name() != "headless":
		_splash_sfx_cooldown = 0.42 if speed < 5.0 else 0.28
		_splash_sfx.global_position = pos
		_splash_sfx.play()


func _on_rare_night_event_triggered(event_id: StringName, world_pos: Vector3) -> void:
	if rare_visuals != null:
		rare_visuals.trigger_event(event_id, world_pos, _resolve_viewer_pos())


func _build_fireflies() -> void:
	var cluster_centers: Array[Vector2] = [
		Vector2(2.0, -51.0),
		Vector2(8.0, -47.0),
		Vector2(14.0, 14.0),
		Vector2(29.0, 26.0),
		Vector2(41.0, 44.0),
		Vector2(62.0, -16.5),
		Vector2(66.0, -12.0),
		Vector2(-43.0, 22.0),
	]
	_firefly_clusters.clear()
	for c2: Vector2 in cluster_centers:
		var cy: float = (_world.height_at(c2.x, c2.y) if _world != null else 5.5) + 1.1
		_firefly_clusters.append(Vector3(c2.x, cy, c2.y))

	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	box.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = FIREFLY_COUNT

	_fireflies.clear()
	for i: int in FIREFLY_COUNT:
		var cc: Vector2 = cluster_centers[i % cluster_centers.size()]
		var fx: float = cc.x + _rng.randf_range(-4.5, 4.5)
		var fz: float = cc.y + _rng.randf_range(-4.5, 4.5)
		var fy: float = (_world.height_at(fx, fz) if _world != null else 5.5) + _rng.randf_range(0.6, 1.8)
		var anc := Vector3(fx, fy, fz)
		_fireflies.append({
			"anchor": anc,
			"phase": _rng.randf_range(0.0, TAU),
			"speed": _rng.randf_range(0.6, 1.25),
			"blink_hz": _rng.randf_range(1.4, 2.8),
		})
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.055, 0.055, 0.055)), anc))
		mm.set_instance_color(i, Color(1.0, 0.92, 0.36, 0.9))

	fireflies_mmi = MultiMeshInstance3D.new()
	fireflies_mmi.name = "FirefliesMMI"
	fireflies_mmi.multimesh = mm
	fireflies_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fireflies_mmi.visibility_range_end = 75.0
	fireflies_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireflies_mmi.visible = false
	add_child(fireflies_mmi)


func _build_stars_and_shooting_star() -> void:
	var star_box := BoxMesh.new()
	star_box.size = Vector3(1.1, 1.1, 1.1)
	_stars_mat = StandardMaterial3D.new()
	_stars_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stars_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stars_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.85)
	_stars_mat.disable_fog = true
	star_box.material = _stars_mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star_box
	mm.instance_count = STAR_COUNT
	_star_dirs.clear()
	for i: int in STAR_COUNT:
		var az: float = _rng.randf_range(0.0, TAU)
		var el: float = _rng.randf_range(deg_to_rad(14.0), deg_to_rad(84.0))
		var dir := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
		_star_dirs.append(dir)
		var pos: Vector3 = dir * 310.0
		var sc: float = _rng.randf_range(0.55, 1.45)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(sc, sc, sc)), pos))

	stars_mmi = MultiMeshInstance3D.new()
	stars_mmi.name = "NightStarsMMI"
	stars_mmi.multimesh = mm
	stars_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	stars_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars_mmi.visible = false
	add_child(stars_mmi)

	var streak := BoxMesh.new()
	streak.size = Vector3(0.42, 0.42, 11.5)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.96, 0.78)
	smat.disable_fog = true
	streak.material = smat
	shooting_star_mesh = MeshInstance3D.new()
	shooting_star_mesh.name = "ShootingStar"
	shooting_star_mesh.mesh = streak
	shooting_star_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shooting_star_mesh.visible = false
	add_child(shooting_star_mesh)


func _build_firepit_sparks() -> void:
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.045, 0.045, 0.045)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.66, 0.20)
	mat.disable_fog = true
	spark_mesh.material = mat

	firepit_sparks = CPUParticles3D.new()
	firepit_sparks.name = "FirepitEmberSparks"
	firepit_sparks.position = Vector3(-18.5, ValleyLayout.CONVIVENCIA_Y + 0.35, 20.5)
	firepit_sparks.amount = FIREPIT_SPARK_COUNT
	firepit_sparks.lifetime = 1.6
	firepit_sparks.mesh = spark_mesh
	firepit_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	firepit_sparks.emission_sphere_radius = 0.42
	firepit_sparks.direction = Vector3(0.0, 1.0, 0.0)
	firepit_sparks.spread = 24.0
	firepit_sparks.gravity = Vector3(0.0, 0.45, 0.0)
	firepit_sparks.initial_velocity_min = 0.85
	firepit_sparks.initial_velocity_max = 1.75
	firepit_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(firepit_sparks)


func _build_breath_and_splashes() -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.06
	puff.height = 0.12
	puff.radial_segments = 6
	puff.rings = 3
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.92, 0.95, 0.98, 0.28)
	puff.material = bmat

	breath_particles = CPUParticles3D.new()
	breath_particles.name = "DawnBreathVapor"
	breath_particles.emitting = false
	breath_particles.amount = BREATH_PARTICLE_COUNT
	breath_particles.lifetime = 0.85
	breath_particles.mesh = puff
	breath_particles.spread = 16.0
	breath_particles.gravity = Vector3(0.0, 0.28, 0.0)
	breath_particles.initial_velocity_min = 0.45
	breath_particles.initial_velocity_max = 0.85
	breath_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(breath_particles)

	var drop := BoxMesh.new()
	drop.size = Vector3(0.035, 0.035, 0.035)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.78, 0.88, 0.96, 0.65)
	drop.material = smat

	splash_particles = CPUParticles3D.new()
	splash_particles.name = "PuddleSplashParticles"
	splash_particles.emitting = false
	splash_particles.amount = SPLASH_PARTICLE_COUNT
	splash_particles.lifetime = 0.36
	splash_particles.mesh = drop
	splash_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	splash_particles.emission_ring_radius = 0.24
	splash_particles.emission_ring_inner_radius = 0.06
	splash_particles.emission_ring_height = 0.04
	splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	splash_particles.spread = 48.0
	splash_particles.gravity = Vector3(0.0, -9.8, 0.0)
	splash_particles.initial_velocity_min = 1.4
	splash_particles.initial_velocity_max = 2.4
	splash_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(splash_particles)

	_splash_sfx = AudioStreamPlayer3D.new()
	_splash_sfx.name = "PuddleSplashSFX"
	_splash_sfx.bus = &"SFX"
	_splash_sfx.stream = ProceduralAudioBank.get_puddle_splash_randomizer()
	_splash_sfx.volume_db = -12.0
	_splash_sfx.unit_size = 5.0
	_splash_sfx.max_distance = 16.0
	add_child(_splash_sfx)


func _current_hour() -> float:
	return _lighting.hour if _lighting != null else 12.0


func _is_raining() -> bool:
	return _weather != null and _weather.current_weather == WeatherSystem.WeatherKind.RAIN


func _resolve_viewer_pos() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and is_instance_valid(cam):
			return cam.global_position
	return Vector3.ZERO
