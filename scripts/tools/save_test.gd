extends TestRunner
## Valida gravação atômica (.tmp -> .bak -> troca), recuperação de corrupção, migração e isolamento por PID.


func run() -> void:
	_test_atomic_save_and_backup()
	_test_corruption_recovery_from_backup()
	_test_defensive_read_and_migration()
	_test_journal_and_forecast_persistence_and_legacy_compat()
	_test_isolated_game_settings()
	finish()


func _test_atomic_save_and_backup() -> void:
	var save_path: String = temp_user_path("test_save_atomic", "json")
	check(
		save_path != SaveSystem.DEFAULT_SAVE_PATH,
		"Caminho de teste deve ser isolado do save real do jogador"
	)

	var state_v1: Dictionary[String, Variant] = SaveSystem.create_default_state()
	state_v1["day"] = 3
	state_v1["hour"] = 19.5
	state_v1["money"] = 185
	state_v1["weather"] = "rain"

	var err1: Error = SaveSystem.save_game(state_v1, save_path)
	check(err1 == OK, "Primeira gravação atômica deve retornar OK (err=%d)" % err1)
	check(FileAccess.file_exists(save_path), "Arquivo de save principal deve existir")
	check(not FileAccess.file_exists(save_path + ".tmp"), "Arquivo .tmp não pode sobrar após gravação")

	var loaded_v1: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	check(SaveSystem.last_load_source == &"primary", "Leitura normal deve vir de 'primary'")
	check(int(loaded_v1.get("day", 0)) == 3, "Dia carregado deve ser 3")
	check(int(loaded_v1.get("money", 0)) == 185, "Dinheiro carregado deve ser 185")
	check(String(loaded_v1.get("weather", "")) == "rain", "Clima carregado deve ser 'rain'")
	check_near(float(loaded_v1.get("hour", 0.0)), 19.5, 0.001, "Hora carregada deve ser 19.5")

	var state_v2: Dictionary[String, Variant] = loaded_v1.duplicate(true)
	state_v2["day"] = 5
	state_v2["money"] = 420
	var err2: Error = SaveSystem.save_game(state_v2, save_path)
	check(err2 == OK, "Segunda gravação atômica deve retornar OK (err=%d)" % err2)
	check(FileAccess.file_exists(save_path + ".bak"), "Segunda gravação deve criar backup .bak")
	check(not FileAccess.file_exists(save_path + ".tmp"), "Arquivo .tmp não pode sobrar na 2ª gravação")

	var loaded_v2: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	check(int(loaded_v2.get("day", 0)) == 5, "Save principal deve refletir dia 5")
	check(int(loaded_v2.get("money", 0)) == 420, "Save principal deve refletir dinheiro 420")


func _test_corruption_recovery_from_backup() -> void:
	var save_path: String = temp_user_path("test_save_corrupt", "json")

	var good_state: Dictionary[String, Variant] = SaveSystem.create_default_state()
	good_state["day"] = 4
	good_state["money"] = 310
	check(SaveSystem.save_game(good_state, save_path) == OK, "Gravação 1 para teste de corrupção")

	var newer_state: Dictionary[String, Variant] = good_state.duplicate(true)
	newer_state["day"] = 6
	newer_state["money"] = 500
	check(SaveSystem.save_game(newer_state, save_path) == OK, "Gravação 2 gerando .bak válido")

	# Corrompe propositalmente o arquivo principal para testar quarentena + recuperação do .bak
	var bad_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	check(bad_file != null, "Abertura para simular arquivo corrompido")
	if bad_file != null:
		bad_file.store_string("{ \"version\": 1, \"money\": CORROMPIDO")
		bad_file.close()

	var recovered: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	check(
		SaveSystem.last_load_source == &"backup",
		"Save corrompido deve recuperar via 'backup' (obtido '%s')" % String(SaveSystem.last_load_source)
	)
	check(
		FileAccess.file_exists(save_path + ".corrompido"),
		"Arquivo corrompido deve ser renomeado para .corrompido"
	)
	check(
		int(recovered.get("day", 0)) == 4 and int(recovered.get("money", 0)) == 310,
		"Dados recuperados do .bak devem bater com a gravação íntegra anterior (dia=4, dinheiro=310)"
	)


func _test_defensive_read_and_migration() -> void:
	var save_path: String = temp_user_path("test_save_migrate", "json")
	var raw_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	check(raw_file != null, "Criar JSON legado/malformado para leitura defensiva")
	if raw_file != null:
		raw_file.store_string(
			'{"version": 0, "day": -10, "hour": 99.0, "weather": "vulcao", "money": -50, "needs": {"hunger": "invalido", "energy": 250}}'
		)
		raw_file.close()

	var loaded: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	check(int(loaded.get("version", 0)) == SaveSystem.SCHEMA_VERSION, "Schema legado deve migrar para versão atual")
	check(int(loaded.get("day", 0)) == 1, "Dia negativo deve ser sanitizado para 1")
	check(int(loaded.get("money", -1)) == 0, "Dinheiro negativo deve ser sanitizado para 0")
	check(String(loaded.get("weather", "")) == "clear", "Clima desconhecido deve cair no fallback 'clear'")
	check(float(loaded.get("hour", 0.0)) < 24.0, "Hora acima de 24 deve ser limitada")

	var needs_var: Variant = loaded.get("needs", {})
	var needs: Dictionary = needs_var if needs_var is Dictionary else {}
	check_near(float(needs.get("hunger", -1.0)), 100.0, 0.001, "Fome com tipo inválido deve voltar ao padrão 100")
	check_near(float(needs.get("energy", -1.0)), 100.0, 0.001, "Energia acima de 100 deve ser limitada a 100")


func _test_journal_and_forecast_persistence_and_legacy_compat() -> void:
	var save_path: String = temp_user_path("test_save_journal", "json")
	var j := NomadJournal.new()
	j.discover_spot(&"poco_da_nascente")
	j.record_spot_condition(&"poco_da_nascente", &"clear")
	j.record_spot_condition(&"poco_da_nascente", &"rain")
	j.record_night_sound(&"owl_call")
	j.record_recipe_cooked(&"hot_ramen", true)
	j.record_lot_slept(&"lote_01")
	j.record_night_slept()
	j.record_night_slept()
	j.record_milestone(NomadJournal.PHASE1_GOAL_MILESTONE_ID)

	var state: Dictionary[String, Variant] = SaveSystem.create_default_state()
	state["forecast_seed"] = 987654
	state["journal"] = j.to_dict()
	check(SaveSystem.save_game(state, save_path) == OK, "Gravação com journal e forecast_seed retorna OK")

	var loaded: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	check(int(loaded.get("forecast_seed", 0)) == 987654, "forecast_seed preservado no SaveSystem")
	var raw_j: Variant = loaded.get("journal", {})
	check(raw_j is Dictionary, "Chave journal preservada como Dictionary no SaveSystem")

	var j_restored := NomadJournal.new()
	j_restored.from_dict(raw_j as Dictionary)
	check(j_restored.is_spot_discovered(&"poco_da_nascente"), "Spot descoberto restaurado do save")
	check(
		j_restored.has_spot_condition(&"poco_da_nascente", &"clear")
		and j_restored.has_spot_condition(&"poco_da_nascente", &"rain"),
		"Condições aninhadas do spot restauradas do JSON"
	)
	check(j_restored.night_sounds_heard.has(&"owl_call"), "Som noturno raro restaurado do save")
	check(
		j_restored.recipes_cooked.has(&"hot_ramen") and j_restored.recipes_mastered.has(&"hot_ramen"),
		"Receita cozinhada e caprichada restauradas do save"
	)
	check(j_restored.lots_slept.has(&"lote_01"), "Lote dormido restaurado do save")
	check(j_restored.nights_slept == 2, "Contagem de noites dormidas restaurada do save")
	check(j_restored.milestones.has(NomadJournal.PHASE1_GOAL_MILESTONE_ID), "Selo de meta restaurado do save")

	# Retrocompatibilidade: save antigo (Issue #9/#10) sem 'journal' nem 'forecast_seed'
	var legacy_path: String = temp_user_path("test_save_legacy_v1", "json")
	var legacy_file: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	check(legacy_file != null, "Criar save legado sem journal/forecast_seed")
	if legacy_file != null:
		legacy_file.store_string('{"version": 1, "day": 4, "hour": 14.5, "weather": "cloudy", "money": 150}')
		legacy_file.close()
	var legacy_loaded: Dictionary[String, Variant] = SaveSystem.load_game(legacy_path)
	check(int(legacy_loaded.get("day", 0)) == 4, "Save legado sem journal carrega dia normalmente")
	check(not legacy_loaded.has("journal"), "Save legado sem journal não injeta lixo")
	var j_legacy := NomadJournal.new()
	j_legacy.from_dict(legacy_loaded.get("journal", {}) as Dictionary)
	check_near(j_legacy.completion_ratio(), 0.0, 0.0001, "Journal inicializa zerado ao carregar save legado")


func _test_isolated_game_settings() -> void:
	var cfg_path: String = temp_user_path("test_settings", "cfg")
	var prev_duration: float = GameSettings.day_duration_seconds
	var prev_master: float = GameSettings.master_volume
	var prev_fps: int = GameSettings.max_fps
	var prev_scale: float = GameSettings.render_scale
	var prev_msaa: int = GameSettings.msaa_level
	var prev_shadow: int = GameSettings.shadow_quality
	var prev_fov: float = GameSettings.fov
	var prev_bob: bool = GameSettings.head_bob_enabled

	GameSettings.day_duration_seconds = 2400.0
	GameSettings.master_volume = 0.65
	GameSettings.set_fps_limit(60)
	check(Engine.max_fps == 60, "Limitador de FPS aplica Engine.max_fps = 60")
	GameSettings.set_fps_limit(120)
	check(Engine.max_fps == 120, "Limitador de FPS aplica Engine.max_fps = 120")
	GameSettings.set_fps_limit(30)
	check(Engine.max_fps == 30, "Limitador de FPS aplica Engine.max_fps = 30")
	GameSettings.set_fps_limit(999)
	check(GameSettings.max_fps == 0 and Engine.max_fps == 0, "FPS inválido sanitiza para ilimitado (0)")
	GameSettings.set_fps_limit(60)

	GameSettings.render_scale = 0.85
	GameSettings.msaa_level = 2
	GameSettings.shadow_quality = 2
	GameSettings.fov = 78.0
	GameSettings.head_bob_enabled = false
	var save_err: Error = GameSettings.save_settings(cfg_path)
	check(save_err == OK, "save_settings em arquivo isolado deve retornar OK")

	GameSettings.day_duration_seconds = 1200.0
	GameSettings.master_volume = 0.10
	GameSettings.max_fps = 0
	GameSettings.render_scale = 1.0
	GameSettings.msaa_level = 0
	GameSettings.shadow_quality = 0
	GameSettings.fov = 68.0
	GameSettings.head_bob_enabled = true
	var load_err: Error = GameSettings.load_settings(cfg_path)
	check(load_err == OK, "load_settings em arquivo isolado deve retornar OK")
	check_near(GameSettings.day_duration_seconds, 2400.0, 0.01, "day_duration_seconds deve persistir")
	check_near(GameSettings.master_volume, 0.65, 0.01, "master_volume deve persistir")
	check(GameSettings.max_fps == 60 and Engine.max_fps == 60, "max_fps (60) deve persistir e ser aplicado")
	check_near(GameSettings.render_scale, 0.85, 0.01, "render_scale deve persistir")
	check(GameSettings.msaa_level == 2, "msaa_level deve persistir")
	check(GameSettings.shadow_quality == 2, "shadow_quality deve persistir")
	check_near(GameSettings.fov, 78.0, 0.01, "fov deve persistir")
	check(not GameSettings.head_bob_enabled, "head_bob_enabled deve persistir")

	GameSettings.day_duration_seconds = prev_duration
	GameSettings.master_volume = prev_master
	GameSettings.max_fps = prev_fps
	GameSettings.render_scale = prev_scale
	GameSettings.msaa_level = prev_msaa
	GameSettings.shadow_quality = prev_shadow
	GameSettings.fov = prev_fov
	GameSettings.head_bob_enabled = prev_bob
	GameSettings.apply_all()
