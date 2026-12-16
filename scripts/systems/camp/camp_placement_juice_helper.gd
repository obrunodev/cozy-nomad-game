class_name CampPlacementJuiceHelper
extends RefCounted
## Centraliza feedback tátil de montagem/recolhimento do acampamento:
## pop elástico em %VisualRoot, puff de poeira/fagulhas one_shot sem órfãos, ghost vivo e SFX por categoria.

const DUST_PARTICLE_COUNT: int = 12
const EMBER_BURST_COUNT: int = 14
const COMMUNAL_FIREPIT_POS: Vector3 = Vector3(-18.5, ValleyLayout.CONVIVENCIA_Y + 0.35, 20.5)

static var _dust_mesh_cache: BoxMesh = null
static var _ember_mesh_cache: BoxMesh = null


static func on_prop_placed(
	host: Node3D,
	kind: StringName,
	prop: Node3D,
	base_pos: Vector3,
	footprint: Vector3,
	player: PlayerController
) -> void:
	play_placement_pop(prop)
	spawn_dust_puff(host, base_pos, footprint)
	play_place_sfx(host, kind)
	if player != null:
		player.play_avatar_gesture(&"place")


static func play_placement_pop(prop: Node3D) -> void:
	if prop == null or not is_instance_valid(prop):
		return
	var vroot: Node3D = prop.get_node_or_null("VisualRoot") as Node3D
	if vroot == null:
		return
	vroot.scale = Vector3(1.16, 0.22, 1.16)
	var tw: Tween = vroot.create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(vroot, ^"scale", Vector3(0.95, 1.07, 0.95), 0.16)
	tw.set_trans(Tween.TRANS_SINE)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(vroot, ^"scale", Vector3.ONE, 0.14)


static func spawn_dust_puff(parent: Node3D, base_pos: Vector3, footprint: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var radius: float = clampf(maxf(footprint.x, footprint.z) * 0.42, 0.40, 1.15)
	var puff := _create_one_shot_particles(
		"PlacementDustPuff",
		_get_dust_mesh(),
		DUST_PARTICLE_COUNT,
		0.45,
		0.92,
		radius,
		Vector3(0.0, 0.42, 0.0),
		160.0,
		1.35,
		2.45,
		Vector3(0.0, -2.6, 0.0)
	)
	puff.damping_min = 3.0
	puff.damping_max = 4.6
	parent.add_child(puff)
	puff.global_position = base_pos + Vector3(0.0, 0.08, 0.0)
	puff.emitting = true


static func on_firewood_added(host: Node3D, firepit_pos: Vector3 = COMMUNAL_FIREPIT_POS) -> void:
	UIAudioBank.play_sfx(host, UIAudioBank.get_firewood_stoke_stream(), -4.5)
	if DisplayServer.get_name() == "headless":
		return
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var burst := _create_one_shot_particles(
		"FirepitWoodSparks",
		_get_ember_mesh(),
		EMBER_BURST_COUNT,
		0.72,
		0.88,
		0.46,
		Vector3(0.0, 1.0, 0.0),
		32.0,
		1.85,
		3.45,
		Vector3(0.0, 0.55, 0.0)
	)
	host.add_child(burst)
	burst.global_position = firepit_pos
	burst.emitting = true


static func play_place_sfx(host: Node, kind: StringName) -> void:
	match kind:
		&"tent":
			UIAudioBank.play_sfx(host, UIAudioBank.get_tent_pitch_stream(), -5.0)
		&"camp_stove":
			UIAudioBank.play_sfx(host, UIAudioBank.get_stove_place_stream(), -5.0)
		_:
			UIAudioBank.play_sfx(host, UIAudioBank.get_prop_place_stream(), -5.0)


static func play_pack_sfx(host: Node) -> void:
	UIAudioBank.play_sfx(host, UIAudioBank.get_pack_zip_stream(), -5.5)


static func update_ghost_fx(
	delta: float,
	hover_phase: float,
	tilt_roll: float,
	mat_ok: StandardMaterial3D,
	mat_bad: StandardMaterial3D
) -> Vector2:
	var next_phase: float = fmod(hover_phase + delta * 3.6, TAU)
	var next_tilt: float = lerpf(tilt_roll, 0.0, 1.0 - exp(-12.0 * delta))
	var pulse: float = 0.5 + 0.5 * sin(next_phase)
	if mat_ok != null:
		mat_ok.albedo_color.a = lerpf(0.45, 0.64, pulse)
		mat_ok.emission_energy_multiplier = lerpf(0.42, 0.68, pulse)
	if mat_bad != null:
		mat_bad.albedo_color.a = lerpf(0.48, 0.68, pulse)
		mat_bad.emission_energy_multiplier = lerpf(0.42, 0.68, pulse)
	return Vector2(next_phase, next_tilt)


static func compute_ghost_hover_y(hover_phase: float) -> float:
	return 0.015 * (0.5 + 0.5 * sin(hover_phase))


static func make_ghost_material(is_ok: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.24, 0.88, 0.42, 0.56) if is_ok else Color(0.94, 0.24, 0.22, 0.58)
	m.emission_enabled = true
	m.emission = Color(0.16, 0.65, 0.28) if is_ok else Color(0.76, 0.16, 0.14)
	m.emission_energy_multiplier = 0.5
	return m


static func ensure_ghost_mesh(
	parent: Node3D, current: MeshInstance3D, kind: StringName, best_tent_tier: int
) -> MeshInstance3D:
	var mesh_inst: MeshInstance3D = current
	if mesh_inst == null:
		mesh_inst = MeshInstance3D.new()
		mesh_inst.name = "PlacementGhost"
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mesh_inst)
	if kind == &"tent":
		mesh_inst.mesh = CampMeshes.get_tent_mesh_for_tier(best_tent_tier)
	elif CampPropCatalog.is_extra_prop(kind):
		mesh_inst.mesh = CampPropCatalog.get_ghost_mesh(kind)
	else:
		mesh_inst.mesh = CampMeshes.get_camp_stove_mesh()
	mesh_inst.visible = true
	return mesh_inst


static func _create_one_shot_particles(
	p_name: String,
	p_mesh: Mesh,
	p_amount: int,
	p_lifetime: float,
	p_explosiveness: float,
	p_radius: float,
	p_dir: Vector3,
	p_spread: float,
	p_vel_min: float,
	p_vel_max: float,
	p_gravity: Vector3
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = p_name
	p.one_shot = true
	p.amount = p_amount
	p.lifetime = p_lifetime
	p.explosiveness = p_explosiveness
	p.mesh = p_mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = p_radius
	p.direction = p_dir
	p.spread = p_spread
	p.gravity = p_gravity
	p.initial_velocity_min = p_vel_min
	p.initial_velocity_max = p_vel_max
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.25
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.finished.connect(p.queue_free, CONNECT_ONE_SHOT)
	var tw: Tween = p.create_tween()
	tw.tween_interval(p_lifetime + 0.25)
	tw.tween_callback(p.queue_free)
	return p


static func _get_dust_mesh() -> BoxMesh:
	if _dust_mesh_cache != null:
		return _dust_mesh_cache
	var m := BoxMesh.new()
	m.size = Vector3(0.11, 0.08, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.86, 0.80, 0.66, 0.74)
	m.material = mat
	_dust_mesh_cache = m
	return _dust_mesh_cache


static func _get_ember_mesh() -> BoxMesh:
	if _ember_mesh_cache != null:
		return _ember_mesh_cache
	var m := BoxMesh.new()
	m.size = Vector3(0.055, 0.055, 0.055)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.74, 0.24)
	mat.disable_fog = true
	m.material = mat
	_ember_mesh_cache = m
	return _ember_mesh_cache
