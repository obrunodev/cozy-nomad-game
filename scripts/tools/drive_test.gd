extends TestRunner
## Valida locomoção a pé, câmera híbrida, bicicleta no Camping Fase 1, 1º Carro Velho (preservado para o Hub)
## e playtest ponta a ponta + save/reload (--drive-test).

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
	await FootFeelChecks.run_checks(self, _session)
	await _test_step_up_deck_foot_and_bike()
	await _test_bicycle_mount_bridge_curve_and_climb()
	await BikeFeelChecks.run_checks(self, _session)
	await _test_pause_menu_and_hud_1080p_snapshot()
	await WardrobeDriveChecks.run_pre_car_checks(self, _session)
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

	var start_pos := Vector3(-12.0, world.height_at(-12.0, 62.0) + 0.06, 62.0)
	player.teleport_to(start_pos, 0.0) # olhando Norte pela alameda do camping
	bike.global_position = Vector3(-9.5, world.height_at(-9.5, 56.0) + 0.05, 56.0)
	bike.global_rotation = Vector3(0.0, 0.0, 0.0)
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
	await wait_physics_frames(30)
	check(player.is_third_person, "Alternância 1ª -> 3ª pessoa a pé ativa is_third_person")
	check(player.camera_spring.spring_length > 2.0, "SpringArm3D recua suavemente em 3ª pessoa (len=%.2f)" % player.camera_spring.spring_length)
	check(
		(player.camera.cull_mask & PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN) != 0,
		"3ª pessoa exibe personagem, roupa e mochila nas costas"
	)
	check(
		player.avatar_rig != null
		and player.avatar_rig.torso_pivot != null
		and player.avatar_rig.head_pivot != null
		and player.avatar_rig.left_arm_pivot != null
		and player.avatar_rig.left_leg_pivot != null,
		"PlayerAvatarRig articulado presente com pivôs de tronco, cabeça, braços e pernas"
	)

	var gait_before: float = player.avatar_rig.gait_phase
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(50)
	var gait_during: float = player.avatar_rig.gait_phase
	await take_shot("drive_02_foot_tp_720p")
	player.set_simulated_input(true, Vector2.ZERO, false, false)
	await wait_physics_frames(4)

	var walked_dist: float = Vector2(player.global_position.x - start_pos.x, player.global_position.z - start_pos.z).length()
	check(walked_dist >= 2.8, "Caminhada a pé desloca jogador (obtido %.2f m)" % walked_dist)
	check(absf(gait_during - gait_before) > 1.5, "Animação procedural de caminhada avança fase de passo")

	# 3ª pessoa livre: orbitar câmera parado NÃO gira o corpo; andar lateral/reverso gira o personagem para o movimento
	var facing_before_orbit: float = player.rotation.y
	player.set_camera_orbit_yaw(deg_to_rad(135.0))
	await wait_physics_frames(4)
	check(
		absf(angle_difference(player.rotation.y, facing_before_orbit)) < 0.03,
		"Orbitar câmera em 3ª pessoa parado não gira o personagem (diff=%.3f rad)" % absf(angle_difference(player.rotation.y, facing_before_orbit))
	)

	# Volta câmera para Norte (yaw = 0) e anda para a direita (D) -> corpo deve virar para Leste (-PI/2)
	player.teleport_to(start_pos, 0.0)
	await wait_physics_frames(2)
	player.set_simulated_input(true, Vector2(1.0, 0.0), false, false)
	await wait_physics_frames(32)
	var right_facing_err: float = absf(angle_difference(player.rotation.y, -PI * 0.5))
	check(
		right_facing_err < 0.22,
		"Em 3ª pessoa andando para direita o personagem vira para a direção do movimento (erro=%.2f rad)" % right_facing_err
	)

	# Anda para trás em relação à câmera (S) -> corpo vira suavemente de frente para a câmera (PI)
	player.set_simulated_input(true, Vector2(0.0, -1.0), false, false)
	await wait_physics_frames(36)
	var toward_cam_err: float = absf(angle_difference(player.rotation.y, PI))
	check(
		toward_cam_err < 0.22,
		"Em 3ª pessoa andando em direção à câmera o personagem vira para frente (erro=%.2f rad)" % toward_cam_err
	)
	player.set_simulated_input(true, Vector2.ZERO, false, false)
	await wait_physics_frames(10)

	# Animações aleatórias parado (AvatarIdleFidget): disparo automático, interrupção ao mover e fotos de validação
	var fidget_sim := AvatarIdleFidget.new()
	var triggered_auto: bool = false
	for _ft: int in 140:
		var fp: AvatarIdleFidget.FidgetPose = fidget_sim.step(0.1, true)
		if fp.active and fidget_sim.current_kind != AvatarIdleFidget.FidgetKind.NONE:
			triggered_auto = true
			break
	check(triggered_auto, "AvatarIdleFidget dispara animação aleatória automaticamente quando parado")
	for _fi: int in 25:
		fidget_sim.step(0.05, false)
	check(
		fidget_sim.current_kind == AvatarIdleFidget.FidgetKind.NONE,
		"Mover interrompe suavemente a animação ociosa ativa"
	)

	# Fotos em 3/4 frontal das animações parado (se espreguiçar e coçar a cabeça)
	player.teleport_to(start_pos, 0.0)
	player.set_view_mode(true, true)
	player.set_camera_orbit_yaw(deg_to_rad(152.0))
	player.avatar_rig.idle_fidget.trigger_fidget(AvatarIdleFidget.FidgetKind.STRETCH, 1.85)
	await wait_physics_frames(4)
	await take_shot("drive_10_idle_stretch")

	player.avatar_rig.idle_fidget.trigger_fidget(AvatarIdleFidget.FidgetKind.SCRATCH_HEAD, 1.45)
	await wait_physics_frames(4)
	await take_shot("drive_11_idle_scratch")
	player.avatar_rig.idle_fidget.reset()
	player.set_camera_orbit_yaw(0.0)


func _test_step_up_deck_foot_and_bike() -> void:
	var world: ValleyWorld = _session.world
	var player: PlayerController = _session.player
	var bike: BicycleController = _session.bike

	# Lote 01 tem deck de madeira de 0.16 m de altura (5.6 x 5.0 m)
	var lot1: Dictionary = world.layout.camp_lots[0]
	var lot_pos: Vector2 = lot1["pos"]
	var lot_yaw: float = float(lot1["yaw"])
	var lot_basis := Basis(Vector3.UP, lot_yaw)
	var lot_ground_y: float = world.height_at(lot_pos.x, lot_pos.y)

	# 1) Step-up a pé: nasce 3.4 m à frente da borda do deck e caminha em direção ao centro
	var start_off: Vector3 = lot_basis * Vector3(0.0, 0.0, -3.5)
	var foot_start := Vector3(lot_pos.x + start_off.x, world.height_at(lot_pos.x + start_off.x, lot_pos.y + start_off.z) + 0.06, lot_pos.y + start_off.z)
	var to_deck := (lot_pos - Vector2(foot_start.x, foot_start.z)).normalized()
	var face_yaw: float = atan2(-to_deck.x, -to_deck.y)

	player.teleport_to(foot_start, face_yaw)
	await wait_physics_frames(4)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(48)
	player.set_simulated_input(true, Vector2.ZERO, false, false)
	await wait_physics_frames(4)

	var foot_dist_center: float = Vector2(player.global_position.x - lot_pos.x, player.global_position.z - lot_pos.y).length()
	check(
		foot_dist_center < 2.2 and player.global_position.y >= lot_ground_y + 0.10,
		"Step-up a pé sobe suavemente o deck de 0.16 m (dist=%.2f m, y=%.2f vs solo=%.2f)" % [
			foot_dist_center, player.global_position.y, lot_ground_y
		]
	)

	# 2) Step-up na bicicleta: nasce fora do deck e pedala até o centro sem travar na borda
	bike.global_position = Vector3(foot_start.x, foot_start.y, foot_start.z)
	bike.global_rotation = Vector3(0.0, face_yaw, 0.0)
	bike.forward_speed = 0.0
	bike.reset_physics_interpolation()
	player.teleport_to(bike.global_position + Vector3(-1.2, 0.05, 0.0), face_yaw)
	await wait_physics_frames(3)
	player.mount_bike(bike)
	await wait_physics_frames(2)

	player.set_simulated_input(true, Vector2(0.0, 0.75), false, false)
	await wait_physics_frames(65)
	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(10)

	var bike_dist_center: float = Vector2(bike.global_position.x - lot_pos.x, bike.global_position.z - lot_pos.y).length()
	check(
		bike_dist_center < 2.4 and bike.global_position.y >= lot_ground_y + 0.10,
		"Step-up na bicicleta sobe o deck de 0.16 m sem travar (dist=%.2f m, y=%.2f vs solo=%.2f)" % [
			bike_dist_center, bike.global_position.y, lot_ground_y
		]
	)

	# 3) Desmonta e valida pezinho (kickstand) inclinando a bicicleta estacionada
	player.dismount_bike()
	await wait_physics_frames(35)
	check(
		bike.get_visual_lean() > 0.08,
		"Bicicleta estacionada sem piloto apoia suavemente no pezinho (lean=%.3f rad)" % bike.get_visual_lean()
	)
	# Reposiciona bike para o próximo bloco de testes
	bike.global_position = Vector3(-9.5, world.height_at(-9.5, 56.0) + 0.05, 56.0)
	bike.global_rotation = Vector3(0.0, 0.0, 0.0)
	bike.reset_physics_interpolation()


func _test_bicycle_mount_bridge_curve_and_climb() -> void:
	var world: ValleyWorld = _session.world
	var player: PlayerController = _session.player
	var bike: BicycleController = _session.bike

	player.teleport_to(bike.global_position + Vector3(-1.3, 0.05, 0.0), -PI * 0.5)
	await wait_physics_frames(3)
	check(player.interaction.current_target == bike, "InteractionComponent detecta bicicleta próxima")
	check(player.interaction.trigger_interaction(player), "Interação com bicicleta dispara")
	check(player.current_state == PlayerController.PlayerState.RIDING_BIKE, "Estado transita para RIDING_BIKE")

	# 1) Travessia da ponte sobre o Riacho das Pedras (x = 11..33 em z = 6)
	bike.global_position = Vector3(5.0, ValleyLayout.BRIDGE_DECK_Y + 0.06, ValleyLayout.BRIDGE_Z)
	bike.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)
	bike.forward_speed = 0.0
	bike.reset_physics_interpolation()
	await wait_physics_frames(2)

	check(
		bike.bike_pivot != null and bike.fork_pivot != null and bike.crank_pivot != null and bike.front_wheel_pivot != null,
		"Bicicleta possui rig articulado (quadro, garfo, rodas e pedivela)"
	)
	var wheel_rot_before: float = bike.front_wheel_pivot.rotation.x
	var crank_rot_before: float = bike.crank_pivot.rotation.x

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(95)
	await take_shot("drive_03_bike_tp_720p")
	await wait_physics_frames(110)

	check(bike.global_position.x > 22.0, "Bicicleta avança sobre a ponte do riacho (x final=%.1f)" % bike.global_position.x)
	check(bike.global_position.y >= ValleyLayout.BRIDGE_DECK_Y - 0.5, "Bicicleta atravessa ponte sem cair")
	check(absf(bike.front_wheel_pivot.rotation.x - wheel_rot_before) > 0.1, "Rodas da bicicleta giram ao pedalar")
	check(absf(bike.crank_pivot.rotation.x - crank_rot_before) > 0.1, "Pedivela da bicicleta gira ao pedalar")

	# 2) Curva na bicicleta + esterço do garfo/guidão
	var yaw_before: float = bike.global_rotation.y
	player.set_simulated_input(true, Vector2(1.0, 1.0), false, false)
	await wait_physics_frames(45)
	check(absf(angle_difference(yaw_before, bike.global_rotation.y)) >= deg_to_rad(25.0), "Curva na bicicleta funciona")
	check(absf(bike.fork_pivot.rotation.y) > deg_to_rad(8.0), "Garfo e guidão giram com o esterço")

	# 2b) Bunny hop na bicicleta (Espaço) + campainha
	var hops_before: int = bike.hop_count
	var y_before_hop: float = bike.global_position.y
	bike.ring_bell()
	player.set_simulated_input(true, Vector2(0.0, 0.8), false, false, true)
	await wait_physics_frames(2)
	player.set_simulated_input(true, Vector2(0.0, 0.8), false, false, false)
	var peak_hop_y: float = y_before_hop
	for _hf: int in 24:
		await wait_physics_frames(1)
		peak_hop_y = maxf(peak_hop_y, bike.global_position.y)
	check(bike.hop_count == hops_before + 1, "Bunny hop na bicicleta dispara com sucesso")
	check(peak_hop_y > y_before_hop + 0.18, "Bunny hop eleva a bicicleta suavemente (delta=%.2f m)" % (peak_hop_y - y_before_hop))
	await wait_physics_frames(18)

	# 3) Subida suave na Trilha do Mirante da Serra + pitch realista por raycasts TERRAIN
	var climb_start := Vector2(46.0, 3.0)
	var climb_dir := (Vector2(54.0, -22.0) - climb_start).normalized()
	var climb_yaw: float = atan2(-climb_dir.x, -climb_dir.y)
	var y0: float = world.height_at(climb_start.x, climb_start.y)
	bike.global_position = Vector3(climb_start.x, y0 + 0.08, climb_start.y)
	bike.global_rotation = Vector3(0.0, climb_yaw, 0.0)
	bike.forward_speed = 3.0
	bike.reset_physics_interpolation()
	await wait_physics_frames(2)

	var max_climb_pitch: float = 0.0
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	for _cf: int in 140:
		await wait_physics_frames(1)
		max_climb_pitch = maxf(max_climb_pitch, bike.get_visual_pitch())
	# Foto lateral/3/4 da integração piloto + bicicleta + inclinação na rampa
	player.set_camera_orbit_yaw(deg_to_rad(58.0))
	await wait_frames(4)
	await take_shot("drive_07_bike_slope_rider")
	player.set_camera_orbit_yaw(0.0)

	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(18)

	check(bike.global_position.y > y0 + 0.9, "Bicicleta vence subida da Trilha do Mirante (y0=%.2f -> y1=%.2f)" % [y0, bike.global_position.y])
	check(
		max_climb_pitch > deg_to_rad(2.2),
		"Bicicleta alinha pitch ao aclive do terreno via raycasts TERRAIN (pitch max=%.1f°)" % rad_to_deg(max_climb_pitch)
	)

	# 4) Farol funcional da bicicleta à noite
	_session.lighting.set_time(1, 22.5)
	await wait_frames(3)
	check(bike.is_headlight_on(), "Farol da bicicleta acende automaticamente à noite ao pedalar")
	await take_shot("drive_08_bike_night_headlight")
	check(not bike.toggle_headlight(), "Toggle manual desliga o farol da bicicleta")
	check(bike.toggle_headlight(), "Toggle manual religa o farol da bicicleta")
	_session.lighting.set_time(1, 12.0)

	player.toggle_view_mode()
	check(not player.is_third_person, "Toggle na bicicleta permite visão em 1ª pessoa (guidão)")
	player.dismount_bike()
	await wait_physics_frames(3)
	check(player.current_state == PlayerController.PlayerState.ON_FOOT, "Desmontar retorna para ON_FOOT")


func _test_pause_menu_and_hud_1080p_snapshot() -> void:
	check(_session.pause_menu_ui != null, "PauseMenuUI instanciado na GameSession")
	_session.pause_menu_ui.open_pause_menu(&"video")
	await wait_frames(3)
	check(_session.pause_menu_ui.is_pause_open(), "Menu de Pausa (Esc) abre corretamente")
	check(_session.player.has_open_ui_menu(), "Menu de Pausa registra foco de UI no jogador")
	await take_shot("drive_09_pause_menu_video")
	_session.pause_menu_ui.close_pause_menu()
	check(not _session.pause_menu_ui.is_pause_open() and not _session.player.has_open_ui_menu(), "Fechar Menu de Pausa libera foco de UI")

	if is_headless or shots_dir.is_empty():
		return
	var p := Vector3(-12.0, _session.world.height_at(-12.0, 58.0) + 0.08, 58.0)
	_session.player.teleport_to(p, deg_to_rad(30.0))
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

	# 1) Playtest econômico: bico Tier 0 físico (Suprimentos na Prainha com caixinha na bike) + VibeTube -> 1º Carro
	check(village.accept_job(&"job_river_delivery"), "Aceita bico físico Tier 0 (Suprimentos na Prainha)")
	check(_session.bike.is_delivery_cargo_visible(), "Caixote de entrega aparece acoplado na garupa da bike")
	check(
		village.job_board.try_complete_at_position(Vector3(43.5, 5.2, 45.5), player.needs) == 0,
		"Bico de entrega física não conclui automaticamente só por proximidade"
	)

	var bike_pos := Vector3(40.6, world.height_at(40.6, 44.2) + 0.05, 44.2)
	_session.bike.global_position = bike_pos
	_session.bike.global_rotation = Vector3(0.0, deg_to_rad(-115.0), 0.0)
	_session.bike.reset_physics_interpolation()
	var cam_pos_2d := Vector2(38.6, 47.4)
	var look_dir: Vector2 = Vector2(42.1, 45.0) - cam_pos_2d
	var cam_yaw: float = atan2(-look_dir.x, -look_dir.y)
	player.teleport_to(Vector3(cam_pos_2d.x, world.height_at(cam_pos_2d.x, cam_pos_2d.y) + 0.08, cam_pos_2d.y), cam_yaw)
	player.set_view_mode(false, true)
	await wait_frames(4)
	await take_shot("drive_10_bike_cargo")

	var reward0: int = village.job_board.complete_active_job(player.needs)
	village.notify_job_completed(reward0)
	check(reward0 == 45, "Conclui entrega física na Prainha e recebe +$ 45")
	check(not _session.bike.is_delivery_cargo_visible(), "Caixote some da garupa da bike após conclusão da entrega")

	_session.clip_capture.simulator.set_seed(90909)
	player.teleport_to(Vector3(1.0, world.height_at(1.0, -54.0) + 0.08, -54.0), 0.0)
	var c1: ClipData = _session.clip_capture.capture_clip()
	_session.ambience.trigger_rare_event_now(&"owl_call", player.global_position + Vector3(0.0, 0.0, 18.0))
	var c2: ClipData = _session.clip_capture.capture_clip()
	var pub: VideoData = _session.clip_capture.simulator.publish_video("Jornada no Recanto do Pinhal", [c1, c2], 1, true, player.needs)
	check(pub != null, "Vídeo publicado no VibeTube no fluxo ponta a ponta")
	for _d: int in 5:
		_session.clip_capture.simulator.process_daily_payout(player.needs)

	if player.needs.money < VillageManager.OLD_CAR_PRICE:
		player.needs.add_money(VillageManager.OLD_CAR_PRICE - player.needs.money + 40)

	check(village.try_buy_old_car(), "Sistema de compra do 1º Carro Velho íntegro")
	check(village.old_car_owned and _session.old_car != null, "OldCar instanciado corretamente")
	check(village.accept_job(&"job_overlook_cargo"), "Bico Tier 1 desbloqueado após posse do carro")

	var car: VehicleController = _session.old_car
	var fuel_start: float = car.fuel.fuel_liters

	# 2) Dirigir em reta sobre a ponte (Custom Raycast Vehicle)
	player.mount_vehicle(car)
	player.set_view_mode(true)
	check(player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE, "Estado entra em DRIVING_VEHICLE")
	car.teleport_vehicle(Vector3(4.0, ValleyLayout.BRIDGE_DECK_Y + 0.14, ValleyLayout.BRIDGE_Z), -PI * 0.5)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(4)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(110)
	await take_shot("drive_05_old_car_road")
	await wait_physics_frames(90)

	check(car.global_position.x > 24.0, "1º Carro Velho acelera e atravessa a ponte (x=%.1f)" % car.global_position.x)
	check(car.global_position.y >= ValleyLayout.BRIDGE_DECK_Y - 0.6, "1º Carro Velho não atravessa tabuleiro")
	check(car.global_transform.basis.y.y > 0.85, "1º Carro Velho mantém estabilidade sem capotar")
	check(car.fuel.fuel_liters < fuel_start, "Dirigir consome combustível real (%.3f -> %.3f L)" % [fuel_start, car.fuel.fuel_liters])

	# 3) Curva fechada no pátio da Recepção
	car.teleport_vehicle(Vector3(-12.0, ValleyLayout.VILLAGE_Y + 0.14, 60.0), 0.0)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(3)
	var car_yaw0: float = car.global_rotation.y
	player.set_simulated_input(true, Vector2(1.0, 0.85), false, false)
	await wait_physics_frames(65)
	var car_yaw_d: float = absf(angle_difference(car_yaw0, car.global_rotation.y))
	check(car_yaw_d >= deg_to_rad(18.0), "1º Carro Velho executa curva fechada (delta=%.1f°)" % rad_to_deg(car_yaw_d))
	check(car.global_transform.basis.y.y > 0.85, "1º Carro Velho não capota na curva fechada")

	# 4) Subida na Trilha do Mirante + freio de mão em ladeira (3 s < 0.05 m)
	var climb_p := Vector2(46.0, 3.0)
	var climb_d := (Vector2(54.0, -22.0) - climb_p).normalized()
	var climb_yaw: float = atan2(-climb_d.x, -climb_d.y)
	var cy0: float = world.height_at(climb_p.x, climb_p.y)
	car.teleport_vehicle(Vector3(climb_p.x, cy0 + 0.16, climb_p.y), climb_yaw)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(4)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(185)
	check(car.global_position.y > cy0 + 1.0, "1º Carro Velho sobe rampa do Mirante (%.2f -> %.2f m)" % [cy0, car.global_position.y])
	check(car.global_transform.basis.y.y > 0.85, "1º Carro Velho estável na subida")

	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(35)
	player.dismount_vehicle()
	check(car.mode == VehicleController.VehicleMode.PARKED_CAMP and car.freeze, "Ao desmontar, carro ativa PARKED_CAMP (freeze = true)")
	var parked_pos: Vector3 = car.global_position
	await wait_physics_frames(180)
	var drift: float = car.global_position.distance_to(parked_pos)
	check(drift < 0.05, "Freio de mão em ladeira segura o carro por 3 s (deslocamento=%.4f m)" % drift)

	# 5) Colisão controlada contra guarda-corpo da ponte sem atravessar nem capotar
	player.mount_vehicle(car)
	car.teleport_vehicle(Vector3(20.0, ValleyLayout.BRIDGE_DECK_Y + 0.16, ValleyLayout.BRIDGE_Z), 0.25)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	await wait_physics_frames(3)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(60)
	player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(10)
	check(
		absf(car.global_position.z - ValleyLayout.BRIDGE_Z) <= ValleyLayout.BRIDGE_WIDTH * 0.5 + 0.6,
		"Colisão contra guarda-corpo não atravessa a ponte (z=%.2f)" % car.global_position.z
	)
	check(car.global_transform.basis.y.y > 0.85, "Colisão frontal não capota o 1º Carro Velho")

	# Foto 6: 1º Carro Velho à noite sob chuva com faróis acesos sobre a ponte iluminada
	_session.lighting.set_time(2, 23.0)
	_session.weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	car.teleport_vehicle(Vector3(14.0, ValleyLayout.BRIDGE_DECK_Y + 0.14, ValleyLayout.BRIDGE_Z), -PI * 0.5)
	car.set_vehicle_mode(VehicleController.VehicleMode.DRIVING)
	car.set_headlights_enabled(true)
	player.set_view_mode(true)
	await wait_physics_frames(8)
	await take_shot("drive_06_old_car_night_rain")

	# 6) Abastecimento + dormir no banco de trás ouvindo chuva na lataria (LowPassFilter ativo!)
	player.dismount_vehicle()
	car.fuel.fuel_liters = 15.0
	player.needs.add_money(100)
	_session._refuel_old_car()
	check_near(car.fuel.ratio(), 1.0, 0.01, "Sistema de abastecimento enche o tanque corretamente")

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
	WardrobeDriveChecks.verify_reload_persistence(self, _session)

	# Salvar sentado em RelaxSpot deve serializar como ON_FOOT em ExitAnchor seguro!
	var bench: RelaxSpot = _session.world.village.relax_spots[0]
	var sit_save_path: String = temp_user_path("test_sit_save", "json")
	_session.player.enter_state(PlayerController.PlayerState.ON_FOOT)
	_session.player.teleport_to(bench.get_safe_exit_position(_session.world.get_world_3d()), 0.0)
	check(_session.player.sit_in_relax_spot(bench), "Senta em RelaxSpot antes de salvar")
	var saved_sit: Dictionary[String, Variant] = _session.serialize_session()
	var saved_player: Dictionary = saved_sit["player"] as Dictionary
	check(String(saved_player["state"]) == "ON_FOOT", "Salvar sentado serializa estado como ON_FOOT")
	var expected_exit: Vector3 = bench.get_safe_exit_position(_session.world.get_world_3d())
	var sp_arr: Array = saved_player["position"] as Array
	var saved_p := Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2]))
	check(
		saved_p.distance_to(expected_exit) <= 0.15,
		"Salvar sentado serializa posição segura de ExitAnchor (dist=%.3f)" % saved_p.distance_to(expected_exit)
	)
	check(_session.save_session(sit_save_path) == OK, "Save sentado gravado em disco sem erro")
	_session.player.stand_up_from_relax_spot()
