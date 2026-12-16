class_name JuiceUxChecks
extends RefCounted
## Checks automatizados da Issue #20: pop elástico em %VisualRoot (vs save/restore imediato),
## puff sem órfãos, ghost vivo, coleta sem duplicata, micro-gesto no rig, UIAudioBank,
## transições do HUD e costuras de input (V no Viewfinder e Tab durante colocação).


static func check_ui_audio_bank(t: TestRunner) -> void:
	var streams: Dictionary[StringName, AudioStreamWAV] = UIAudioBank.get_all_streams()
	t.check(streams.size() >= 15, "UIAudioBank sintetiza %d SFX procedurais em RAM" % streams.size())
	for key: StringName in streams.keys():
		var wav: AudioStreamWAV = streams[key]
		t.check(wav != null and wav.data.size() > 200, "UIAudioBank '%s' gera AudioStreamWAV válido" % String(key))
		var peak_db: float = _wav_peak_db(wav)
		t.check(
			peak_db <= -6.0,
			"UIAudioBank '%s' respeita pico <= -6 dB (obtido %.2f dB)" % [String(key), peak_db]
		)

	t.check(
		UIAudioBank.get_cooking_done_stream() != UIAudioBank.get_cooking_perfect_stream(),
		"Cozinha possui SFX distintos para prato normal e prato Caprichado ★"
	)
	t.check(
		UIAudioBank.get_cooking_done_stream() != ProceduralAudioBank.get_journal_chime_stream(),
		"SFX de prato normal na cozinha é dedicado (não reutiliza carrilhão do Diário)"
	)

	UIAudioBank.play_ui(t.main, UIAudioBank.get_car_fanfare_stream(), -6.0)
	UIAudioBank.play_sfx(t.main, UIAudioBank.get_tent_pitch_stream(), -6.0)
	if not t.is_headless:
		await t.wait_seconds(0.18)
		var ui_idx: int = AudioServer.get_bus_index(&"UI")
		var ui_peak: float = maxf(
			AudioServer.get_bus_peak_volume_left_db(ui_idx, 0),
			AudioServer.get_bus_peak_volume_right_db(ui_idx, 0)
		)
		t.check(ui_peak <= 0.0, "Barramento UI sem clipping durante playback (%.2f dB)" % ui_peak)
	for bus_node_name: String in ["__UIAudio_UI", "__UIAudio_SFX"]:
		var n: Node = t.main.get_node_or_null(bus_node_name)
		if n != null:
			n.queue_free()


static func run_camp_checks(
	t: TestRunner,
	world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	hud: GameHUD
) -> void:
	await _check_placement_pop_and_restore(t, world, player, camp, hud)
	await _check_avatar_additive_gesture(t, player)
	await _check_forage_pop_and_orphans(t, world, player, hud)
	await _check_input_seams(t, world, player, camp, hud)


static func _check_placement_pop_and_restore(
	t: TestRunner,
	world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	hud: GameHUD
) -> void:
	var lot1: Dictionary = world.layout.camp_lots[0]
	var lpos: Vector2 = lot1["pos"]
	var lyaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lyaw)

	var tent_off: Vector3 = b * Vector3(0.0, 0.0, 0.75)
	var stove_off: Vector3 = b * Vector3(0.0, 0.0, -1.65)
	var chair_off: Vector3 = b * Vector3(-1.65, 0.0, -0.75)
	var tent_xz := Vector2(lpos.x + tent_off.x, lpos.y + tent_off.z)
	var stove_xz := Vector2(lpos.x + stove_off.x, lpos.y + stove_off.z)
	var chair_xz := Vector2(lpos.x + chair_off.x, lpos.y + chair_off.z)

	if not camp.has_any_tent_in_inventory():
		player.inventory.add_item(&"tent", 1)
	if not player.inventory.has_item(&"camp_stove"):
		player.inventory.add_item(&"camp_stove", 1)

	# 1) place_at(..., interactive_juice = true) dispara pop sem atrasar retorno booleano
	var ok_pop: bool = camp.place_at(&"tent", tent_xz, lyaw, true, true)
	t.check(ok_pop, "place_at com flag interativa retorna true sincronamente")
	t.check(
		camp.active_tent != null and not camp.active_tent.visual_root.scale.is_equal_approx(Vector3.ONE),
		"place_at interativo aciona squash/pop imediato no %VisualRoot da barraca"
	)
	await t.wait_seconds(0.38)
	t.check(
		camp.active_tent != null and camp.active_tent.visual_root.scale.is_equal_approx(Vector3.ONE),
		"Pop elástico no %VisualRoot converge exatamente para Vector3.ONE"
	)

	# 2) place_at sem flag (save load) e restore_extra_props mantêm Vector3.ONE imediato
	t.check(camp.place_at(&"camp_stove", stove_xz, lyaw, true, false), "place_at de save (não-interativo) monta fogareiro")
	t.check(
		camp.active_stove != null and camp.active_stove.visual_root.scale.is_equal_approx(Vector3.ONE),
		"place_at não-interativo (load de save) mantém scale = Vector3.ONE imediato"
	)

	camp.restore_extra_props([{"id": "folding_chair", "pos": [chair_xz.x, chair_xz.y], "yaw": lyaw}])
	var chair: CampFoldingChair = camp.get_placed_extra_prop(&"folding_chair") as CampFoldingChair
	t.check(
		chair != null and chair.visual_root.scale.is_equal_approx(Vector3.ONE),
		"restore_extra_props restaura prop com scale = Vector3.ONE imediato (sem pop)"
	)

	camp.clear_extra_props()
	camp.pack_tent()
	camp.pack_stove()
	hud._toast_queue.clear()
	hud._toast_timer = 0.0
	if hud._toast_panel != null:
		hud._toast_panel.visible = false
	hud._toast_hiding = false
	await t.wait_physics_frames(2)

	# 3) Fluxo interativo completo (start_placing -> rotate_placement -> confirm_placing -> puff + foto)
	var cam_off: Vector3 = b * Vector3(1.5, 0.0, -5.6)
	var view_xz := Vector2(lpos.x + cam_off.x, lpos.y + cam_off.z)
	var view_dir := (lpos - view_xz).normalized()
	player.teleport_to(Vector3(view_xz.x, world.height_at(view_xz.x, view_xz.y) + 0.08, view_xz.y), atan2(-view_dir.x, -view_dir.y))
	player.set_view_mode(false, true)

	t.check(camp.start_placing(&"tent"), "start_placing('tent') inicia prévia para foto de juice")
	camp.rotate_placement(deg_to_rad(15.0))
	t.check(absf(camp._ghost_tilt_roll) > 0.001, "Rotação do ghost aplica micro-inclinação visual")
	camp.update_ghost_at(tent_xz, lyaw)
	t.check(camp._ghost_mesh != null and camp._ghost_mesh.visible, "Ghost ativo antes de confirmar")
	t.check(camp.confirm_placing(), "confirm_placing() confirma montagem interativa")
	t.check(camp._ghost_mesh != null and not camp._ghost_mesh.visible, "confirm_placing() oculta ghost")
	await t.wait_seconds(0.06)
	await t.take_shot("camp_11_placement_juice")
	await t.wait_seconds(0.35)
	t.check(
		camp.active_tent != null and camp.active_tent.visual_root.scale.is_equal_approx(Vector3.ONE),
		"confirm_placing() converge %VisualRoot para Vector3.ONE após pop"
	)

	# 4) HUD toast + prompt suaves (com foto) e lenha na Fogueira Coletiva
	hud._toast_queue.clear()
	hud._toast_timer = 0.0
	if hud._toast_panel != null:
		hud._toast_panel.visible = false
	hud._toast_hiding = false
	var near_off: Vector3 = b * Vector3(0.0, 0.0, -2.45)
	var near_xz := Vector2(tent_xz.x + near_off.x, tent_xz.y + near_off.z)
	var near_dir := (tent_xz - near_xz).normalized()
	player.teleport_to(Vector3(near_xz.x, world.height_at(near_xz.x, near_xz.y) + 0.08, near_xz.y), atan2(-near_dir.x, -near_dir.y))
	await t.wait_physics_frames(3)
	hud.show_toast("Acampamento montado! Toast e Prompt suaves", 2.8)
	hud.show_toast("Toast enfileirado", 2.0)
	t.check(hud.is_toast_visible() and hud._toast_queue.size() >= 1, "GameHUD preserva visibilidade imediata e fila de toasts")
	await t.wait_seconds(0.18)
	t.check(hud.is_prompt_visible(), "GameHUD exibe prompt de interação suavizado perto da barraca")
	await t.take_shot("camp_12_hud_toast_prompt")

	player.inventory.add_item(&"firewood", 1)
	t.check(camp.add_firewood_to_communal_firepit(), "Lenha na Fogueira Coletiva dispara reforço visual/sonoro")
	camp.pack_tent()
	await t.wait_physics_frames(2)


static func _check_avatar_additive_gesture(t: TestRunner, player: PlayerController) -> void:
	var rig: PlayerAvatarRig = player.avatar_rig
	t.check(rig != null, "PlayerAvatarRig disponível para micro-gesto aditivo")
	if rig == null:
		return

	rig.reset_neutral_pose()
	for _i: int in 7:
		rig.update_on_foot(1.0 / 60.0, 0.0, 0.0, true, false, 0.0, 0.0, true, 0.0)
		rig.idle_fidget.reset()
	var base_torso_x: float = rig.torso_pivot.rotation.x
	var base_arm_z: float = (-rig.right_arm_pivot.basis.y).z

	rig.reset_neutral_pose()
	rig.trigger_action_gesture(&"place")
	t.check(player.current_state == PlayerController.PlayerState.ON_FOOT, "Micro-gesto NÃO troca PlayerState")
	t.check(rig.is_action_gesture_active(), "trigger_action_gesture ativa gesto breve (~0.35 s)")
	for _i: int in 7:
		rig.update_on_foot(1.0 / 60.0, 0.0, 0.0, true, false, 0.0, 0.0, true, 0.0)
		rig.idle_fidget.reset()
	var gest_torso_x: float = rig.torso_pivot.rotation.x
	var gest_arm_z: float = (-rig.right_arm_pivot.basis.y).z
	t.check(
		gest_torso_x < base_torso_x - 0.04 and gest_arm_z < base_arm_z - 0.15,
		"Micro-gesto inclina tronco (%.3f vs %.3f) e estende braço à frente (z=%.3f vs %.3f)" % [
			gest_torso_x, base_torso_x, gest_arm_z, base_arm_z
		]
	)
	for _i: int in 18:
		rig.update_on_foot(1.0 / 60.0, 4.6, 0.0, true, false, 0.0, 0.0, true, 0.0)
	t.check(not rig.is_action_gesture_active(), "Micro-gesto encerra suavemente (~0.35 s) durante caminhada sem travar")
	rig.reset_neutral_pose()


static func _check_forage_pop_and_orphans(
	t: TestRunner, world: ValleyWorld, player: PlayerController, hud: GameHUD
) -> void:
	await t.wait_frames(2)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var fm := ForageManager.new()
	fm.name = "JuiceCheckForage"
	t.main.add_child(fm)
	fm.setup(world, player, null, hud, 1)

	var active: Array[ForageNode] = fm.get_active_nodes()
	t.check(active.size() >= 2, "ForageManager spawna nós para check de pop/coleta (%d)" % active.size())
	var fn1: ForageNode = active[0]
	var item1: StringName = fn1.item_id
	var qty1: int = fn1.quantity
	var inv_before: int = player.inventory.get_count(item1)

	t.check(fm.collect_node(fn1, player), "1ª coleta no ForageNode retorna true")
	t.check(fn1.collected, "ForageNode marca collected = true imediatamente")
	t.check(player.inventory.get_count(item1) == inv_before + qty1, "Coleta credita inventário na hora")
	t.check(not fm.collect_node(fn1, player), "Coleta duplicada direta é bloqueada imediatamente")
	fn1.interact(player)
	t.check(player.inventory.get_count(item1) == inv_before + qty1, "Interact repetido não duplica item no inventário")

	await t.wait_seconds(0.24)
	await t.wait_frames(2)
	t.check(not is_instance_valid(fn1), "ForageNode libera da árvore após animação curta de pop")

	var remaining: Array[ForageNode] = fm.get_active_nodes()
	if not remaining.is_empty():
		var fn2: ForageNode = remaining[0]
		fm.collect_node(fn2, player)
	fm.queue_free()
	await t.wait_frames(4)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	t.check(
		orphans_after == orphans_before,
		"Desmontar ForageManager durante pop de coleta mantém 0 órfãos (antes=%d, depois=%d)" % [
			orphans_before, orphans_after
		]
	)


static func _check_input_seams(
	t: TestRunner,
	world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	hud: GameHUD
) -> void:
	var lighting := WorldLighting.new()
	lighting.paused = true
	t.main.add_child(lighting)
	lighting.setup(world.world_environment, world.sun_light)

	var capture := ClipCapture.new()
	t.main.add_child(capture)
	capture.setup(world, player, camp, lighting, null, null, null)

	var vt_scene: PackedScene = load("res://scenes/ui/vibetube_ui.tscn") as PackedScene
	var vt_ui: VibeTubeUI = vt_scene.instantiate() as VibeTubeUI
	t.main.add_child(vt_ui)
	vt_ui.setup(capture, player, hud, lighting, null, null, camp)

	# 1) Costura V: bloqueado em SITTING_RELAX e FISHING enquanto _camera_overlay_active == true
	var lot1: Dictionary = world.layout.camp_lots[0]
	var lpos: Vector2 = lot1["pos"]
	var lyaw: float = float(lot1["yaw"])
	player.inventory.add_item(&"folding_chair", 1)
	camp.place_at(&"folding_chair", lpos, lyaw, true, false)
	var chair: CampFoldingChair = camp.get_placed_extra_prop(&"folding_chair") as CampFoldingChair
	t.check(chair != null and player.sit_in_relax_spot(chair), "Senta na cadeira para testar costura do V")
	player.set_view_mode(false, true)
	vt_ui.open_viewfinder()
	t.check(player.is_camera_overlay_active() and not player.is_third_person, "Viewfinder força 1ª pessoa em SITTING_RELAX")

	var v_ev := InputEventAction.new()
	v_ev.action = &"toggle_camera"
	v_ev.pressed = true
	player._unhandled_input(v_ev)
	player.toggle_view_mode()
	t.check(not player.is_third_person, "Tecla V / toggle_view_mode bloqueada sob Viewfinder em SITTING_RELAX")
	vt_ui.close_all()
	player.stand_up_from_relax_spot()
	camp.pack_extra_prop(&"folding_chair")

	player.enter_state(PlayerController.PlayerState.FISHING)
	player.set_view_mode(false, true)
	vt_ui.open_viewfinder()
	player._unhandled_input(v_ev)
	player.toggle_view_mode()
	t.check(not player.is_third_person, "Tecla V / toggle_view_mode bloqueada sob Viewfinder em FISHING")
	vt_ui.close_all()
	player.enter_state(PlayerController.PlayerState.ON_FOOT)

	# 2) Costura Tab: não deixa _ghost_mesh ativo atrás do VibeTubeUI
	if not player.inventory.has_item(&"camp_stove"):
		player.inventory.add_item(&"camp_stove", 1)
	t.check(camp.start_placing(&"camp_stove"), "Ativa prévia do fogareiro antes do Tab")
	t.check(camp._ghost_mesh != null and camp._ghost_mesh.visible, "Ghost visível durante prévia")
	var tab_ev := InputEventAction.new()
	tab_ev.action = &"toggle_phone"
	tab_ev.pressed = true
	vt_ui._unhandled_input(tab_ev)
	t.check(
		not vt_ui.is_studio_open(),
		"Pressionar Tab durante colocação NÃO abre celular sobre o ghost"
	)
	vt_ui.open_studio()
	t.check(
		camp.placing_kind.is_empty() and not camp._ghost_mesh.visible,
		"Abrir estúdio diretamente cancela colocação evitando ghost atrás do VibeTubeUI"
	)
	vt_ui.close_all()
	camp.cancel_placing()

	vt_ui.queue_free()
	capture.queue_free()
	lighting.queue_free()
	await t.wait_frames(2)


static func _wav_peak_db(wav: AudioStreamWAV) -> float:
	if wav == null or wav.data.is_empty():
		return -200.0
	var max_abs: float = 0.00001
	var count: int = wav.data.size() / 2
	for i: int in count:
		var lo: int = wav.data[i * 2]
		var hi: int = wav.data[i * 2 + 1]
		var val: int = lo | (hi << 8)
		if val >= 32768:
			val -= 65536
		max_abs = maxf(max_abs, absf(float(val) / 32768.0))
	return linear_to_db(max_abs)
