extends TestRunner
## Valida locomoção a pé, câmera híbrida, bicicleta, 1º Carro Velho (Custom Raycast Vehicle) e playtest ponta a ponta + save (--drive-test).

var _session: GameSession = null


func run() -> void:
	_test_needs_and_inventory_headless()

	_session = GameSession.new()
	_session.name = "DriveTestSession"
	main.add_child(_session)
	_session.build_session(false)
	_session.lighting.paused = true
	_session.weather.auto_cycle = false
	_session.lighting.set_time(1, 12.0)
	_session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)

	await wait_physics_frames(3)
	_session.player.activate_camera()

	await _test_on_foot_and_hybrid_camera()
	await _test_bicycle_mount_bridge_curve_and_climb()
	await _test_hud_1080p_snapshot()
	await _test_end_to_end_purchase_old_car_and_drive()
	await _test_full_session_save_and_reload()

	finish()


func _test_needs_and_inventory_headless() -> void:
	var needs := NeedsSimulator.new()
	for i: int in 50:
		var act: StringName = &"cycling" if (i % 2 == 0) else &"walking"
		needs.step(0.15, act, false, i % 5 == 0, false)
		check(
			not is_nan(needs.hunger) and not is_nan(needs.energy) and not is_nan(needs.comfort),
			"NeedsSimulator sem NaN no passo %d" % i
		)
	check(needs.hunger >= 0.0 and needs.hunger <= 100.0, "Fome dentro de [0, 100]")
	check(needs.energy >= 0.0 and needs.energy <= 100.0, "Energia dentro de [0, 100]")
	check(needs.comfort >= 0.0 and needs.comfort <= 100.0, "Conforto dentro de [0, 100]")

	var prev_hunger: float = needs.hunger
	needs.apply_meal(35.0, 15.0)
	check(needs.hunger > prev_hunger, "Refeição quente recupera fome")

	var prev_energy: float = needs.energy
	needs.apply_sleep(7.0, 1.0)
	check(needs.energy > prev_energy, "Dormir recupera energia")

	var inv := Inventory.new()
	inv.setup_starter_pack()
	check(inv.has_item(&"tent") and inv.has_item(&"camp_stove"), "Mochila inicial contém barraca e fogareiro")
	check(inv.add_item(&"apple", 3), "Adicionar item respeitando capacidade")
	check(inv.remove_item(&"apple", 3) and not inv.has_item(&"apple"), "Remover item zera quantidade")
	check(not inv.add_item(&"heavy_crate", 99), "Mochila rejeita excesso acima da capacidade")


func _test_on_foot_and_hybrid_camera() -> void:
	var world: ValleyWorld = _session.world
	var player: PlayerController = _session.player
	var bike: BicycleController = _session.bike

	var start_pos := Vector3(-186.0, world.height_at(-186.0, 90.0) + 0.05, 90.0)
	player.teleport_to(start_pos, -PI * 0.5)
	bike.global_position = Vector3(-178.5, world.height_at(-178.5, 90.0) + 0.05, 90.0)
	bike.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)
	bike.reset_physics_interpolation()

	await wait_physics_frames(3)
	check(player.current_state == PlayerController.PlayerState.ON_FOOT, "Jogador inicia em ON_FOOT")
	check(not player.is_third_person, "A pé inicia em 1ª pessoa")
	check(
		(player.camera.cull_mask & PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN) == 0,
		"1ª pessoa oculta camada do avatar na câmera (sem clipping)"
	)
	await take_shot("drive_01_foot_fp_720p")

	player.toggle_view_mode()
	await wait_frames(2)
	check(player.is_third_person, "Alternância 1ª -> 3ª pessoa a pé ativa is_third_person")
	check(player.camera_spring.spring_length > 2.0, "SpringArm3D recua em 3ª pessoa")
	check(
		(player.camera.cull_mask & PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN) != 0,
		"3ª pessoa exibe personagem, roupa e mochila nas costas"
	)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(55)
	player.set_simulated_input(true, Vector2.ZERO, false, false)
	await wait_physics_frames(4)

	var walked_dist: float = Vector2(player.global_position.x - start_pos.x, player.global_position.z - start_pos.z).length()
	check(walked_dist >= 3.0, "Caminhada a pé desloca jogador (obtido %.2f m)" % walked_dist)
	await take_shot("drive_02_foot_tp_720p")


func _test_bicycle_mount_bridge_curve_and_climb() -> void:
	var world: ValleyWorld = _session.world
	var player: PlayerController = _session.player
	var bike: BicycleController = _session.bike

	player.teleport_to(bike.global_position + Vector3(-1.4, 0.05, 0.0), -PI * 0.5)
	await wait_physics_frames(3)
	check(player.interaction.current_target == bike, "InteractionComponent detecta bicicleta próxima")
	check(player.interaction.trigger_interaction(player), "Interação com bicicleta dispara")
	check(player.current_state == PlayerController.PlayerState.RIDING_BIKE, "Estado transita para RIDING_BIKE")

	bike.global_position = Vector3(-34.0, ValleyLayout.BRIDGE_DECK_Y + 0.06, ValleyLayout.BRIDGE_Z)
	bike.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)
	bike.forward_speed = 0.0
	bike.reset_physics_interpolation()
	await wait_physics_frames(2)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(180)
	await take_shot("drive_03_bike_tp_720p")
	await wait_physics_frames(150)

	check(bike.global_position.x > 10.0, "Bicicleta avança sobre a ponte (x final=%.1f)" % bike.global_position.x)
	check(bike.global_position.y >= ValleyLayout.BRIDGE_DECK_Y - 0.5, "Bicicleta atravessa ponte sem cair")

	var yaw_before: float = bike.global_rotation.y
	player.set_simulated_input(true, Vector2(1.0, 1.0), false, false)
	await wait_physics_frames(45)
	check(absf(angle_difference(yaw_before, bike.global_rotation.y)) >= deg_to_rad(25.0), "Curva na bicicleta funciona")

	var climb_start := Vector2(248.0, -178.0)
	var climb_dir := (Vector2(315.0, -275.0) - climb_start).normalized()
	var climb_yaw: float = atan2(-climb_dir.x, -climb_dir.y)
	var y0: float = world.height_at(climb_start.x, climb_start.y)
	bike.global_position = Vector3(climb_start.x, y0 + 0.08, climb_start.y)
	bike.global_rotation = Vector3(0.0, climb_yaw, 0.0)
	bike.forward_speed = 3.0
	bike.reset_physics_interpolation()
	await wait_physics_frames(2)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(200)
	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(20)

	check(bike.global_position.y > y0 + 1.2, "Bicicleta vence subida do Mirante (y0=%.2f -> y1=%.2f)" % [y0, bike.global_position.y])

	player.toggle_view_mode()
	check(not player.is_third_person, "Toggle na bicicleta permite visão em 1ª pessoa (guidão)")
	player.dismount_bike()
	await wait_physics_frames(3)
	check(player.current_state == PlayerController.PlayerState.ON_FOOT, "Desmontar retorna para ON_FOOT")


func _test_hud_1080p_snapshot() -> void:
	if is_headless or shots_dir.is_empty():
		return
	_session.player.set_view_mode(true)
	var prev_size: Vector2i = DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait_frames(4)
	await take_shot("drive_04_hud_1080p")
	DisplayServer.window_set_size(prev_size)
	await wait_frames(2)


func _test_end_to_end_purchase_old_car_and_drive() -> void:
	var world: ValleyWorld = _session.world
	var player: PlayerController = _session.player
	var village: VillageManager = _session.village_manager

	# 1) Playtest econômico: bico Tier 0 + vídeos no VibeTube -> comprar o 1º Carro Velho
	check(village.accept_job(&"job_bridge_delivery"), "Aceita bico Tier 0 no início")
	var reward0: int = village.job_board.try_complete_at_position(Vector3(-58.0, 8.2, 82.0), player.needs)
	check(reward0 == 35, "Conclui bico Tier 0 e recebe +$ 35")

	# Simula ganho acumulado no VibeTube e compra do 1º Carro Velho ($ 450)
	_session.clip_capture.simulator.set_seed(90909)
	player.teleport_to(Vector3(84.0, world.height_at(84.0, -206.0) + 0.08, -206.0), 0.0)
	var c1: ClipData = _session.clip_capture.capture_clip()
	_session.ambience.trigger_rare_event_now(&"owl_call", player.global_position + Vector3(0.0, 0.0, 20.0))
	var c2: ClipData = _session.clip_capture.capture_clip()
	var pub: VideoData = _session.clip_capture.simulator.publish_video("Jornada até o 1º Carro", [c1, c2], 1, true, player.needs)
	check(pub != null, "Vídeo publicado no VibeTube no fluxo ponta a ponta")
	for _d: int in 5:
		_session.clip_capture.simulator.process_daily_payout(player.needs)

	if player.needs.money < VillageManager.OLD_CAR_PRICE:
		player.needs.add_money(VillageManager.OLD_CAR_PRICE - player.needs.money + 40)

	check(village.try_buy_old_car(), "Compra do 1º Carro Velho bem-sucedida")
	check(village.old_car_owned and _session.old_car != null, "OldCar instanciado no pátio da oficina")
	check(village.accept_job(&"job_overlook_cargo"), "Bico Tier 1 desbloqueado após comprar o 1º Carro")

	var car: VehicleController = _session.old_car
	var fuel_start: float = car.fuel.fuel_liters

	# 2) Entrar no carro e dirigir em reta sobre a ponte (Custom Raycast Vehicle)
	player.mount_vehicle(car)
	player.set_view_mode(true)
	check(player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE, "Estado entra em DRIVING_VEHICLE")
	car.teleport_vehicle(Vector3(-34.0, ValleyLayout.BRIDGE_DECK_Y + 0.12, ValleyLayout.BRIDGE_Z), -PI * 0.5)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(4)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(150)
	await take_shot("drive_05_old_car_road")
	await wait_physics_frames(110)

	check(car.global_position.x > 12.0, "1º Carro Velho acelera e atravessa a ponte (x=%.1f)" % car.global_position.x)
	check(car.global_position.y >= ValleyLayout.BRIDGE_DECK_Y - 0.6, "1º Carro Velho não atravessa tabuleiro")
	check(car.global_transform.basis.y.y > 0.85, "1º Carro Velho mantém estabilidade sem capotar na ponte")
	check(car.fuel.fuel_liters < fuel_start, "Dirigir consome combustível real (%.3f -> %.3f L)" % [fuel_start, car.fuel.fuel_liters])

	# 3) Curva fechada
	var car_yaw0: float = car.global_rotation.y
	player.set_simulated_input(true, Vector2(1.0, 0.85), false, false)
	await wait_physics_frames(75)
	var car_yaw_d: float = absf(angle_difference(car_yaw0, car.global_rotation.y))
	check(car_yaw_d >= deg_to_rad(20.0), "1º Carro Velho executa curva fechada (delta=%.1f°)" % rad_to_deg(car_yaw_d))
	check(car.global_transform.basis.y.y > 0.85, "1º Carro Velho não capota na curva fechada")

	# 4) Subida ~10% rumo ao Mirante do Pinhal
	var climb_p := Vector2(252.0, -184.0)
	var climb_d := (Vector2(315.0, -275.0) - climb_p).normalized()
	var climb_yaw: float = atan2(-climb_d.x, -climb_d.y)
	var cy0: float = world.height_at(climb_p.x, climb_p.y)
	car.teleport_vehicle(Vector3(climb_p.x, cy0 + 0.16, climb_p.y), climb_yaw)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(4)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(180)
	check(car.global_position.y > cy0 + 1.5, "1º Carro Velho sobe rampa do Mirante (%.2f -> %.2f m)" % [cy0, car.global_position.y])
	check(car.global_transform.basis.y.y > 0.85, "1º Carro Velho estável na subida")

	# 5) Freio de mão em ladeira: 3.0 segundos (180 frames) com deslocamento < 0.05 m!
	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(40)
	player.dismount_vehicle()
	check(car.mode == VehicleController.VehicleMode.PARKED_CAMP and car.freeze, "Ao desmontar, carro ativa PARKED_CAMP (freeze = true)")
	var parked_pos: Vector3 = car.global_position
	await wait_physics_frames(180) # 3 segundos reais de física em ladeira
	var drift: float = car.global_position.distance_to(parked_pos)
	check(drift < 0.05, "Freio de mão em ladeira segura o carro por 3 s (deslocamento=%.4f m)" % drift)

	# 6) Colisão controlada contra guarda-corpo da ponte sem atravessar nem capotar
	player.mount_vehicle(car)
	car.teleport_vehicle(Vector3(6.0, ValleyLayout.BRIDGE_DECK_Y + 0.16, ValleyLayout.BRIDGE_Z), 0.25)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(3)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(75)
	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(10)
	check(
		absf(car.global_position.z - ValleyLayout.BRIDGE_Z) <= ValleyLayout.BRIDGE_WIDTH * 0.5 + 0.6,
		"Colisão contra guarda-corpo não atravessa a ponte (z=%.2f)" % car.global_position.z
	)
	check(car.global_transform.basis.y.y > 0.85, "Colisão frontal não capota o 1º Carro Velho")

	# Foto 6: 1º Carro Velho à noite sob chuva com faróis acesos na estrada!
	_session.lighting.set_time(2, 23.0)
	_session.weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	car.teleport_vehicle(Vector3(-12.0, ValleyLayout.BRIDGE_DECK_Y + 0.14, ValleyLayout.BRIDGE_Z), -PI * 0.5)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	car.set_headlights_enabled(true)
	player.set_view_mode(true)
	await wait_physics_frames(8)
	await take_shot("drive_06_old_car_night_rain")

	# 7) Abastecimento + dormir no banco de trás ouvindo chuva na lataria (LowPassFilter ativo!)
	player.dismount_vehicle()
	car.fuel.fuel_liters = 15.0
	player.needs.add_money(100)
	_session._refuel_old_car()
	check_near(car.fuel.ratio(), 1.0, 0.01, "Abastecimento no Posto Pinhal enche o tanque")

	_session.camp_manager.enter_car_shelter(car, car.inside_anchor)
	check(player.current_state == PlayerController.PlayerState.CAMP_SHELTER, "Dormir no banco do carro ativa CAMP_SHELTER")
	check(GameSettings.is_ambience_sheltered(), "Dentro do carro na chuva ativa LowPassFilter no Ambience")
	player.needs.energy = 30.0
	_session.camp_manager.sleep_until_morning(1.2)
	check(player.needs.energy >= 95.0, "Dormir no carro recupera energia com bônus de conforto")
	_session.camp_manager.exit_shelter()


func _test_full_session_save_and_reload() -> void:
	var save_path: String = temp_user_path("test_e2e_session", "json")
	var expected_money: int = _session.player.needs.money
	var expected_subs: int = _session.clip_capture.simulator.subscribers
	var expected_day: int = _session.lighting.day_count
	var expected_fuel: float = _session.old_car.fuel.fuel_liters

	var err: Error = _session.save_session(save_path)
	check(err == OK, "Save completo da GameSession gravado com sucesso")

	# Recarrega estado salvo alterando valores antes para comprovar restauração real
	_session.player.needs.money = 1
	_session.clip_capture.simulator.subscribers = 0
	_session.old_car.fuel.fuel_liters = 2.0
	_session.lighting.set_time(9, 15.0)

	var loaded: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	_session.apply_saved_state(loaded)

	check(_session.player.needs.money == expected_money, "Reload preserva dinheiro exato (%d)" % expected_money)
	check(_session.clip_capture.simulator.subscribers == expected_subs, "Reload preserva inscritos VibeTube (%d)" % expected_subs)
	check(_session.lighting.day_count == expected_day, "Reload preserva dia atual (%d)" % expected_day)
	check(_session.village_manager.old_car_owned, "Reload preserva posse do 1º Carro Velho")
	check_near(_session.old_car.fuel.fuel_liters, expected_fuel, 0.05, "Reload preserva combustível do carro")
	check(
		_session.village_manager.job_board.active_job != null
		and _session.village_manager.job_board.active_job.job_id == &"job_overlook_cargo",
		"Reload preserva bico Tier 1 ativo"
	)
