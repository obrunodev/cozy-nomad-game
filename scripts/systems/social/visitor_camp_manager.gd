class_name VisitorCampManager
extends Node3D
## Orquestra campistas visitantes rotativos, barracas coloridas nos lotes livres,
## rotina em 3 períodos, bancos da Fogueira Coletiva, reação à campainha e o mascote Pipoca.

const PET_HOME_POS: Vector3 = Vector3(-20.2, ValleyLayout.VILLAGE_Y, 53.2)
const PET_HOME_YAW: float = deg_to_rad(-135.0)
const FIREPIT_POS_XZ: Vector2 = Vector2(-18.5, 20.5)

var schedule: VisitorSchedule = VisitorSchedule.new()
var waypoints: VisitorWaypoints = null
var active_visitors: Array[CampVisitorNPC] = []
var visitor_assignments: Array[Dictionary] = []
var visitor_tents: Array[Node3D] = []
var occupied_lot_ids: Array[StringName] = []
var camp_pet: CampPet = null
var pet_home_prop: Node3D = null
var dialogue_ui: SocialDialogueUI = null

var _world: ValleyWorld = null
var _player: PlayerController = null
var _camp: CampManager = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _clip_capture: ClipCapture = null
var _hud: GameHUD = null

var _lantern_mats: Array[StandardMaterial3D] = []
var _chime_sfx: AudioStreamPlayer = null
var _current_day: int = 1
var _current_hour: float = 8.0
var _last_synced_period: int = -1
var _last_synced_hour: float = 8.0
var _sleeping_on_arrival: Dictionary[StringName, bool] = {}


func _exit_tree() -> void:
	if Events.day_started.is_connected(_on_day_started):
		Events.day_started.disconnect(_on_day_started)
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)
	if Events.bike_bell_rung.is_connected(_on_bike_bell_rung):
		Events.bike_bell_rung.disconnect(_on_bike_bell_rung)
	_clear_visitors_and_tents()


func setup(
	world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	lighting: WorldLighting,
	weather: WeatherSystem,
	clip_capture: ClipCapture,
	hud: GameHUD
) -> void:
	_world = world
	_player = player
	_camp = camp
	_lighting = lighting
	_weather = weather
	_clip_capture = clip_capture
	_hud = hud

	if _world != null and _world.layout != null:
		waypoints = VisitorWaypoints.new(_world.layout)
	else:
		waypoints = VisitorWaypoints.new()

	if _camp != null:
		_camp.bind_visitor_manager(self)
	if _clip_capture != null:
		_clip_capture.set_visitor_manager(self)

	_current_day = _lighting.day_count if _lighting != null else 1
	_current_hour = _lighting.hour if _lighting != null else 8.0
	_last_synced_hour = _current_hour

	_build_audio_and_ui()
	_build_pet_and_home()

	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)
	if not Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.connect(_on_time_changed)
	if not Events.bike_bell_rung.is_connected(_on_bike_bell_rung):
		Events.bike_bell_rung.connect(_on_bike_bell_rung)

	rebuild_for_day(_current_day, true)


func is_lot_occupied_by_visitor(lot_id: StringName) -> bool:
	return occupied_lot_ids.has(lot_id)


func get_occupied_lot_ids() -> Array[StringName]:
	var copy_ids: Array[StringName] = []
	for lid: StringName in occupied_lot_ids:
		copy_ids.append(lid)
	return copy_ids


func get_visitors() -> Array[CampVisitorNPC]:
	return active_visitors


func get_visitor(visitor_id: StringName) -> CampVisitorNPC:
	for npc: CampVisitorNPC in active_visitors:
		if is_instance_valid(npc) and npc.visitor_id == visitor_id:
			return npc
	return null


func get_player_blocked_lots() -> Array[StringName]:
	var blocked: Array[StringName] = []
	if _world == null or _world.layout == null or _camp == null:
		return blocked
	for camp_node: Node3D in [_camp.active_tent, _camp.active_stove]:
		if camp_node != null and is_instance_valid(camp_node):
			var p: Vector3 = camp_node.global_position
			var lot: Dictionary = _world.layout.get_camp_lot_at(p.x, p.z, 1.5)
			if not lot.is_empty():
				var lid: StringName = lot["id"] as StringName
				if not blocked.has(lid):
					blocked.append(lid)
	return blocked


func rebuild_for_day(day: int, snap_positions: bool = false) -> void:
	_current_day = maxi(1, day)
	_clear_visitors_and_tents()
	schedule.on_day_changed(_current_day)
	if camp_pet != null and is_instance_valid(camp_pet):
		if not schedule.is_pet_following_on_day(_current_day):
			camp_pet.return_to_cantina(false)

	if _world == null or _world.layout == null:
		return

	var blocked: Array[StringName] = get_player_blocked_lots()
	visitor_assignments = schedule.select_visitors_for_day(_current_day, blocked)
	var daily_req: Dictionary = schedule.get_daily_mini_request(_current_day, visitor_assignments)
	var req_vid: StringName = daily_req.get("visitor_id", &"") as StringName
	var req_done: bool = schedule.is_request_fulfilled(_current_day)
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state if _world.get_world_3d() != null else null

	for assign: Dictionary in visitor_assignments:
		var vid: StringName = assign["visitor_id"] as StringName
		var lid: StringName = assign["lot_id"] as StringName
		var prof: Dictionary = VisitorSchedule.get_profile(vid)
		var lot_dict: Dictionary = _find_lot_dict(lid)
		if prof.is_empty() or lot_dict.is_empty():
			continue

		occupied_lot_ids.append(lid)
		var tent_xf: Dictionary = VisitorWaypoints.compute_lot_tent_transform(lot_dict, _world.terrain, space)
		_spawn_visitor_tent(vid, prof, tent_xf["pos"] as Vector3, float(tent_xf["yaw"]))

		var npc := CampVisitorNPC.new()
		npc.name = "Visitor_" + String(vid)
		add_child(npc)
		npc.setup(prof, assign, String(lot_dict.get("name", String(lid))), _world.terrain, _world.layout)
		npc.has_pending_request = (vid == req_vid) and not req_done
		npc.dialogue_requested.connect(_on_npc_dialogue_requested)
		active_visitors.append(npc)

	_last_synced_period = -1
	sync_to_current_time(snap_positions)


func sync_to_current_time(instant_snap: bool = false) -> void:
	if _world == null or _world.layout == null or waypoints == null:
		return

	var period: VisitorSchedule.Period = VisitorSchedule.get_period_for_hour(_current_hour)
	_refresh_tent_lanterns(_current_hour >= 17.8 or _current_hour <= 6.5)

	var hour_jump: bool = absf(_current_hour - _last_synced_hour) >= 1.25
	var force_snap: bool = instant_snap or hour_jump
	if not force_snap and int(period) == _last_synced_period:
		return

	_last_synced_period = int(period)
	_last_synced_hour = _current_hour
	var fire_benches: Array[RelaxSpot] = _get_communal_fire_benches()

	for npc: CampVisitorNPC in active_visitors:
		if not is_instance_valid(npc):
			continue
		_sleeping_on_arrival[npc.visitor_id] = false
		match period:
			VisitorSchedule.Period.MORNING:
				npc.holding_guitar = false
				npc.is_warming_hands = false
				var target: Vector2 = waypoints.get_morning_target_xz(npc.morning_spot, npc.lot_id, npc.bench_slot, _world.layout)
				var face: Vector2 = _morning_face_target(npc.morning_spot, target)
				if force_snap:
					npc.set_sleeping_in_tent(false)
					npc.snap_to_xz(target, face)
				else:
					npc.set_destination_xz(target, waypoints, face, null)
			VisitorSchedule.Period.AFTERNOON:
				npc.holding_guitar = false
				npc.is_warming_hands = false
				var poi_target: Vector2 = waypoints.get_poi_target_xz(npc.afternoon_poi, npc.bench_slot)
				var poi_face: Vector2 = _poi_face_target(npc.afternoon_poi)
				if force_snap:
					npc.set_sleeping_in_tent(false)
					npc.snap_to_xz(poi_target, poi_face)
				else:
					npc.set_destination_xz(poi_target, waypoints, poi_face, null)
			VisitorSchedule.Period.EVENING_FIREPIT:
				npc.holding_guitar = (npc.visitor_id == &"leo")
				var chosen_bench: RelaxSpot = _pick_reserved_fire_bench(fire_benches, npc.bench_slot, npc)
				if chosen_bench != null:
					npc.is_warming_hands = false
					if force_snap:
						npc.sit_on_bench(chosen_bench)
					else:
						var exit_p: Vector3 = chosen_bench.get_safe_exit_position(_world.get_world_3d())
						npc.set_destination_xz(Vector2(exit_p.x, exit_p.z), waypoints, FIREPIT_POS_XZ, chosen_bench)
				else:
					npc.is_warming_hands = true
					var stand_xz: Vector2 = waypoints.get_firepit_stand_xz(npc.bench_slot)
					if force_snap:
						npc.set_sleeping_in_tent(false)
						npc.snap_to_xz(stand_xz, FIREPIT_POS_XZ)
					else:
						npc.set_destination_xz(stand_xz, waypoints, FIREPIT_POS_XZ, null)
			VisitorSchedule.Period.NIGHT_TENT:
				npc.holding_guitar = false
				npc.is_warming_hands = false
				var lot_xz: Vector2 = waypoints.get_lot_hangout_xz(npc.lot_id, _world.layout)
				if force_snap:
					npc.snap_to_xz(lot_xz, Vector2.ZERO)
					npc.set_sleeping_in_tent(true)
				else:
					_sleeping_on_arrival[npc.visitor_id] = true
					npc.set_destination_xz(lot_xz, waypoints, Vector2.ZERO, null)


func _process(_delta: float) -> void:
	for npc: CampVisitorNPC in active_visitors:
		if not is_instance_valid(npc):
			continue
		if bool(_sleeping_on_arrival.get(npc.visitor_id, false)) and not npc.is_sleeping_in_tent:
			var lot_xz: Vector2 = waypoints.get_lot_hangout_xz(npc.lot_id, _world.layout)
			if Vector2(npc.global_position.x, npc.global_position.z).distance_to(lot_xz) <= 1.1:
				_sleeping_on_arrival[npc.visitor_id] = false
				npc.set_sleeping_in_tent(true)


func pet_camp_mascot() -> bool:
	if camp_pet == null or _player == null:
		return false
	var gained: bool = schedule.pet_mascot(_current_day, _current_hour, _player.needs)
	camp_pet.trigger_happy_reaction(true)
	if _hud != null:
		if gained:
			_hud.show_toast("Pipoca adorou o carinho! (+12 Conforto)", 3.0)
		else:
			_hud.show_toast("Pipoca abanou o rabinho todo feliz!", 2.4)
	if dialogue_ui != null and dialogue_ui.is_open():
		dialogue_ui.open_pet_menu(_build_pet_menu_status())
	return gained


func give_treat_to_mascot() -> StringName:
	if camp_pet == null or _player == null:
		return &""
	var used_id: StringName = schedule.give_pet_treat(_current_day, _player.inventory)
	if used_id.is_empty():
		return &""
	camp_pet.set_following_mode(true)
	camp_pet.trigger_happy_reaction(true)
	if _hud != null:
		_hud.show_toast("Pipoca ganhou um petisco e vai te acompanhar hoje!", 3.4)
	if dialogue_ui != null and dialogue_ui.is_open():
		dialogue_ui.open_pet_menu(_build_pet_menu_status())
	return used_id


func deliver_visitor_request(visitor_id: StringName) -> Dictionary:
	if _player == null:
		return {"ok": false}
	var sim: VibeTubeSimulator = _clip_capture.simulator if _clip_capture != null else null
	var res: Dictionary = schedule.fulfill_daily_request(
		_current_day, visitor_id, visitor_assignments, _player.inventory, _player.needs, sim
	)
	if bool(res.get("ok", false)):
		var npc: CampVisitorNPC = get_visitor(visitor_id)
		if npc != null:
			npc.has_pending_request = false
			npc.show_speech_bubble("Obrigado!!", 3.0)
		if _chime_sfx != null and DisplayServer.get_name() != "headless":
			_chime_sfx.play()
		if _hud != null:
			_hud.show_toast(
				"Pedido entregue! +$ %d e +%d inscritos no VibeTube!" % [
					int(res.get("reward_money", 0)), int(res.get("reward_subs", 0))
				],
				3.8
			)
		if dialogue_ui != null and dialogue_ui.is_open():
			_open_dialogue_for_visitor(npc)
	return res


func to_dict() -> Dictionary[String, Variant]:
	return schedule.to_dict()


func from_dict(data: Dictionary) -> void:
	schedule.from_dict(data)
	_current_day = _lighting.day_count if _lighting != null else _current_day
	_current_hour = _lighting.hour if _lighting != null else _current_hour
	rebuild_for_day(_current_day, true)
	if camp_pet != null and is_instance_valid(camp_pet):
		var should_follow: bool = schedule.is_pet_following_on_day(_current_day)
		if should_follow:
			camp_pet.set_following_mode(true)
			if _player != null:
				camp_pet.global_position = _player.global_position + Vector3(1.6, 0.05, 1.6)
				camp_pet.reset_physics_interpolation()
		else:
			camp_pet.return_to_cantina(false)


func _on_day_started(new_day: int, _event_id: StringName) -> void:
	_current_day = maxi(1, new_day)
	rebuild_for_day(_current_day, true)


func _on_time_changed(day: int, hour: float) -> void:
	var prev_day: int = _current_day
	_current_day = maxi(1, day)
	_current_hour = fposmod(hour, 24.0)
	if _current_day != prev_day:
		rebuild_for_day(_current_day, true)
	else:
		sync_to_current_time(false)


func _on_bike_bell_rung(world_pos: Vector3) -> void:
	for npc: CampVisitorNPC in active_visitors:
		if is_instance_valid(npc):
			npc.react_to_bike_bell(world_pos)
	if camp_pet != null and is_instance_valid(camp_pet):
		if camp_pet.global_position.distance_to(world_pos) <= 12.0:
			camp_pet.trigger_happy_reaction(false)


func _on_npc_dialogue_requested(npc: CampVisitorNPC, _actor: Node) -> void:
	_open_dialogue_for_visitor(npc)


func _open_dialogue_for_visitor(npc: CampVisitorNPC) -> void:
	if npc == null or dialogue_ui == null or _player == null:
		return
	var weather_id: StringName = _weather.get_weather_id() if _weather != null else &"clear"
	var subs: int = _clip_capture.simulator.subscribers if (_clip_capture != null and _clip_capture.simulator != null) else 0
	var payload: Dictionary = schedule.build_dialogue_payload(
		npc.visitor_id, npc.lot_label, _current_day, _current_hour, weather_id, subs, _player.inventory, visitor_assignments
	)
	dialogue_ui.open_visitor_dialogue(payload)


func _on_pet_interaction_requested(_pet: CampPet, _actor: Node) -> void:
	if dialogue_ui != null:
		dialogue_ui.open_pet_menu(_build_pet_menu_status())


func _on_pet_returned_home() -> void:
	schedule.stop_pet_following()
	if _hud != null:
		_hud.show_toast("Pipoca voltou pra Cantina descansar!", 3.2)


func _on_pet_rest_pressed() -> void:
	schedule.stop_pet_following()
	if camp_pet != null:
		camp_pet.return_to_cantina(false)
	if _hud != null:
		_hud.show_toast("Pipoca voltou para a caminha perto da Cantina.", 2.8)
	if dialogue_ui != null and dialogue_ui.is_open():
		dialogue_ui.open_pet_menu(_build_pet_menu_status())


func _build_pet_menu_status() -> Dictionary:
	var tid: StringName = schedule.get_available_treat_id(_player.inventory if _player != null else null)
	var treat_lbl: String = ""
	if tid == &"pet_treat":
		treat_lbl = "Petisco"
	elif tid == &"fish_lambari":
		treat_lbl = "Lambari Prateado"
	elif tid == &"fish_tilapia":
		treat_lbl = "Tilápia do Riacho"
	return {
		"is_following": camp_pet != null and camp_pet.is_following_today,
		"can_pet_comfort": schedule.can_pet_now(_current_day, _current_hour),
		"treat_label": treat_lbl,
	}


func _get_communal_fire_benches() -> Array[RelaxSpot]:
	var benches: Array[RelaxSpot] = []
	if _world == null or _world.village == null:
		return benches
	for rs: RelaxSpot in _world.village.relax_spots:
		if is_instance_valid(rs) and rs.spot_kind == &"fire_bench":
			benches.append(rs)
	return benches


## Escolhe apenas entre os bancos 0..2, garantindo sempre o banco 3 reservado para o jogador!
func _pick_reserved_fire_bench(fire_benches: Array[RelaxSpot], preferred_idx: int, npc: Node) -> RelaxSpot:
	var max_visitor_idx: int = mini(3, fire_benches.size())
	if preferred_idx >= 0 and preferred_idx < max_visitor_idx:
		var pref: RelaxSpot = fire_benches[preferred_idx]
		if pref.occupant == null or pref.occupant == npc:
			return pref
	for i: int in max_visitor_idx:
		var cand: RelaxSpot = fire_benches[i]
		if cand.occupant == null or cand.occupant == npc:
			return cand
	return null


func _spawn_visitor_tent(vid: StringName, prof: Dictionary, pos: Vector3, yaw: float) -> void:
	var tent_root := Node3D.new()
	tent_root.name = "VisitorTent_" + String(vid)
	tent_root.position = pos
	tent_root.rotation = Vector3(0.0, yaw, 0.0)
	add_child(tent_root)

	var mi := MeshInstance3D.new()
	mi.mesh = VisitorMeshes.get_visitor_tent_mesh(
		prof.get("tent_primary", Color(0.5, 0.5, 0.5)) as Color,
		prof.get("tent_trim", Color(0.3, 0.3, 0.3)) as Color
	)
	tent_root.add_child(mi)

	# Lamparina emissiva leve na entrada sem OmniLight3D (orçamento zero de luz extra no --bench!)
	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color(0.98, 0.88, 0.54)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(1.0, 0.78, 0.36)
	lantern_mat.emission_energy_multiplier = 0.0
	lantern_mat.roughness = 0.30
	_lantern_mats.append(lantern_mat)

	var cap_mat: StandardMaterial3D = WorldMaterials.get_solid_material(&"vtent_lamp_cap", Color(0.18, 0.19, 0.21), 0.75)
	var cord := MeshInstance3D.new()
	var cord_box := BoxMesh.new()
	cord_box.size = Vector3(0.025, 0.16, 0.025)
	cord.mesh = cord_box
	cord.material_override = cap_mat
	cord.position = Vector3(0.0, 1.22, -0.96)
	tent_root.add_child(cord)

	var lamp_cap := MeshInstance3D.new()
	var cap_box := BoxMesh.new()
	cap_box.size = Vector3(0.16, 0.04, 0.16)
	lamp_cap.mesh = cap_box
	lamp_cap.material_override = cap_mat
	lamp_cap.position = Vector3(0.0, 1.16, -0.96)
	tent_root.add_child(lamp_cap)

	var lamp := MeshInstance3D.new()
	var lamp_box := BoxMesh.new()
	lamp_box.size = Vector3(0.12, 0.14, 0.12)
	lamp.mesh = lamp_box
	lamp.material_override = lantern_mat
	lamp.position = Vector3(0.0, 1.08, -0.96)
	tent_root.add_child(lamp)

	# Colisor em PhysicsLayers.PROPS_LOW entra automaticamente em PLACEMENT_BLOCKERS do PlacementValidator!
	var body := StaticBody3D.new()
	body.name = "VisitorTentCollider"
	body.collision_layer = PhysicsLayers.PROPS_LOW
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = CampTent.FOOTPRINT_SIZE
	col.shape = shape
	col.position = Vector3(0.0, CampTent.FOOTPRINT_SIZE.y * 0.5, 0.0)
	body.add_child(col)
	tent_root.add_child(body)

	visitor_tents.append(tent_root)


func _refresh_tent_lanterns(lit: bool) -> void:
	var energy: float = 1.9 if lit else 0.0
	for m: StandardMaterial3D in _lantern_mats:
		m.emission_energy_multiplier = energy


func _build_audio_and_ui() -> void:
	_chime_sfx = AudioStreamPlayer.new()
	_chime_sfx.name = "SocialRewardChimeSFX"
	_chime_sfx.bus = &"UI"
	_chime_sfx.stream = SocialAudioBank.get_social_reward_chime()
	_chime_sfx.volume_db = -5.0
	add_child(_chime_sfx)

	dialogue_ui = SocialDialogueUI.new()
	dialogue_ui.name = "SocialDialogueUI"
	add_child(dialogue_ui)
	dialogue_ui.setup(_player)
	dialogue_ui.deliver_request_pressed.connect(deliver_visitor_request)
	dialogue_ui.pet_cuddle_pressed.connect(pet_camp_mascot)
	dialogue_ui.pet_treat_pressed.connect(give_treat_to_mascot)
	dialogue_ui.pet_rest_pressed.connect(_on_pet_rest_pressed)


func _build_pet_and_home() -> void:
	pet_home_prop = Node3D.new()
	pet_home_prop.name = "PetHomeCantina"
	pet_home_prop.position = PET_HOME_POS
	pet_home_prop.rotation = Vector3(0.0, PET_HOME_YAW, 0.0)
	add_child(pet_home_prop)

	var bed_mi := MeshInstance3D.new()
	bed_mi.mesh = VisitorMeshes.get_pet_bed_and_bowl_mesh()
	pet_home_prop.add_child(bed_mi)

	camp_pet = CampPet.new()
	camp_pet.name = "CampPetPipoca"
	add_child(camp_pet)
	camp_pet.setup(
		PET_HOME_POS + Vector3(0.0, 0.08, 0.0),
		PET_HOME_YAW,
		_player,
		_camp,
		_world.layout if _world != null else null,
		_world.terrain if _world != null else null
	)
	camp_pet.pet_interaction_requested.connect(_on_pet_interaction_requested)
	camp_pet.returned_home_to_cantina.connect(_on_pet_returned_home)


func _clear_visitors_and_tents() -> void:
	for npc: CampVisitorNPC in active_visitors:
		if is_instance_valid(npc):
			npc.leave_bench(false)
			if npc.get_parent() != null:
				npc.get_parent().remove_child(npc)
			npc.queue_free()
	active_visitors.clear()
	visitor_assignments.clear()
	occupied_lot_ids.clear()
	_sleeping_on_arrival.clear()
	_lantern_mats.clear()

	for t: Node3D in visitor_tents:
		if is_instance_valid(t):
			if t.get_parent() != null:
				t.get_parent().remove_child(t)
			t.queue_free()
	visitor_tents.clear()


func _find_lot_dict(lot_id: StringName) -> Dictionary:
	if _world == null or _world.layout == null:
		return {}
	for lot: Dictionary in _world.layout.camp_lots:
		if (lot["id"] as StringName) == lot_id:
			return lot
	return {}


func _morning_face_target(spot: StringName, pos_xz: Vector2) -> Vector2:
	if spot == &"cantina":
		return Vector2(-24.0, 58.0)
	if spot == &"redario":
		return Vector2(-35.0, 30.5)
	return pos_xz + Vector2(0.0, -2.0)


func _poi_face_target(poi_id: StringName) -> Vector2:
	match poi_id:
		&"poco_da_nascente":
			return ValleyLayout.LAKE_CENTER
		&"ponte_do_riacho":
			return Vector2(22.0, ValleyLayout.BRIDGE_Z)
		&"prainha_do_riacho":
			return Vector2(30.0, 47.0)
		_:
			return Vector2(20.0, -20.0)
