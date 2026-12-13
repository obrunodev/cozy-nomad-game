extends TestRunner
## Validação rápida de bootstrap: engine, Jolt, camadas de física, autoloads, barramentos de áudio e órfãos.


func run() -> void:
	_check_engine_settings()
	_check_physics_layers()
	_check_autoloads()
	_check_audio_buses()
	await _check_scene_lifecycle_orphans()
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
