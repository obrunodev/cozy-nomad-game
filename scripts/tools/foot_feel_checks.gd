class_name FootFeelChecks
extends RefCounted
## Valida Game Feel II (#19): correção do CAMERA_MODE (delta cheio + 0.55x só horizontal),
## suavização independente de framerate, coyote time, jump buffer, controle aéreo,
## animação procedural em relevo + _air_blend + idle relaxado e juice de câmera a pé.


static func run_checks(t: TestRunner, session: GameSession) -> void:
	var world: ValleyWorld = session.world
	var player: PlayerController = session.player
	var prev_tp: bool = player.is_third_person
	var prev_head_bob: bool = GameSettings.head_bob_enabled
	var prev_fov: float = GameSettings.fov

	_check_locomotion_math_and_pose_unit(t, player)
	await _check_camera_mode_real_time(t, world, player)
	await _check_coyote_jump_buffer_and_gravity(t, world, player)
	await _check_air_vs_ground_control(t, world, player)
	await _check_sprint_fov_and_landing_dip(t, world, player)
	await _capture_terrain_and_pose_shots(t, world, player)

	# Restaura estado limpo da sessão antes dos demais testes do drive_test
	player.set_simulated_input(false)
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.set_camera_orbit_yaw(0.0)
	player.camera_rig.pitch = -0.06
	GameSettings.head_bob_enabled = prev_head_bob
	GameSettings.fov = prev_fov
	GameSettings.apply_all()
	player.set_view_mode(prev_tp, true)
	player.teleport_to(Vector3(-12.0, world.height_at(-12.0, 62.0) + 0.06, 62.0), 0.0)
	if player.avatar_rig != null:
		player.avatar_rig.reset_neutral_pose()
	await t.wait_physics_frames(4)


static func _check_locomotion_math_and_pose_unit(t: TestRunner, player: PlayerController) -> void:
	# 1) Projeção de ground_pitch no eixo real do personagem
	var p_flat: float = PlayerLocomotionHelper.compute_raw_ground_pitch(true, Vector3.UP, 0.0)
	var up_n: Vector3 = Vector3(0.0, cos(deg_to_rad(20.0)), sin(deg_to_rad(20.0))).normalized()
	var down_n: Vector3 = Vector3(0.0, cos(deg_to_rad(20.0)), -sin(deg_to_rad(20.0))).normalized()
	var p_up: float = PlayerLocomotionHelper.compute_raw_ground_pitch(true, up_n, 0.0)
	var p_down: float = PlayerLocomotionHelper.compute_raw_ground_pitch(true, down_n, 0.0)
	var p_air: float = PlayerLocomotionHelper.compute_raw_ground_pitch(false, up_n, 0.0)
	t.check_near(p_flat, 0.0, 0.001, "ground_pitch plano é 0.0 rad")
	t.check_near(p_up, deg_to_rad(20.0), 0.01, "ground_pitch positivo em subida (+20°)")
	t.check_near(p_down, deg_to_rad(-20.0), 0.01, "ground_pitch negativo em descida (-20°)")
	t.check_near(p_air, 0.0, 0.001, "ground_pitch no ar zera para 0.0 rad")

	# 2) Taxas horizontais distintas: frenagem > aceleração >> controle aéreo
	var r_accel: float = PlayerLocomotionHelper.compute_horizontal_rate(true, Vector2.ZERO, Vector2(0.0, -1.0))
	var r_brake: float = PlayerLocomotionHelper.compute_horizontal_rate(true, Vector2(0.0, -4.0), Vector2.ZERO)
	var r_air: float = PlayerLocomotionHelper.compute_horizontal_rate(false, Vector2(0.0, -4.0), Vector2(0.0, 1.0))
	t.check(r_brake > r_accel and r_accel > r_air * 2.5, "Taxas de velocidade: frenagem (%.1f) > aceleração (%.1f) >> ar (%.1f)" % [r_brake, r_accel, r_air])

	# 3) Animação procedural em relevo (subida vs plano vs descida)
	var rig: PlayerAvatarRig = player.avatar_rig
	t.check(rig != null, "PlayerAvatarRig disponível para checks procedurais")
	if rig == null:
		return

	var flat_stats: Dictionary = _sample_rig_stride(rig, 0.0, false, 0.0)
	var up_stats: Dictionary = _sample_rig_stride(rig, deg_to_rad(20.0), false, 0.0)
	var down_stats: Dictionary = _sample_rig_stride(rig, deg_to_rad(-20.0), false, 0.0)

	t.check(
		float(up_stats["torso_rot_x"]) < float(flat_stats["torso_rot_x"]) - 0.10,
		"Subida inclina tronco à frente (up=%.3f vs flat=%.3f rad)" % [float(up_stats["torso_rot_x"]), float(flat_stats["torso_rot_x"])]
	)
	t.check(
		float(down_stats["torso_rot_x"]) > float(flat_stats["torso_rot_x"]) + 0.08,
		"Descida ergue/compensa tronco (down=%.3f vs flat=%.3f rad)" % [float(down_stats["torso_rot_x"]), float(flat_stats["torso_rot_x"])]
	)
	t.check(
		float(up_stats["mean_hip_y"]) < float(flat_stats["mean_hip_y"]) - 0.035
		and float(down_stats["mean_hip_y"]) < float(flat_stats["mean_hip_y"]) - 0.020,
		"Quadril adapta altura em subida (%.3f) e descida (%.3f) vs plano (%.3f)" % [
			float(up_stats["mean_hip_y"]), float(down_stats["mean_hip_y"]), float(flat_stats["mean_hip_y"])
		]
	)
	t.check(
		float(up_stats["min_knee_x"]) < float(flat_stats["min_knee_x"]) - 0.30,
		"Subida eleva flexão do joelho no avanço (up=%.3f vs flat=%.3f rad)" % [float(up_stats["min_knee_x"]), float(flat_stats["min_knee_x"])]
	)
	t.check(
		float(down_stats["max_knee_x"]) < float(flat_stats["max_knee_x"]) - 0.14,
		"Descida mantém flexão contínua nos joelhos para amortecer (down=%.3f vs flat=%.3f rad)" % [float(down_stats["max_knee_x"]), float(flat_stats["max_knee_x"])]
	)

	# 4) Transição chão <-> ar (_air_blend + grace timer sem snap em 1 frame)
	rig.reset_neutral_pose()
	for _i: int in 6:
		rig.update_on_foot(1.0 / 60.0, 4.0, 0.0, true, false, 0.0, 0.0, true, 0.0)
	t.check_near(rig.get_air_blend(), 0.0, 0.001, "_air_blend inicia em 0.0 no chão")

	# Micro-perda de chão em descida (< 0.08 s) não dispara pose aérea
	for _i: int in 3:
		rig.update_on_foot(1.0 / 60.0, 4.0, -0.5, false, false, 0.0, 0.0, true, 0.0)
	t.check(rig.get_air_blend() < 0.01, "Grace timer (~0.08 s) absorve micro-perda de chão em descida (air_blend=%.3f)" % rig.get_air_blend())

	# Pulo intencional interpola _air_blend suavemente (sem salto seco 0 -> 1 em 1 frame)
	rig.update_on_foot(1.0 / 60.0, 4.0, 5.4, false, false, 0.0, 0.0, true, 0.0)
	var blend_1f: float = rig.get_air_blend()
	t.check(blend_1f > 0.05 and blend_1f < 0.40, "Transição on_floor true -> false no pulo interpola sem snap (1f=%.3f)" % blend_1f)
	for _i: int in 18:
		rig.update_on_foot(1.0 / 60.0, 4.0, 1.5, false, false, 0.0, 0.0, true, 0.0)
	t.check(rig.get_air_blend() > 0.90, "_air_blend completa transição para pose aérea no ar (%.3f)" % rig.get_air_blend())

	# 5) Postura idle relaxada (micro-flexão natural nos joelhos) e turn_bank maior correndo
	rig.reset_neutral_pose()
	for _i: int in 30:
		rig.update_on_foot(1.0 / 60.0, 0.0, 0.0, true, false, 0.0, 0.0, true, 0.0)
		rig.idle_fidget.reset()
	t.check(
		absf(rig.left_knee_pivot.rotation.x) >= 0.03 and absf(rig.right_knee_pivot.rotation.x) >= 0.03,
		"Idle base mantém micro-flexão natural de joelhos (L=%.3f, R=%.3f rad)" % [rig.left_knee_pivot.rotation.x, rig.right_knee_pivot.rotation.x]
	)

	var walk_bank_stats: Dictionary = _sample_rig_stride(rig, 0.0, false, 4.0)
	var sprint_bank_stats: Dictionary = _sample_rig_stride(rig, 0.0, true, 4.0)
	t.check(
		absf(float(sprint_bank_stats["torso_roll"])) > absf(float(walk_bank_stats["torso_roll"])) + 0.025
		and absf(float(sprint_bank_stats["torso_roll"])) > 0.13,
		"Curva correndo reforça turn_bank (sprint=%.3f vs walk=%.3f rad)" % [float(sprint_bank_stats["torso_roll"]), float(walk_bank_stats["torso_roll"])]
	)
	rig.reset_neutral_pose()


static func _sample_rig_stride(
	rig: PlayerAvatarRig, ground_pitch: float, sprinting: bool, turn_rate: float
) -> Dictionary:
	rig.reset_neutral_pose()
	var spd: float = 6.8 if sprinting else 4.2
	for _w: int in 24:
		rig.update_on_foot(1.0 / 60.0, spd, 0.0, true, sprinting, 0.0, turn_rate, true, ground_pitch)
		rig.idle_fidget.reset()

	var sum_hip_y: float = 0.0
	var min_knee_x: float = 99.0
	var max_knee_x: float = -99.0
	var frames: int = 45
	for _i: int in frames:
		rig.update_on_foot(1.0 / 60.0, spd, 0.0, true, sprinting, 0.0, turn_rate, true, ground_pitch)
		rig.idle_fidget.reset()
		sum_hip_y += rig.torso_pivot.position.y
		min_knee_x = minf(min_knee_x, minf(rig.left_knee_pivot.rotation.x, rig.right_knee_pivot.rotation.x))
		max_knee_x = maxf(max_knee_x, maxf(rig.left_knee_pivot.rotation.x, rig.right_knee_pivot.rotation.x))

	return {
		"torso_rot_x": rig.torso_pivot.rotation.x,
		"torso_roll": rig.torso_pivot.rotation.z,
		"mean_hip_y": sum_hip_y / float(frames),
		"min_knee_x": min_knee_x,
		"max_knee_x": max_knee_x,
	}


static func _check_camera_mode_real_time(t: TestRunner, world: ValleyWorld, player: PlayerController) -> void:
	var base_xz := Vector2(-12.0, 62.0)
	var ground_y: float = world.height_at(base_xz.x, base_xz.y)

	# 1) Queda livre em ON_FOOT vs CAMERA_MODE deve ter gravidade/velocidade vertical idênticas (1.0x)
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.teleport_to(Vector3(base_xz.x, ground_y + 12.0, base_xz.y), 0.0)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(2)
	player.global_position = Vector3(base_xz.x, ground_y + 12.0, base_xz.y)
	player.velocity = Vector3(0.0, -1.0, 0.0)
	var y_start_foot: float = player.global_position.y
	await t.wait_physics_frames(20)
	var foot_vy: float = player.velocity.y
	var foot_drop: float = y_start_foot - player.global_position.y

	player.enter_state(PlayerController.PlayerState.CAMERA_MODE)
	player.teleport_to(Vector3(base_xz.x, ground_y + 12.0, base_xz.y), 0.0)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(2)
	player.global_position = Vector3(base_xz.x, ground_y + 12.0, base_xz.y)
	player.velocity = Vector3(0.0, -1.0, 0.0)
	var y_start_cam: float = player.global_position.y
	await t.wait_physics_frames(20)
	var cam_vy: float = player.velocity.y
	var cam_drop: float = y_start_cam - player.global_position.y

	t.check_near(cam_vy, foot_vy, 0.05, "CAMERA_MODE aplica mesma gravidade vertical que ON_FOOT (vy)")
	t.check_near(cam_drop, foot_drop, 0.05, "CAMERA_MODE cai na mesma taxa em tempo real (sem efeito Lua)")

	# 2) Velocidade horizontal em CAMERA_MODE fica em ~55% e NeedsSimulator avança em 1.0x
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.teleport_to(Vector3(base_xz.x, ground_y + 0.06, base_xz.y), 0.0)
	await t.wait_physics_frames(4)
	player.needs.hunger = 80.0
	var hunger_before_foot: float = player.needs.hunger
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(42)
	var foot_horiz_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	var foot_hunger_drain: float = hunger_before_foot - player.needs.hunger

	player.enter_state(PlayerController.PlayerState.CAMERA_MODE)
	player.teleport_to(Vector3(base_xz.x, ground_y + 0.06, base_xz.y), 0.0)
	await t.wait_physics_frames(4)
	player.needs.hunger = 80.0
	var hunger_before_cam: float = player.needs.hunger
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(42)
	var cam_horiz_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	var cam_hunger_drain: float = hunger_before_cam - player.needs.hunger

	var speed_ratio: float = cam_horiz_speed / maxf(foot_horiz_speed, 0.01)
	t.check_near(speed_ratio, PlayerLocomotionHelper.CAMERA_MODE_SPEED_MULT, 0.05, "CAMERA_MODE reduz exclusivamente velocidade horizontal para ~55%")
	t.check_near(cam_hunger_drain, foot_hunger_drain, 0.002, "CAMERA_MODE mantém NeedsSimulator em 1.0x")

	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)


static func _check_coyote_jump_buffer_and_gravity(t: TestRunner, world: ValleyWorld, player: PlayerController) -> void:
	var base_xz := Vector2(-12.0, 62.0)
	var ground_y: float = world.height_at(base_xz.x, base_xz.y)

	# Plataforma temporária elevada para validar coyote time real na borda
	var plat := StaticBody3D.new()
	plat.name = "TempCoyoteLedge"
	plat.collision_layer = PhysicsLayers.WORLD_SOLID
	plat.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 0.4, 3.0)
	col.shape = box
	plat.add_child(col)
	var top_y: float = ground_y + 2.4
	plat.position = Vector3(base_xz.x, top_y - 0.2, base_xz.y)
	world.add_child(plat)
	await t.wait_physics_frames(2)

	# 1) Coyote time (< 0.11 s após sair da borda): pulo deve disparar
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.teleport_to(Vector3(base_xz.x, top_y + 0.04, base_xz.y - 0.7), 0.0)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(4)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	for _step: int in 45:
		await t.wait_physics_frames(1)
		if not player.is_on_floor():
			break
	await t.wait_physics_frames(3) # ~0.05 s fora da borda (< 0.11 s)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, true)
	await t.wait_physics_frames(1)
	var coyote_vy: float = player.velocity.y
	t.check(coyote_vy > 4.0, "Coyote time permite pular até ~0.07 s após sair da borda (vy=%.2f)" % coyote_vy)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)

	# 2) Coyote expirado (> 0.11 s após sair da borda): pulo NÃO dispara no ar
	player.teleport_to(Vector3(base_xz.x, top_y + 0.04, base_xz.y - 0.7), 0.0)
	await t.wait_physics_frames(4)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	for _step: int in 45:
		await t.wait_physics_frames(1)
		if not player.is_on_floor():
			break
	await t.wait_physics_frames(10) # ~0.167 s (> 0.11 s)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, true)
	await t.wait_physics_frames(1)
	t.check(player.velocity.y < 0.0, "Após expirar coyote time (> 0.11 s) não pula no ar (vy=%.2f)" % player.velocity.y)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)

	plat.queue_free()
	await t.wait_physics_frames(2)

	# 3) Jump buffer (< 0.12 s antes de pousar): dispara automaticamente ao tocar o chão
	player.teleport_to(Vector3(base_xz.x, ground_y + 2.4, base_xz.y), 0.0)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	var buffer_armed: bool = false
	var rebound_vy: float = -99.0
	for _f: int in 60:
		await t.wait_physics_frames(1)
		if not buffer_armed and not player.is_on_floor() and player.global_position.y <= ground_y + 0.42:
			buffer_armed = true
			player.set_simulated_input(true, Vector2.ZERO, false, false, true)
			await t.wait_physics_frames(1)
			player.set_simulated_input(true, Vector2.ZERO, false, false, false)
		elif buffer_armed:
			rebound_vy = maxf(rebound_vy, player.velocity.y)
			if rebound_vy > 4.0:
				break
	t.check(buffer_armed and rebound_vy > 4.0, "Jump buffer (< 0.12 s antes de pousar) dispara salto ao tocar o chão (vy=%.2f)" % rebound_vy)

	# 4) Gravidade assimétrica: queda mais firme (~1.22x) que subida
	await t.wait_physics_frames(40)
	player.set_simulated_input(true, Vector2.ZERO, false, false, true)
	await t.wait_physics_frames(1)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	var up_decel_sum: float = 0.0
	var up_samples: int = 0
	var down_accel_sum: float = 0.0
	var down_samples: int = 0
	var prev_vy: float = player.velocity.y
	var dt: float = 1.0 / float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60))
	for _gf: int in 45:
		await t.wait_physics_frames(1)
		if player.is_on_floor():
			break
		var cur_vy: float = player.velocity.y
		if prev_vy > 0.6 and cur_vy > 0.2:
			up_decel_sum += (prev_vy - cur_vy) / dt
			up_samples += 1
		elif prev_vy < -0.6 and cur_vy < -0.8:
			down_accel_sum += (prev_vy - cur_vy) / dt
			down_samples += 1
		prev_vy = cur_vy
	var g_up: float = up_decel_sum / maxf(float(up_samples), 1.0)
	var g_down: float = down_accel_sum / maxf(float(down_samples), 1.0)
	t.check(
		up_samples >= 3 and down_samples >= 3 and g_down > g_up * 1.15,
		"Gravidade de queda ampliada vs subida (g_down=%.2f vs g_up=%.2f m/s²)" % [g_down, g_up]
	)


static func _check_air_vs_ground_control(t: TestRunner, world: ValleyWorld, player: PlayerController) -> void:
	var base_xz := Vector2(-12.0, 62.0)
	var ground_y: float = world.height_at(base_xz.x, base_xz.y)

	# Reversão de direção no chão
	player.teleport_to(Vector3(base_xz.x, ground_y + 0.06, base_xz.y), 0.0)
	await t.wait_physics_frames(3)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(35)
	player.set_simulated_input(true, Vector2(0.0, -1.0), false, false, false)
	await t.wait_physics_frames(10)
	var ground_vz_after: float = player.velocity.z

	# Reversão de direção no ar (após pular com velocidade à frente)
	player.teleport_to(Vector3(base_xz.x, ground_y + 0.06, base_xz.y), 0.0)
	await t.wait_physics_frames(3)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(35)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, true)
	await t.wait_physics_frames(2)
	player.set_simulated_input(true, Vector2(0.0, -1.0), false, false, false)
	await t.wait_physics_frames(10)
	var air_vz_after: float = player.velocity.z

	t.check(
		air_vz_after < ground_vz_after - 2.0,
		"Controle aéreo reverte direção bem mais devagar que no chão (air_vz=%.2f vs ground_vz=%.2f)" % [air_vz_after, ground_vz_after]
	)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(20)


static func _check_sprint_fov_and_landing_dip(t: TestRunner, world: ValleyWorld, player: PlayerController) -> void:
	var base_xz := Vector2(-12.0, 62.0)
	var ground_y: float = world.height_at(base_xz.x, base_xz.y)
	var base_fov: float = GameSettings.fov

	player.set_view_mode(false, true)
	player.teleport_to(Vector3(base_xz.x, ground_y + 0.06, base_xz.y), 0.0)
	await t.wait_physics_frames(4)

	# Sprint eleva FOV acima da base e retorna suavemente ao parar sem sobrescrever GameSettings.fov
	player.set_simulated_input(true, Vector2(0.0, 1.0), true, false, false)
	await t.wait_physics_frames(48)
	var sprint_fov: float = player.camera.fov
	t.check(
		sprint_fov >= base_fov + 1.8 and sprint_fov <= base_fov + 2.6,
		"FOV dinâmico abre ao correr (base=%.1f° -> sprint=%.1f°)" % [base_fov, sprint_fov]
	)
	t.check_near(GameSettings.fov, base_fov, 0.001, "FOV dinâmico não altera GameSettings.fov base")

	GameSettings.fov = 74.0
	GameSettings.settings_changed.emit()
	t.check_near(
		player.camera.fov, 74.0 + (sprint_fov - base_fov), 0.35,
		"settings_changed atualiza FOV base preservando offset de corrida"
	)
	GameSettings.fov = base_fov
	GameSettings.settings_changed.emit()

	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(65)
	t.check_near(player.camera.fov, base_fov, 0.25, "FOV dinâmico retorna suavemente à base ao parar (fov=%.2f°)" % player.camera.fov)

	# Landing dip respeita GameSettings.head_bob_enabled
	GameSettings.head_bob_enabled = true
	player.teleport_to(Vector3(base_xz.x, ground_y + 3.0, base_xz.y), 0.0)
	var min_dip_on: float = 0.0
	for _i: int in 55:
		await t.wait_physics_frames(1)
		min_dip_on = minf(min_dip_on, player.camera_rig.get_foot_landing_dip())
	t.check(min_dip_on < -0.015, "Pouso a pé aplica landing dip suave quando head_bob_enabled=true (dip=%.4f)" % min_dip_on)

	GameSettings.head_bob_enabled = false
	await t.wait_physics_frames(6)
	player.teleport_to(Vector3(base_xz.x, ground_y + 3.0, base_xz.y), 0.0)
	var max_abs_dip_off: float = 0.0
	for _i: int in 55:
		await t.wait_physics_frames(1)
		max_abs_dip_off = maxf(max_abs_dip_off, absf(player.camera_rig.get_foot_landing_dip()))
	t.check(max_abs_dip_off < 0.001, "Pouso a pé suprime landing dip quando head_bob_enabled=false (dip=%.4f)" % max_abs_dip_off)
	GameSettings.head_bob_enabled = true


static func _capture_terrain_and_pose_shots(t: TestRunner, world: ValleyWorld, player: PlayerController) -> void:
	var ramp: Dictionary = BikeFeelChecks._find_steep_open_slope(world)
	var low_pt: Vector2 = ramp["low"]
	var high_pt: Vector2 = ramp["high"]
	var dir_up: Vector2 = (high_pt - low_pt).normalized()
	var yaw_up: float = atan2(-dir_up.x, -dir_up.y)
	var yaw_down: float = wrapf(yaw_up + PI, -PI, PI)

	player.set_view_mode(true, true)

	# 1) Subindo rampa em 3ª pessoa
	player.teleport_to(Vector3(low_pt.x, world.height_at(low_pt.x, low_pt.y) + 0.06, low_pt.y), yaw_up)
	await t.wait_physics_frames(4)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	var max_up_pitch: float = -99.0
	for f: int in 42:
		await t.wait_physics_frames(1)
		max_up_pitch = maxf(max_up_pitch, player.locomotion.ground_pitch)
		if f == 34:
			player.camera_rig.pitch = deg_to_rad(2.0)
			player.set_camera_orbit_yaw(deg_to_rad(82.0))
			await t.wait_frames(3)
			await t.take_shot("foot_01_uphill_side")
			player.set_camera_orbit_yaw(0.0)
			player.camera_rig.pitch = -0.06
	t.check(max_up_pitch > deg_to_rad(5.0), "Terreno real em subida gera ground_pitch > 0 (max=%.1f°)" % rad_to_deg(max_up_pitch))

	# 2) Descendo rampa em 3ª pessoa
	player.teleport_to(Vector3(high_pt.x, world.height_at(high_pt.x, high_pt.y) + 0.06, high_pt.y), yaw_down)
	await t.wait_physics_frames(4)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	var min_down_pitch: float = 99.0
	for f: int in 42:
		await t.wait_physics_frames(1)
		min_down_pitch = minf(min_down_pitch, player.locomotion.ground_pitch)
		if f == 34:
			player.camera_rig.pitch = deg_to_rad(2.0)
			player.set_camera_orbit_yaw(deg_to_rad(-82.0))
			await t.wait_frames(3)
			await t.take_shot("foot_02_downhill_side")
			player.set_camera_orbit_yaw(0.0)
			player.camera_rig.pitch = -0.06
	t.check(min_down_pitch < deg_to_rad(-5.0), "Terreno real em descida gera ground_pitch < 0 (min=%.1f°)" % rad_to_deg(min_down_pitch))

	# 3) Parado (idle) relaxado em 3ª pessoa
	var idle_xz := Vector2(-12.0, 62.0)
	player.teleport_to(Vector3(idle_xz.x, world.height_at(idle_xz.x, idle_xz.y) + 0.06, idle_xz.y), 0.0)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(20)
	if player.avatar_rig != null:
		player.avatar_rig.idle_fidget.reset()
	player.camera_rig.pitch = deg_to_rad(-4.0)
	player.set_camera_orbit_yaw(deg_to_rad(148.0))
	await t.wait_frames(3)
	await t.take_shot("foot_03_idle_relaxed")

	# 4) No ar (salto em 3ª pessoa, vista lateral)
	player.set_camera_orbit_yaw(0.0)
	player.camera_rig.pitch = deg_to_rad(-2.0)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(10)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, true)
	await t.wait_physics_frames(2)
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(8)
	player.set_camera_orbit_yaw(deg_to_rad(78.0))
	await t.wait_frames(3)
	await t.take_shot("foot_04_midair_jump")
	player.set_camera_orbit_yaw(0.0)
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(20)
