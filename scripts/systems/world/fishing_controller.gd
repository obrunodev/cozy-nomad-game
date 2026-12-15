class_name FishingController
extends Node3D
## Orquestra a pesca relaxante no Poço da Nascente e Prainha do Riacho:
## prompt contextual, vara 3D (1ª/3ª pessoa), boia na água, linha ImmediateMesh, áudio e integrações.

signal fish_caught(catch_info: Dictionary, is_new_species: bool, catch_and_release: bool)

enum Phase {
	INACTIVE = 0,
	CASTING = 1,
	WAITING = 2,
	BITE_REELING = 3,
	IDLE_SHORE = 4,
}

const CAST_DURATION: float = 0.55
const REEL_TICK_INTERVAL: float = 0.16

var system: FishingSystem = FishingSystem.new()
var phase: Phase = Phase.INACTIVE

var rod_node: Node3D = null
var rod_mesh_instance: MeshInstance3D = null
var bobber_node: Node3D = null
var line_mesh_instance: MeshInstance3D = null
var ripple_mesh_instance: MeshInstance3D = null

var _world: ValleyWorld = null
var _player: PlayerController = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _journal: NomadJournal = null
var _clip_capture: ClipCapture = null
var _fishing_hud: FishingHUD = null
var _hud: GameHUD = null

var _spot_id: StringName = FishingSystem.SPOT_SPRING_POND
var _spot_name: String = "Poço da Nascente"
var _bobber_target_pos: Vector3 = Vector3.ZERO
var _cast_start_pos: Vector3 = Vector3.ZERO
var _cast_start_yaw: float = 0.0
var _target_yaw: float = 0.0
var _phase_timer: float = 0.0
var _wait_duration: float = 4.0
var _anim_time: float = 0.0
var _ripple_life: float = 0.0
var _reel_sfx_cd: float = 0.0
var _last_pulling: bool = false
var _cached_cast_info: Dictionary = {"valid": false}
var _line_imm: ImmediateMesh = null
var _ripple_mat: StandardMaterial3D = null

var _cast_sfx: AudioStreamPlayer3D = null
var _water_sfx: AudioStreamPlayer3D = null
var _reel_sfx: AudioStreamPlayer = null
var _catch_sfx: AudioStreamPlayer = null


func _ready() -> void:
	add_to_group(&"interactables")
	_build_visuals()
	_build_audio()
	_set_gear_visible(false, false)


func setup(
	world: ValleyWorld,
	player: PlayerController,
	lighting: WorldLighting,
	weather: WeatherSystem,
	journal: NomadJournal,
	clip_capture: ClipCapture,
	fishing_hud: FishingHUD,
	hud: GameHUD = null
) -> void:
	_world = world
	_player = player
	_lighting = lighting
	_weather = weather
	_journal = journal
	_clip_capture = clip_capture
	_fishing_hud = fishing_hud
	_hud = hud


func get_interaction_position() -> Vector3:
	if _player == null or not is_instance_valid(_player):
		return global_position
	var info: Dictionary = _refresh_cast_preview()
	if bool(info.get("valid", false)):
		var bp: Vector3 = info["bobber_pos"] as Vector3
		var to_water: Vector3 = bp - _player.global_position
		to_water.y = 0.0
		if to_water.length_squared() > 0.001:
			return _player.global_position + to_water.normalized() * 1.35 + Vector3(0.0, 0.72, 0.0)
	return _player.global_position + Vector3(0.0, 0.72, 0.0)


func get_interaction_prompt() -> String:
	var sname: String = String(_cached_cast_info.get("spot_name", "Água"))
	return "[E] Pescar aqui — %s" % sname


func can_interact(actor: Node) -> bool:
	if phase != Phase.INACTIVE or _player == null or actor != _player:
		return false
	if _player.current_state != PlayerController.PlayerState.ON_FOOT or _player.has_open_ui_menu():
		return false
	if not _player.inventory.has_item(FishingSystem.ROD_ITEM_ID):
		return false
	return bool(_refresh_cast_preview().get("valid", false))


func interact(_actor: Node) -> void:
	start_fishing()


func start_fishing() -> bool:
	if phase != Phase.INACTIVE or _player == null or _world == null:
		return false
	if _player.current_state != PlayerController.PlayerState.ON_FOOT or _player.has_open_ui_menu():
		return false
	if not _player.inventory.has_item(FishingSystem.ROD_ITEM_ID):
		return false
	return _try_cast_from_current_position(true)


func recast_from_shore() -> bool:
	if phase != Phase.IDLE_SHORE or _player == null or _world == null:
		return false
	return _try_cast_from_current_position(false)


func _try_cast_from_current_position(enter_state_now: bool) -> bool:
	var info: Dictionary = _refresh_cast_preview()
	if not bool(info.get("valid", false)):
		return false

	_spot_id = info["spot_id"] as StringName
	_spot_name = String(info["spot_name"])
	_bobber_target_pos = info["bobber_pos"] as Vector3
	_target_yaw = float(info["target_yaw"])
	_cast_start_yaw = _player.get_aim_yaw()
	if enter_state_now:
		_player.active_fishing = self
		_player.enter_state(PlayerController.PlayerState.FISHING)
		_player.align_facing_yaw(_target_yaw if _is_headless_or_instant_turn() else _cast_start_yaw, true)
	_begin_cast_phase()
	return true


func cancel_fishing() -> void:
	if phase == Phase.INACTIVE:
		return
	phase = Phase.INACTIVE
	_last_pulling = false
	system.reset_reel()
	_set_gear_visible(false, false)
	if _fishing_hud != null:
		_fishing_hud.update_fishing_state(false, "", &"inactive")
	if _player != null and is_instance_valid(_player) and _player.current_state == PlayerController.PlayerState.FISHING:
		_player.enter_state(PlayerController.PlayerState.ON_FOOT)


func get_avatar_rod_lift() -> float:
	match phase:
		Phase.CASTING:
			var t: float = clampf(_phase_timer / CAST_DURATION, 0.0, 1.0)
			return lerpf(0.85, -0.10, clampf((t - 0.15) / 0.55, 0.0, 1.0)) if t >= 0.15 else lerpf(0.20, 0.85, t / 0.15)
		Phase.WAITING, Phase.IDLE_SHORE:
			return 0.08 + sin(_anim_time * 1.6) * 0.025
		Phase.BITE_REELING:
			var wobble: float = sin(_anim_time * 15.0) * (0.045 if _last_pulling else 0.015)
			return 0.28 + system.reel_tension * 0.42 + wobble
		_:
			return 0.0


func _process(delta: float) -> void:
	if phase == Phase.INACTIVE:
		return
	step_fishing(delta, -1)


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.INACTIVE or _player == null or _player.current_state != PlayerController.PlayerState.FISHING:
		return
	if _player.has_open_ui_menu() or _player._camera_overlay_active:
		return
	if event.is_action_pressed(&"interact"):
		if phase == Phase.IDLE_SHORE:
			recast_from_shore()
		else:
			cancel_fishing()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"jump") and phase == Phase.IDLE_SHORE:
		recast_from_shore()
		get_viewport().set_input_as_handled()


## Avança um passo da lógica e visual da pesca (forced_pulling: -1=input real, 0=solto, 1=puxando).
func step_fishing(delta: float, forced_pulling: int = -1) -> void:
	if phase == Phase.INACTIVE or _player == null or not is_instance_valid(_player):
		return
	if _player.current_state != PlayerController.PlayerState.FISHING:
		cancel_fishing()
		return

	_anim_time += delta
	_reel_sfx_cd = maxf(0.0, _reel_sfx_cd - delta)
	_step_ripple(delta)

	var pulling: bool = _resolve_pulling(forced_pulling)
	_last_pulling = pulling

	match phase:
		Phase.CASTING:
			_phase_timer += delta
			var turn_t: float = clampf(_phase_timer / 0.22, 0.0, 1.0)
			var cur_yaw: float = wrapf(lerp_angle(_cast_start_yaw, _target_yaw, turn_t), -PI, PI)
			_player.align_facing_yaw(cur_yaw, false)
			_update_rod_visual()
			var t_arc: float = clampf(_phase_timer / CAST_DURATION, 0.0, 1.0)
			var arc_pos: Vector3 = _cast_start_pos.lerp(_bobber_target_pos, t_arc)
			arc_pos.y += sin(t_arc * PI) * 1.15
			bobber_node.global_position = arc_pos
			bobber_node.visible = true
			if _phase_timer >= CAST_DURATION:
				_on_bobber_landed()
		Phase.WAITING:
			_update_rod_visual()
			var bob_y: float = ValleyLayout.WATER_Y + sin(_anim_time * 3.1) * 0.024
			bobber_node.global_position = Vector3(_bobber_target_pos.x, bob_y, _bobber_target_pos.z)
			bobber_node.rotation = Vector3(sin(_anim_time * 2.2) * 0.06, 0.0, cos(_anim_time * 1.9) * 0.05)
			_phase_timer -= delta
			if int(floorf(_phase_timer * 0.5)) != int(floorf((_phase_timer + delta) * 0.5)) and _ripple_life <= 0.0:
				_trigger_ripple(_bobber_target_pos, 0.55)
			if _phase_timer <= 0.0:
				_trigger_fish_bite()
		Phase.BITE_REELING:
			_update_rod_visual()
			var dip: float = 0.11 + (0.06 if pulling else 0.02) + sin(_anim_time * 16.0) * 0.025
			var jitter_x: float = sin(_anim_time * 19.0) * 0.08
			var jitter_z: float = cos(_anim_time * 15.0) * 0.08
			bobber_node.global_position = Vector3(_bobber_target_pos.x + jitter_x, ValleyLayout.WATER_Y - dip, _bobber_target_pos.z + jitter_z)
			bobber_node.rotation = Vector3(0.28 if pulling else 0.18, 0.0, jitter_x * 1.5)
			if pulling and _reel_sfx_cd <= 0.0:
				_reel_sfx_cd = REEL_TICK_INTERVAL
				_play_ui_sfx(_reel_sfx)
			var snap: Dictionary = system.step_reel(delta, pulling)
			var st: StringName = snap["state"] as StringName
			if st == &"caught":
				_complete_catch()
			elif st == &"escaped":
				phase = Phase.IDLE_SHORE
				_set_gear_visible(true, false)
				system.reset_reel()
				if _hud != null:
					_hud.show_toast("O peixe escapou — aperte [E] para arremessar de novo!", 2.8)
		Phase.IDLE_SHORE:
			_update_rod_visual()

	_rebuild_line_mesh(pulling and phase == Phase.BITE_REELING)
	_sync_hud()


## Dispara mordida imediatamente (útil para testes determinísticos sem esperar 3–9 s reais).
func force_bite_now(forced_catch: Dictionary = {}) -> Dictionary:
	var hour_val: float = _lighting.hour if _lighting != null else 12.0
	var weather_id: StringName = _weather.get_weather_id() if _weather != null else &"clear"
	var catch_info: Dictionary = (
		forced_catch.duplicate(true)
		if not forced_catch.is_empty()
		else system.roll_catch(_spot_id, hour_val, weather_id)
	)
	_begin_bite_with_catch(catch_info)
	return catch_info


func _begin_cast_phase() -> void:
	phase = Phase.CASTING
	_phase_timer = 0.0
	_last_pulling = false
	system.reset_reel()
	_set_gear_visible(true, true)
	if _player != null:
		PlayerSeatHelper.step_fishing(_player, 0.016)
	_update_rod_visual()
	_cast_start_pos = rod_node.to_global(FishingMeshes.ROD_TIP_LOCAL)
	bobber_node.global_position = _cast_start_pos
	_play_3d_sfx(_cast_sfx, rod_node.global_position, FishingAudioBank.get_cast_whoosh_stream(), -6.0)
	_sync_hud()


func _on_bobber_landed() -> void:
	bobber_node.global_position = _bobber_target_pos
	_wait_duration = system.roll_bite_wait_seconds()
	_phase_timer = _wait_duration
	phase = Phase.WAITING
	_play_3d_sfx(_water_sfx, _bobber_target_pos, FishingAudioBank.get_plop_randomizer(), -4.0)
	_trigger_ripple(_bobber_target_pos, 0.95)


func _trigger_fish_bite() -> void:
	var hour_val: float = _lighting.hour if _lighting != null else 12.0
	var weather_id: StringName = _weather.get_weather_id() if _weather != null else &"clear"
	_begin_bite_with_catch(system.roll_catch(_spot_id, hour_val, weather_id))


func _begin_bite_with_catch(catch_info: Dictionary) -> void:
	phase = Phase.BITE_REELING
	system.start_reel(catch_info)
	_play_3d_sfx(_water_sfx, _bobber_target_pos, FishingAudioBank.get_bite_splash_randomizer(), -2.5)
	_trigger_ripple(_bobber_target_pos, 1.35)
	if _hud != null:
		_hud.show_toast("🐟 Mordeu! Segure/solte [Espaço / Clique]!", 2.4)
	_sync_hud()


func _complete_catch() -> void:
	var info: Dictionary = system.active_catch.duplicate(true)
	var fish_id: StringName = info.get("fish_id", FishingSystem.FISH_LAMBARI) as StringName
	var fish_name: String = String(info.get("display_name", "Peixe"))
	var size_cm: float = float(info.get("size_cm", 14.0))
	var is_rare: bool = bool(info.get("is_rare", false))

	var is_new_species: bool = false
	if _journal != null:
		is_new_species = _journal.record_fish_caught(fish_id, size_cm)
		if is_new_species:
			Events.journal_entry_unlocked.emit(&"fish", fish_id, fish_name)

	if _clip_capture != null:
		_clip_capture.mark_fishing_catch_window(fish_id, fish_name, is_rare, ClipCapture.FISHING_CATCH_WINDOW_SEC)

	var catch_and_release: bool = false
	if _player != null:
		if _player.inventory.free_units() >= 1:
			_player.inventory.add_item(fish_id, 1)
		else:
			catch_and_release = true
			_player.needs.apply_meal(0.0, FishingSystem.CATCH_RELEASE_COMFORT_BONUS, 0.0)

	phase = Phase.IDLE_SHORE
	_set_gear_visible(true, false)
	system.reset_reel()
	_play_ui_sfx(_catch_sfx)
	if _fishing_hud != null:
		_fishing_hud.show_catch_card(info, is_new_species, catch_and_release)
	fish_caught.emit(info, is_new_species, catch_and_release)
	_sync_hud()


func _update_rod_visual() -> void:
	if rod_node == null or _player == null:
		return
	var lift: float = get_avatar_rod_lift()
	if _player.is_third_person and _player.avatar_rig != null:
		var hand_xf: Transform3D = _player.avatar_rig.get_right_hand_world_transform()
		var to_bob: Vector3 = _bobber_target_pos - hand_xf.origin
		to_bob.y = 0.0
		if to_bob.length_squared() < 0.001:
			to_bob = _player.get_aim_forward()
		var fwd_flat: Vector3 = to_bob.normalized()
		var side_x: Vector3 = fwd_flat.cross(Vector3.UP).normalized()
		var pitch_rad: float = deg_to_rad(26.0 + lift * 26.0)
		var rod_fwd: Vector3 = (fwd_flat * cos(pitch_rad) + Vector3.UP * sin(pitch_rad)).normalized()
		var rod_right: Vector3 = side_x
		var rod_up: Vector3 = rod_right.cross(rod_fwd).normalized()
		rod_node.global_transform = Transform3D(Basis(rod_right, rod_up, -rod_fwd), hand_xf.origin)
	elif _player.camera != null:
		var cam_xf: Transform3D = _player.camera.global_transform
		var grip_world: Vector3 = cam_xf * Vector3(0.32, -0.32, -0.32)
		var cam_fwd: Vector3 = (-cam_xf.basis.z).normalized()
		var cam_right: Vector3 = cam_xf.basis.x.normalized()
		var pitch_up: float = deg_to_rad(14.0 + lift * 22.0)
		var rod_fwd: Vector3 = (cam_fwd * cos(pitch_up) - cam_right * 0.14 + Vector3.UP * sin(pitch_up)).normalized()
		var rod_up: Vector3 = cam_right.cross(rod_fwd).normalized()
		rod_node.global_transform = Transform3D(Basis(cam_right, rod_up, -rod_fwd), grip_world)


func _rebuild_line_mesh(taut: bool) -> void:
	if _line_imm == null or line_mesh_instance == null:
		return
	var show_line: bool = phase == Phase.CASTING or phase == Phase.WAITING or phase == Phase.BITE_REELING
	line_mesh_instance.visible = show_line
	if not show_line:
		return

	var p0: Vector3 = rod_node.to_global(FishingMeshes.ROD_TIP_LOCAL)
	var p1: Vector3 = bobber_node.global_position + FishingMeshes.BOBBER_LINE_LOCAL
	var sag: float = 0.03 if taut else (0.14 if phase == Phase.WAITING else 0.08)
	var cam_pos: Vector3 = _player.camera.global_position if (_player != null and _player.camera != null) else (p0 + Vector3(0.0, 1.5, 2.0))
	var segs: int = 6
	var half_w: float = 0.0045

	_line_imm.clear_surfaces()
	_line_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in segs:
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var a: Vector3 = p0.lerp(p1, t0) - Vector3(0.0, sin(t0 * PI) * sag, 0.0)
		var b: Vector3 = p0.lerp(p1, t1) - Vector3(0.0, sin(t1 * PI) * sag, 0.0)
		var dir: Vector3 = (b - a)
		var view: Vector3 = cam_pos - (a + b) * 0.5
		var side: Vector3 = dir.cross(view)
		if side.length_squared() < 0.000001:
			side = Vector3.RIGHT
		side = side.normalized() * half_w
		_line_imm.surface_add_vertex(a - side)
		_line_imm.surface_add_vertex(b - side)
		_line_imm.surface_add_vertex(b + side)
		_line_imm.surface_add_vertex(a - side)
		_line_imm.surface_add_vertex(b + side)
		_line_imm.surface_add_vertex(a + side)
	_line_imm.surface_end()


func _trigger_ripple(pos: Vector3, dur: float) -> void:
	if ripple_mesh_instance == null:
		return
	ripple_mesh_instance.global_position = Vector3(pos.x, ValleyLayout.WATER_Y + 0.025, pos.z)
	ripple_mesh_instance.scale = Vector3(0.25, 1.0, 0.25)
	ripple_mesh_instance.visible = true
	_ripple_life = dur


func _step_ripple(delta: float) -> void:
	if _ripple_life <= 0.0 or ripple_mesh_instance == null:
		return
	_ripple_life = maxf(0.0, _ripple_life - delta)
	if _ripple_life <= 0.0:
		ripple_mesh_instance.visible = false
		return
	var prog: float = 1.0 - clampf(_ripple_life / 1.1, 0.0, 1.0)
	var sc: float = lerpf(0.25, 1.85, prog)
	ripple_mesh_instance.scale = Vector3(sc, 1.0, sc)
	if _ripple_mat != null:
		_ripple_mat.albedo_color = Color(0.92, 0.97, 1.0, (1.0 - prog) * 0.65)


func _sync_hud() -> void:
	if _fishing_hud == null:
		return
	var key: StringName = &"idle_shore"
	match phase:
		Phase.INACTIVE:
			key = &"inactive"
		Phase.CASTING:
			key = &"casting"
		Phase.WAITING:
			key = &"waiting"
		Phase.BITE_REELING:
			key = &"reeling"
	_fishing_hud.update_fishing_state(phase != Phase.INACTIVE, _spot_name, key, system.get_reel_snapshot())


func _resolve_pulling(forced_pulling: int) -> bool:
	if forced_pulling == 1:
		return true
	if forced_pulling == 0:
		return false
	if phase != Phase.BITE_REELING or _player == null or _player.has_open_ui_menu() or _player._camera_overlay_active:
		return false
	var key_pull: bool = Input.is_action_pressed(&"jump")
	var mouse_pull: bool = DisplayServer.get_name() != "headless" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	return key_pull or mouse_pull


func _refresh_cast_preview() -> Dictionary:
	if _player == null or _world == null:
		_cached_cast_info = {"valid": false}
		return _cached_cast_info
	_cached_cast_info = FishingSystem.find_fishing_cast_point(
		_world.layout, _world.get_surface_mask(), _player.global_position, _player.get_aim_forward()
	)
	return _cached_cast_info


func _set_gear_visible(rod_on: bool, bobber_on: bool) -> void:
	if rod_node != null:
		rod_node.visible = rod_on
	if bobber_node != null:
		bobber_node.visible = bobber_on
	if line_mesh_instance != null:
		line_mesh_instance.visible = bobber_on
	if ripple_mesh_instance != null and not bobber_on:
		ripple_mesh_instance.visible = false


func _is_headless_or_instant_turn() -> bool:
	return DisplayServer.get_name() == "headless"


func _play_3d_sfx(player_3d: AudioStreamPlayer3D, pos: Vector3, stream: AudioStream, vol_db: float) -> void:
	if player_3d == null or stream == null or DisplayServer.get_name() == "headless":
		return
	player_3d.global_position = pos
	player_3d.stream = stream
	player_3d.volume_db = vol_db
	player_3d.play()


func _play_ui_sfx(player_node: AudioStreamPlayer) -> void:
	if player_node != null and DisplayServer.get_name() != "headless":
		player_node.play()


func _build_visuals() -> void:
	var vis: Dictionary = FishingMeshes.build_fishing_visual_nodes(self)
	rod_node = vis["rod_node"] as Node3D
	rod_mesh_instance = vis["rod_mesh_instance"] as MeshInstance3D
	bobber_node = vis["bobber_node"] as Node3D
	line_mesh_instance = vis["line_mesh_instance"] as MeshInstance3D
	_line_imm = vis["line_imm"] as ImmediateMesh
	ripple_mesh_instance = vis["ripple_mesh_instance"] as MeshInstance3D
	_ripple_mat = vis["ripple_mat"] as StandardMaterial3D


func _build_audio() -> void:
	_cast_sfx = _make_sfx_3d("FishingCastSFX", 5.0, 18.0)
	_water_sfx = _make_sfx_3d("FishingWaterSFX", 7.0, 26.0)
	_reel_sfx = _make_sfx_ui("FishingReelSFX", &"SFX", FishingAudioBank.get_reel_click_randomizer(), -9.0)
	_catch_sfx = _make_sfx_ui("FishingCatchSFX", &"UI", ProceduralAudioBank.get_journal_chime_stream(), -5.0)


func _make_sfx_3d(node_name: String, unit_sz: float, max_d: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"SFX"
	p.unit_size = unit_sz
	p.max_distance = max_d
	add_child(p)
	return p


func _make_sfx_ui(node_name: String, bus_name: StringName, stream: AudioStream, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	return p
