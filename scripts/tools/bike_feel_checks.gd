class_name BikeFeelChecks
extends RefCounted
## Valida Game Feel I da bicicleta (#18): pitch real em subidas/descidas (incluindo cristas e encostas
## íngremes sem zerar em oscilações de on_floor), embalo gravitacional, coasting, nose dive, poeira,
## postura/IK do ciclista e resposta da câmera.


static func run_checks(t: TestRunner, session: GameSession) -> void:
	_check_slope_speed_math(t)

	var world: ValleyWorld = session.world
	var player: PlayerController = session.player
	var bike: BicycleController = session.bike
	var prev_head_bob: bool = GameSettings.head_bob_enabled
	var prev_tp: bool = player.is_third_person

	player.set_view_mode(true, true)
	player.mount_bike(bike)
	await t.wait_physics_frames(2)

	await _check_trail_descent_dust_and_momentum(t, session, world, player, bike)
	await _check_steep_offtrail_uphill_and_downhill(t, world, player, bike)
	await _check_coasting_and_brake_dive(t, world, player, bike)
	await _check_hop_camera_fov_and_accessories(t, world, player, bike)

	# Restaura estado limpo da sessão antes da pausa / guarda-roupa
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	player.set_camera_orbit_yaw(0.0)
	if player.current_state == PlayerController.PlayerState.RIDING_BIKE:
		player.dismount_bike()
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	session.lighting.set_time(1, 12.0)
	GameSettings.head_bob_enabled = prev_head_bob
	player.set_view_mode(prev_tp, true)
	bike.set_pannier_equipped(false)
	bike.set_delivery_cargo_visible(false)
	bike.global_position = Vector3(-9.5, world.height_at(-9.5, 56.0) + 0.05, 56.0)
	bike.global_rotation = Vector3.ZERO
	bike.forward_speed = 0.0
	bike.reset_physics_interpolation()
	await t.wait_physics_frames(4)


static func _check_slope_speed_math(t: TestRunner) -> void:
	var kin := BicycleKinematicsHelper.new()
	kin.has_ground_sample = true
	kin.in_bunny_hop = false

	var spd_flat: float = 0.0
	kin.slope_rad = 0.0
	for _i: int in 240:
		spd_flat = kin.compute_drive_speed(spd_flat, 1.0, false, 1.0 / 60.0, 9.5, 11.5, 18.0)

	var spd_down: float = 0.0
	kin.slope_rad = deg_to_rad(-16.0)
	for _i: int in 240:
		spd_down = kin.compute_drive_speed(spd_down, 1.0, false, 1.0 / 60.0, 9.5, 11.5, 18.0)

	var spd_up: float = 0.0
	kin.slope_rad = deg_to_rad(14.0)
	for _i: int in 240:
		spd_up = kin.compute_drive_speed(spd_up, 1.0, false, 1.0 / 60.0, 9.5, 11.5, 18.0)

	t.check(spd_down > spd_flat * 1.15 and spd_down <= 9.5 * 1.26, "Embalo em descida supera velocidade máxima plana (%.2f vs %.2f m/s)" % [spd_down, spd_flat])
	t.check(spd_up < spd_flat and spd_up > 5.0, "Subida aplica resistência leve sem travar a bicicleta (%.2f m/s)" % spd_up)

	# Coasting em descida conserva/ganha velocidade; em subida freia até 0 sem andar de ré
	var coast_down: float = 2.0
	kin.slope_rad = deg_to_rad(-10.0)
	for _i: int in 90:
		coast_down = kin.compute_drive_speed(coast_down, 0.0, false, 1.0 / 60.0, 9.5, 11.5, 18.0)
	t.check(coast_down > 3.5, "Coasting em descida ganha embalo gravitacional sem pedalar (%.2f m/s)" % coast_down)

	var coast_up: float = 3.0
	kin.slope_rad = deg_to_rad(12.0)
	for _i: int in 180:
		coast_up = kin.compute_drive_speed(coast_up, 0.0, false, 1.0 / 60.0, 9.5, 11.5, 18.0)
	t.check_near(coast_up, 0.0, 0.01, "Coasting em subida para suavemente em 0 sem recuar")


static func _check_trail_descent_dust_and_momentum(
	t: TestRunner, session: GameSession, world: ValleyWorld, player: PlayerController, bike: BicycleController
) -> void:
	# Descida contínua pela Trilha do Mirante (DIRT_ROAD)
	var top_pt := Vector2(60.0, -40.0)
	var bot_pt := Vector2(46.0, 3.0)
	var down_dir: Vector2 = (bot_pt - top_pt).normalized()
	var down_yaw: float = atan2(-down_dir.x, -down_dir.y)
	_place_bike(bike, world, top_pt, down_yaw, 3.0)
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	player.set_view_mode(true, true)
	await t.wait_physics_frames(4)

	var min_pitch: float = 99.0
	var max_settled_pitch: float = -99.0
	var max_float_err: float = 0.0
	var max_down_speed: float = 0.0
	var dust_seen_dry: bool = false
	var max_fov_seen: float = 0.0

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	for f: int in 140:
		await t.wait_physics_frames(1)
		var p: float = bike.get_visual_pitch()
		min_pitch = minf(min_pitch, p)
		max_down_speed = maxf(max_down_speed, bike.forward_speed)
		max_fov_seen = maxf(max_fov_seen, player.camera.fov)
		if bike.is_tire_dust_active():
			dust_seen_dry = true
		if f >= 20:
			max_settled_pitch = maxf(max_settled_pitch, p)
			if bike.has_ground_sample():
				max_float_err = maxf(max_float_err, absf(bike.bike_pivot.global_position.y - bike.get_last_mid_ground_y()))

	t.check(min_pitch < deg_to_rad(-2.4), "Descida na Trilha do Mirante inclina pitch negativo real (min=%.1f°)" % rad_to_deg(min_pitch))
	t.check(max_settled_pitch < deg_to_rad(-1.2), "Pitch na descida não zera para horizontal entre células do terreno (pior=%.1f°)" % rad_to_deg(max_settled_pitch))
	t.check(max_float_err < 0.14, "Rodas permanecem assentadas na descida sem flutuar (erro max=%.3f m)" % max_float_err)
	t.check(max_down_speed > 8.4, "Bicicleta embala com fluidez na descida da trilha (spd max=%.2f m/s)" % max_down_speed)
	t.check(dust_seen_dry, "Poeira dos pneus ativa em DIRT_ROAD em dia seco em velocidade")
	t.check(max_fov_seen > GameSettings.fov + 1.5, "FOV dinâmico da câmera amplia em velocidade na descida (%.1f° -> %.1f°)" % [GameSettings.fov, max_fov_seen])

	# Chuva deve desligar poeira dos pneus
	session.weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	await t.wait_physics_frames(4)
	t.check(not bike.is_tire_dust_active(), "Poeira dos pneus desliga na chuva")
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)


static func _check_steep_offtrail_uphill_and_downhill(
	t: TestRunner, world: ValleyWorld, player: PlayerController, bike: BicycleController
) -> void:
	# Encontra encosta aberta e íngreme (> 10°) perto do Mirante / margem sem árvores no caminho
	var ramp: Dictionary = _find_steep_open_slope(world)
	var low_pt: Vector2 = ramp["low"]
	var high_pt: Vector2 = ramp["high"]
	var dir_up: Vector2 = (high_pt - low_pt).normalized()
	var yaw_up: float = atan2(-dir_up.x, -dir_up.y)
	var yaw_down: float = wrapf(yaw_up + PI, -PI, PI)

	# 1) Subida íngreme fora da trilha + foto lateral no meio da rampa + postura do piloto + IK
	_place_bike(bike, world, low_pt, yaw_up, 2.0)
	player.set_view_mode(true, true)
	await t.wait_physics_frames(4)

	var max_up_pitch: float = -99.0
	var min_settled_up: float = 99.0
	var up_slope_frames: int = 0
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	for f: int in 36:
		await t.wait_physics_frames(1)
		max_up_pitch = maxf(max_up_pitch, bike.get_visual_pitch())
		if f >= 12 and bike.get_slope_rad() > deg_to_rad(6.0):
			up_slope_frames += 1
			min_settled_up = minf(min_settled_up, bike.get_visual_pitch())
		if f == 22:
			player.camera_rig.pitch = deg_to_rad(5.0)
			player.set_camera_orbit_yaw(deg_to_rad(86.0))
			await t.wait_frames(3)
			await t.take_shot("drive_15_bike_uphill_side")
			player.camera_rig.pitch = -0.06
			player.set_camera_orbit_yaw(0.0)

	var up_torso_rot_x: float = player.avatar_rig.torso_pivot.rotation.x
	var up_torso_pos_z: float = player.avatar_rig.torso_pivot.position.z
	_check_ik_coupling(t, player, bike, "subida íngreme")

	t.check(up_slope_frames >= 10 and max_up_pitch > deg_to_rad(6.0), "Encosta íngreme em subida gera pitch pronunciado (max=%.1f°, frames=%d)" % [rad_to_deg(max_up_pitch), up_slope_frames])
	t.check(min_settled_up > deg_to_rad(4.5), "Subida íngreme mantém pitch contínuo sem cair para 0° (min=%.1f°)" % rad_to_deg(min_settled_up))

	# 2) Descida íngreme fora da trilha + foto lateral no meio da descida + postura defensiva do piloto
	_place_bike(bike, world, high_pt, yaw_down, 2.0)
	await t.wait_physics_frames(4)

	var min_down_pitch: float = 99.0
	var max_settled_down: float = -99.0
	var down_slope_frames: int = 0
	var down_float_err: float = 0.0
	var peak_steep_down_speed: float = 0.0
	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	for f: int in 36:
		await t.wait_physics_frames(1)
		min_down_pitch = minf(min_down_pitch, bike.get_visual_pitch())
		peak_steep_down_speed = maxf(peak_steep_down_speed, bike.forward_speed)
		if f >= 16 and bike.get_slope_rad() < deg_to_rad(-7.0):
			down_slope_frames += 1
			max_settled_down = maxf(max_settled_down, bike.get_visual_pitch())
			if bike.has_ground_sample():
				down_float_err = maxf(down_float_err, absf(bike.bike_pivot.global_position.y - bike.get_last_mid_ground_y()))
		if f == 22:
			player.camera_rig.pitch = deg_to_rad(5.0)
			player.set_camera_orbit_yaw(deg_to_rad(-78.0))
			await t.wait_frames(3)
			await t.take_shot("drive_16_bike_downhill_side")
			player.camera_rig.pitch = -0.06
			player.set_camera_orbit_yaw(0.0)

	var down_torso_rot_x: float = player.avatar_rig.torso_pivot.rotation.x
	var down_torso_pos_z: float = player.avatar_rig.torso_pivot.position.z
	_check_ik_coupling(t, player, bike, "descida íngreme")

	t.check(down_slope_frames >= 10 and min_down_pitch < deg_to_rad(-6.0), "Encosta íngreme em descida inclina pitch negativo real (min=%.1f°, frames=%d)" % [rad_to_deg(min_down_pitch), down_slope_frames])
	t.check(max_settled_down < deg_to_rad(-4.5), "Descida íngreme mantém pitch contínuo sem oscilar para 0° (pior=%.1f°)" % rad_to_deg(max_settled_down))
	t.check(peak_steep_down_speed > 6.5, "Descida íngreme embala com segurança (spd=%.2f m/s)" % peak_steep_down_speed)
	t.check(down_float_err < 0.14, "Encosta íngreme em descida mantém pneus no chão (erro max=%.3f m)" % down_float_err)
	t.check(
		up_torso_rot_x < down_torso_rot_x - 0.05 and down_torso_pos_z > up_torso_pos_z + 0.03,
		"Piloto inclina tronco à frente na subida (%.2f rad) e recua quadril na descida (%.2f rad)" % [up_torso_rot_x, down_torso_rot_x]
	)

	# 3) Foto lateral estacionada com pezinho apoiado
	player.set_simulated_input(true, Vector2.ZERO, false, true, false)
	await t.wait_physics_frames(20)
	player.dismount_bike()
	await t.wait_physics_frames(30)
	var cam_xz := Vector2(bike.global_position.x + 2.6, bike.global_position.z + 1.8)
	var cam_y: float = world.height_at(cam_xz.x, cam_xz.y) + 0.05
	var to_bike: Vector3 = (bike.global_position + Vector3(0.0, 0.55, 0.0)) - Vector3(cam_xz.x, cam_y + PlayerCameraRig.EYE_HEIGHT_FOOT, cam_xz.y)
	player.teleport_to(Vector3(cam_xz.x, cam_y, cam_xz.y), atan2(-to_bike.x, -to_bike.z))
	player.set_view_mode(false, true)
	player.camera_rig.pitch = clampf(atan2(to_bike.y, Vector2(to_bike.x, to_bike.z).length()), -1.0, 1.0)
	player.camera_rig.apply_angles(player.current_state, false)
	await t.wait_frames(3)
	await t.take_shot("drive_17_bike_parked_side")
	player.camera_rig.pitch = -0.06
	player.set_view_mode(true, true)
	player.mount_bike(bike)
	await t.wait_physics_frames(2)


static func _check_coasting_and_brake_dive(
	t: TestRunner, world: ValleyWorld, player: PlayerController, bike: BicycleController
) -> void:
	# Pista plana na alameda Sul -> Norte
	_place_bike(bike, world, Vector2(-10.0, 62.0), 0.0, 0.0)
	await t.wait_physics_frames(3)

	player.set_simulated_input(true, Vector2(0.0, 1.0), false, false, false)
	await t.wait_physics_frames(55)
	var effort_pedaling: float = bike.get_pedal_effort()
	var crank_prev: float = bike.get_crank_angle()
	await t.wait_physics_frames(2)
	var sway_delta: float = absf(bike.get_crank_angle() - crank_prev)
	t.check(effort_pedaling > 0.75 and sway_delta > 0.01, "Pedalando mantém pedal_effort alto (%.2f) com pedivela girando" % effort_pedaling)

	# Solta W: coasting deve suavizar pedal_effort (não cair instantaneamente para 0) e nivelar pedivela
	player.set_simulated_input(true, Vector2.ZERO, false, false, false)
	await t.wait_physics_frames(2)
	var effort_2f: float = bike.get_pedal_effort()
	await t.wait_physics_frames(48)
	var effort_settled: float = bike.get_pedal_effort()
	var crank_horiz_err: float = absf(absf(wrapf(bike.get_crank_angle(), -PI, PI)) - PI * 0.5)
	t.check(effort_2f > 0.45, "Coasting suaviza pedal_effort sem corte brusco em 1 frame (2f=%.2f)" % effort_2f)
	t.check(effort_settled < 0.08, "Coasting decai pedal_effort suavemente até ~0 (settled=%.2f)" % effort_settled)
	t.check(crank_horiz_err < 0.16, "Pedivela retorna gradualmente para posição neutra horizontal (erro=%.2f rad)" % crank_horiz_err)

	# Nose dive ao frear forte (S em velocidade)
	_place_bike(bike, world, Vector2(-10.0, 62.0), 0.0, 8.5)
	await t.wait_physics_frames(4)
	var pitch_before_brake: float = bike.get_visual_pitch()
	player.set_simulated_input(true, Vector2(0.0, -1.0), false, true, false)
	var min_brake_pitch: float = 99.0
	for _bf: int in 14:
		await t.wait_physics_frames(1)
		min_brake_pitch = minf(min_brake_pitch, bike.get_visual_pitch())
	t.check(
		min_brake_pitch < pitch_before_brake - deg_to_rad(1.0),
		"Frear forte em velocidade gera nose dive sutil (%.1f° -> %.1f°)" % [rad_to_deg(pitch_before_brake), rad_to_deg(min_brake_pitch)]
	)


static func _check_hop_camera_fov_and_accessories(
	t: TestRunner, world: ValleyWorld, player: PlayerController, bike: BicycleController
) -> void:
	_place_bike(bike, world, Vector2(-10.0, 56.0), 0.0, 6.0)
	bike.set_pannier_equipped(true)
	bike.set_delivery_cargo_visible(true)
	await t.wait_physics_frames(3)

	# Acessórios permanecem acoplados ao BikePivot/ForkPivot
	t.check(
		bike.cargo_crate_mesh.get_parent() == bike.bike_pivot
		and bike.pannier_nodes.size() >= 2
		and bike.pannier_nodes[0].get_parent() == bike.fork_pivot,
		"Acessórios (caixote e alforje/cestinha) acompanham BikePivot e ForkPivot no novo pitch/lean"
	)

	# Resposta de pouso na câmera respeitando GameSettings.head_bob_enabled
	GameSettings.head_bob_enabled = true
	player.set_simulated_input(true, Vector2(0.0, 0.8), false, false, true)
	await t.wait_physics_frames(2)
	player.set_simulated_input(true, Vector2(0.0, 0.8), false, false, false)
	var peak_squat: float = 0.0
	var min_dip_on: float = 0.0
	for _f: int in 42:
		await t.wait_physics_frames(1)
		peak_squat = maxf(peak_squat, bike.get_landing_squat())
		min_dip_on = minf(min_dip_on, player.camera_rig._bike_landing_dip)
	t.check(peak_squat > 0.025, "Pouso do bunny hop gera compressão elástica real (_landing_squat=%.3f)" % peak_squat)
	t.check(min_dip_on < -0.004, "Câmera reage ao pouso quando head_bob_enabled=true (dip=%.4f)" % min_dip_on)

	GameSettings.head_bob_enabled = false
	await t.wait_physics_frames(46)
	player.set_simulated_input(true, Vector2(0.0, 0.8), false, false, true)
	await t.wait_physics_frames(2)
	player.set_simulated_input(true, Vector2(0.0, 0.8), false, false, false)
	var max_abs_dip_off: float = 0.0
	for _f: int in 42:
		await t.wait_physics_frames(1)
		max_abs_dip_off = maxf(max_abs_dip_off, absf(player.camera_rig._bike_landing_dip))
	t.check(max_abs_dip_off < 0.001, "Câmera suprime impulso de pouso quando head_bob_enabled=false (dip=%.4f)" % max_abs_dip_off)


static func _check_ik_coupling(t: TestRunner, player: PlayerController, bike: BicycleController, label: String) -> void:
	var rig: PlayerAvatarRig = player.avatar_rig
	var l_elbow_pos: Vector3 = rig.left_elbow_pivot.global_position
	var l_hand_world: Vector3 = l_elbow_pos - rig.left_elbow_pivot.global_transform.basis.y.normalized() * PlayerAvatarRig.ARM_LOWER_LEN
	var l_grip_err: float = l_hand_world.distance_to(bike.get_left_grip_world())
	var l_knee_pos: Vector3 = rig.left_knee_pivot.global_position
	var l_foot_world: Vector3 = l_knee_pos - rig.left_knee_pivot.global_transform.basis.y.normalized() * PlayerAvatarRig.LEG_LOWER_LEN
	var l_pedal_err: float = l_foot_world.distance_to(bike.get_left_pedal_world())
	t.check(l_grip_err < 0.05, "Mão esquerda acoplada à manopla em %s (erro=%.3f m)" % [label, l_grip_err])
	t.check(l_pedal_err < 0.08, "Pé esquerdo acoplado ao pedal em %s (erro=%.3f m)" % [label, l_pedal_err])


static func _place_bike(bike: BicycleController, world: ValleyWorld, xz: Vector2, yaw: float, speed: float) -> void:
	bike.global_position = Vector3(xz.x, world.height_at(xz.x, xz.y) + 0.06, xz.y)
	bike.global_rotation = Vector3(0.0, yaw, 0.0)
	bike.forward_speed = speed
	bike.reset_physics_interpolation()


static func _find_steep_open_slope(world: ValleyWorld) -> Dictionary:
	# Candidatos limpos ao longo das margens abertas do riacho e encosta do Mirante (sem árvores/água)
	var candidates: Array[Array] = [
		[Vector2(17.5, 26.0), Vector2(8.5, 26.0)],
		[Vector2(36.5, 22.0), Vector2(43.2, 22.0)],
		[Vector2(28.0, -26.0), Vector2(38.0, -26.0)],
		[Vector2(50.0, -40.0), Vector2(62.0, -47.0)],
	]
	var best_pair: Array = candidates[0]
	var best_dy: float = -1.0
	for pair: Array in candidates:
		var a: Vector2 = pair[0]
		var b: Vector2 = pair[1]
		var ha: float = world.height_at(a.x, a.y)
		var hb: float = world.height_at(b.x, b.y)
		if minf(ha, hb) < ValleyLayout.WATER_Y + 0.65:
			continue
		var dy: float = absf(hb - ha)
		if dy > best_dy:
			best_dy = dy
			best_pair = pair
	var p0: Vector2 = best_pair[0]
	var p1: Vector2 = best_pair[1]
	if world.height_at(p0.x, p0.y) > world.height_at(p1.x, p1.y):
		return {"low": p1, "high": p0}
	return {"low": p0, "high": p1}
