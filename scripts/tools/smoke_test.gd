extends TestRunner
## Validação rápida de bootstrap: engine, Jolt, camadas de física, autoloads, barramentos de áudio e órfãos.


func run() -> void:
	_check_engine_settings()
	_check_physics_layers()
	_check_autoloads()
	_check_audio_buses()
	await _check_scene_lifecycle_orphans()
	await _check_tactile_activities_session_and_orphans()
	finish()


func _check_engine_settings() -> void:
	var physics_engine: String = String(ProjectSettings.get_setting("physics/3d/physics_engine", ""))
	check(
		physics_engine == "Jolt Physics",
		"Motor de física 3D deve ser 'Jolt Physics' (obtido '%s')" % physics_engine
	)
	var interp: bool = bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false))
	check(interp, "physics/common/physics_interpolation deve estar ativo")

	var face_idx: bool = bool(
		ProjectSettings.get_setting("physics/jolt_physics_3d/queries/enable_ray_cast_face_index", false)
	)
	check(face_idx, "enable_ray_cast_face_index deve estar ativo no Jolt")

	var occ: bool = bool(
		ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false)
	)
	check(occ, "Occlusion culling deve estar ativo")


func _check_physics_layers() -> void:
	var expected: Dictionary[int, String] = PhysicsLayers.expected_physics_layer_names()
	for idx: int in expected.keys():
		var setting_key: String = "layer_names/3d_physics/layer_%d" % idx
		var actual_name: String = String(ProjectSettings.get_setting(setting_key, ""))
		var want_name: String = expected[idx]
		check(
			actual_name == want_name,
			"Camada %d divergente (esperado '%s', obtido '%s')" % [idx, want_name, actual_name]
		)


func _check_autoloads() -> void:
	check(main != null, "Nó Main injetado no TestRunner")
	check(Events != null, "Autoload Events presente")
	check(GameSettings != null, "Autoload GameSettings presente")
	check(SaveSystem != null, "Autoload SaveSystem presente")


func _check_audio_buses() -> void:
	var expected_buses: Array[StringName] = [&"Master", &"SFX", &"Ambience", &"Music", &"UI"]
	for bus_name: StringName in expected_buses:
		var idx: int = AudioServer.get_bus_index(bus_name)
		check(idx >= 0, "Barramento de áudio ausente: %s" % String(bus_name))

	var master_idx: int = AudioServer.get_bus_index(&"Master")
	check(
		master_idx >= 0 and _bus_has_effect_type(master_idx, "AudioEffectLimiter"),
		"Barramento Master precisa de AudioEffectLimiter"
	)

	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	check(
		sfx_idx >= 0 and _bus_has_effect_type(sfx_idx, "AudioEffectLimiter"),
		"Barramento SFX precisa de AudioEffectLimiter"
	)

	var amb_idx: int = AudioServer.get_bus_index(&"Ambience")
	var lp_idx: int = _find_effect_index(amb_idx, "AudioEffectLowPassFilter")
	check(lp_idx >= 0, "Barramento Ambience precisa de AudioEffectLowPassFilter")
	if lp_idx >= 0:
		check(
			not AudioServer.is_bus_effect_enabled(amb_idx, lp_idx),
			"LowPassFilter de Ambience deve iniciar desativado fora de abrigo"
		)
		GameSettings.set_ambience_sheltered(true)
		check(
			AudioServer.is_bus_effect_enabled(amb_idx, lp_idx),
			"set_ambience_sheltered(true) deve ativar o LowPassFilter"
		)
		GameSettings.set_ambience_sheltered(false)
		check(
			not AudioServer.is_bus_effect_enabled(amb_idx, lp_idx),
			"set_ambience_sheltered(false) deve desativar o LowPassFilter"
		)


func _check_scene_lifecycle_orphans() -> void:
	await wait_frames(1)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var probe := Node3D.new()
	probe.name = "SmokeProbe"
	var child := Node3D.new()
	probe.add_child(child)
	main.add_child(probe)
	await wait_frames(1)
	probe.queue_free()
	await wait_frames(2)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(
		orphans_after == orphans_before,
		"Desmontagem limpa deve manter contagem de órfãos (antes=%d, depois=%d)" % [orphans_before, orphans_after]
	)


func _check_tactile_activities_session_and_orphans() -> void:
	await wait_frames(1)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var session := GameSession.new()
	session.name = "SmokeTactileSession"
	main.add_child(session)
	session.build_session(false)
	session.lighting.paused = true
	await wait_physics_frames(2)

	check(session.forage_manager != null, "GameSession instancia ForageManager")
	check(session.job_props != null, "GameSession instancia JobPropsController")

	# 1) Coleta + persistência anti-exploit no mesmo dia + limpeza ao trocar dia
	var nodes_d1: Array[ForageNode] = session.forage_manager.get_active_nodes()
	check(nodes_d1.size() >= 20, "ForageManager spawna nós interativos no Dia 1 (%d)" % nodes_d1.size())
	var first_node: ForageNode = nodes_d1[0]
	var first_id: String = first_node.forage_id
	var first_item: StringName = first_node.item_id
	var inv_before: int = session.player.inventory.get_count(first_item)
	first_node.interact(session.player)
	check(session.player.inventory.get_count(first_item) == inv_before + 1, "Coleta [E] adiciona item à mochila")
	check(session.forage_manager.collected_today.has(first_id), "ForageManager registra collected_today contra exploit")

	var save_path: String = temp_user_path("test_smoke_forage", "json")
	check(session.save_session(save_path) == OK, "Save da sessão com coleta salva OK")
	var loaded: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	session.apply_saved_state(loaded)
	var still_present: bool = false
	for fn: ForageNode in session.forage_manager.get_active_nodes():
		if fn.forage_id == first_id:
			still_present = true
			break
	check(not still_present, "Reload no mesmo dia NÃO respawna item já coletado")

	# Avança para Dia 2 -> limpa collected_today e reabastece sem órfãos
	Events.day_started.emit(2, &"")
	await wait_frames(2)
	check(session.forage_manager.collected_today.is_empty(), "Trocar de dia limpa collected_today")

	# 2) Fluxo completo dos 4 tipos de bico físico real
	var village: VillageManager = session.village_manager
	var player: PlayerController = session.player

	# 2a) PHOTO: Foto do Poço da Nascente exige enquadrar spot real
	check(village.accept_job(&"job_lake_photo"), "Aceita bico PHOTO (Poço da Nascente)")
	player.teleport_to(Vector3(-12.0, session.world.height_at(-12.0, 56.0) + 0.08, 56.0), 0.0)
	session.clip_capture.capture_clip()
	check(village.job_board.active_job != null, "Clipe fora do Poço da Nascente NÃO conclui bico de foto")
	var lake_pos := Vector3(1.5, session.world.height_at(1.5, -51.0) + 0.08, -51.0)
	player.teleport_to(lake_pos, deg_to_rad(-76.0))
	session.clip_capture.capture_clip()
	check(village.job_board.active_job == null, "Clipe enquadrando Poço da Nascente conclui bico PHOTO")

	# 2b) FORAGE: 4 feixes visíveis interativos na Clareira (1/4..4/4)
	check(village.accept_job(&"job_pine_forage"), "Aceita bico FORAGE (Lenha na Mata Funda)")
	var bundles: Array[JobPropNode] = _find_job_props(session.job_props, &"firewood_bundle")
	check(bundles.size() == 4, "Bico FORAGE spawna exatamente 4 feixes visíveis (%d)" % bundles.size())
	for b_idx: int in bundles.size():
		bundles[b_idx].interact(player)
	check(village.job_board.active_job == null, "Coletar 4/4 feixes conclui bico FORAGE")

	# 2c) MAINTENANCE: 3 lampiões apagados na ponte -> acender 3/3 -> luzes ligam só entre 17:30 e 06:30
	check(village.accept_job(&"job_bridge_lanterns"), "Aceita bico MAINTENANCE (Lanternas da Ponte)")
	var lanterns: Array[JobPropNode] = session.job_props.bridge_lanterns
	check(lanterns.size() == 3, "Ponte possui 3 lanternas interativas")
	for l: JobPropNode in lanterns:
		check(not l.is_lit and l.interactable_now, "Lanterna inicia apagada e interativa")
		check(
			l.omni_light != null and not l.omni_light.shadow_enabled and l.omni_light.distance_fade_enabled,
			"OmniLight3D da lanterna respeita orçamento (shadow=false, distance_fade=true)"
		)
		l.interact(player)
	check(village.job_board.active_job == null and village.job_board.are_bridge_lanterns_permanently_lit(), "Acender 3/3 lanternas conclui bico e mantém acesso permanente")

	session.lighting.set_time(2, 12.0)
	await wait_frames(1)
	check(not lanterns[0].omni_light.visible, "Lanternas da ponte ficam desligadas ao meio-dia (12:00)")
	session.lighting.set_time(2, 22.0)
	await wait_frames(1)
	check(lanterns[0].omni_light.visible, "Lanternas da ponte iluminam automaticamente à noite (22:00)")

	# 2d) DELIVERY: caixinha na bike + entrega física na Prainha
	check(village.accept_job(&"job_river_delivery"), "Aceita bico DELIVERY (Suprimentos na Prainha)")
	check(session.bike.is_delivery_cargo_visible(), "Caixa visível aparece na garupa da bike")
	var crates: Array[JobPropNode] = _find_job_props(session.job_props, &"delivery_crate")
	check(crates.size() == 1, "Ponto de entrega físico criado na Prainha")
	crates[0].interact(player)
	check(village.job_board.active_job == null and not session.bike.is_delivery_cargo_visible(), "Entregar no caixote conclui bico DELIVERY e oculta carga na bike")

	# 3) Desmontagem limpa sem nenhum nó órfão!
	session.queue_free()
	await wait_frames(4)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(
		orphans_after == orphans_before,
		"GameSession com ForageManager + JobPropsController encerra com 0 órfãos (antes=%d, depois=%d)" % [
			orphans_before, orphans_after
		]
	)


func _find_job_props(root: Node, kind: StringName) -> Array[JobPropNode]:
	var out: Array[JobPropNode] = []
	if root == null:
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is JobPropNode and (cur as JobPropNode).prop_kind == kind:
			out.append(cur as JobPropNode)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return out


func _bus_has_effect_type(bus_idx: int, class_type: String) -> bool:
	return _find_effect_index(bus_idx, class_type) >= 0


func _find_effect_index(bus_idx: int, class_type: String) -> int:
	if bus_idx < 0:
		return -1
	var count: int = AudioServer.get_bus_effect_count(bus_idx)
	for i: int in count:
		var effect: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if effect != null and effect.get_class() == class_type:
			return i
	return -1
