class_name PlayerSeatHelper
extends RefCounted
## Gerencia transições e passo físico do jogador em assentos (bicicleta, carro e RelaxSpot).


static func begin_mount(
	player: PlayerController, veh: Node3D, bind_method: StringName, next_state: PlayerController.PlayerState
) -> void:
	if veh.has_method(bind_method):
		veh.call(bind_method, player)
	if veh is CollisionObject3D and player.camera_spring != null:
		player.camera_spring.add_excluded_object((veh as CollisionObject3D).get_rid())
	player.camera_rig.reset_orbit()
	player.enter_state(next_state)


static func finish_dismount(player: PlayerController, veh: Node3D, bind_method: StringName) -> void:
	var exit_pos: Vector3 = StepClimbHelper.find_safe_exit_position(player.get_world_3d(), veh)
	var exit_yaw: float = veh.global_rotation.y
	if veh.has_method(bind_method):
		veh.call(bind_method, null)
	if veh is CollisionObject3D and player.camera_spring != null:
		player.camera_spring.remove_excluded_object((veh as CollisionObject3D).get_rid())
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.teleport_to(exit_pos, exit_yaw)


static func sit_in_relax_spot(player: PlayerController, spot: RelaxSpot) -> bool:
	if spot == null or player.current_state != PlayerController.PlayerState.ON_FOOT or not spot.can_interact(player):
		return false
	player.active_relax_spot = spot
	spot.set_occupant(player)
	if player.camera_spring != null:
		for rid: RID in spot.get_collision_rids():
			player.camera_spring.add_excluded_object(rid)
	player.enter_state(PlayerController.PlayerState.SITTING_RELAX)
	player.teleport_to(spot.get_seat_world_position(), spot.get_seat_world_yaw())
	player.camera_rig.configure_target(player.current_state, player.is_third_person, true, 0.0, spot.spot_kind)
	player.reset_physics_interpolation()
	if player.camera_pivot != null:
		player.camera_pivot.reset_physics_interpolation()
	if player.camera != null:
		player.camera.reset_physics_interpolation()
	return true


static func stand_up_from_relax_spot(player: PlayerController) -> bool:
	if player.current_state != PlayerController.PlayerState.SITTING_RELAX:
		return false
	var spot: RelaxSpot = player.active_relax_spot
	var exit_pos: Vector3 = player.global_position + Vector3(0.0, 0.1, -0.85)
	var exit_yaw: float = player.global_rotation.y
	if spot != null and is_instance_valid(spot):
		exit_pos = spot.get_safe_exit_position(player.get_world_3d())
		exit_yaw = spot.get_seat_world_yaw()
		spot.set_occupant(null)
		if player.camera_spring != null:
			for rid: RID in spot.get_collision_rids():
				player.camera_spring.remove_excluded_object(rid)
	player.active_relax_spot = null
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.teleport_to(exit_pos, exit_yaw)
	return true


static func step_riding_bike(
	player: PlayerController, delta: float, move_in: Vector2, braking: bool, hop_pressed: bool
) -> void:
	var active_bike: Node3D = player.active_bike
	if active_bike is BicycleController:
		var bike: BicycleController = active_bike as BicycleController
		bike.drive_step(
			move_in.y, -move_in.x, braking, delta, player.surface_mask, player.needs.movement_speed_multiplier(), hop_pressed
		)
		player.global_position = bike.global_position
		player.global_rotation = Vector3(0.0, bike.global_rotation.y, 0.0)
		if player.avatar_rig != null:
			player.avatar_rig.update_riding_bike(
				delta, bike.get_bike_pivot_world_transform(), bike.get_rider_seat_world(),
				bike.get_left_grip_world(), bike.get_right_grip_world(),
				bike.get_left_pedal_world(), bike.get_right_pedal_world(),
				player.camera_rig.orbit_yaw, player.camera_rig.pitch,
				bike.get_pedal_effort(), bike.get_crank_angle(),
				bike.get_visual_pitch(), bike.get_landing_squat()
			)
	elif active_bike.has_method(&"drive_step"):
		active_bike.call(
			&"drive_step", move_in.y, -move_in.x, braking, delta, player.surface_mask, player.needs.movement_speed_multiplier()
		)
		player.global_position = active_bike.global_position
		player.global_rotation = Vector3(0.0, active_bike.global_rotation.y, 0.0)


static func step_driving_vehicle(
	player: PlayerController, delta: float, move_in: Vector2, braking: bool
) -> void:
	var active_vehicle: Node3D = player.active_vehicle
	if active_vehicle.has_method(&"drive_step"):
		active_vehicle.call(&"drive_step", move_in.y, -move_in.x, braking, delta, player.surface_mask)
	var seat: Node3D = active_vehicle.get_node_or_null("SeatAnchor") as Node3D
	if seat != null:
		player.global_position = seat.global_position
		player.global_rotation = Vector3(0.0, active_vehicle.global_rotation.y, 0.0)


static func step_sitting_relax(player: PlayerController, delta: float) -> void:
	var spot: RelaxSpot = player.active_relax_spot
	player.global_position = spot.get_seat_world_position()
	var seat_yaw: float = spot.get_seat_world_yaw()
	player.rotation.y = seat_yaw
	if player.avatar_rig != null:
		player.avatar_rig.update_sitting_relax(
			delta, spot.spot_kind, spot.get_current_sway(),
			player.camera_rig.pitch, player.camera_rig.orbit_yaw, player.is_third_person
		)
	var day_sec: float = maxf(GameSettings.day_duration_seconds, 60.0)
	var d_hours: float = (delta / day_sec) * 24.0
	player.needs.step(d_hours, &"resting", false, player.is_raining, player.near_campfire or spot.warmth_bonus, player.get_rain_protection())
	player.needs.comfort = clampf(player.needs.comfort + spot.comfort_rate * d_hours, 0.0, NeedsSimulator.MAX_VALUE)


static func step_fishing(player: PlayerController, delta: float) -> void:
	player.velocity = Vector3.ZERO
	var rod_lift: float = 0.0
	if player.active_fishing != null and is_instance_valid(player.active_fishing) and player.active_fishing.has_method(&"get_avatar_rod_lift"):
		rod_lift = float(player.active_fishing.call(&"get_avatar_rod_lift"))
	if player.avatar_rig != null:
		player.avatar_rig.update_fishing(
			delta, rod_lift, player.camera_rig.pitch, player.camera_rig.orbit_yaw, player.is_third_person
		)
	var day_sec: float = maxf(GameSettings.day_duration_seconds, 60.0)
	var d_hours: float = (delta / day_sec) * 24.0
	player.needs.step(d_hours, &"resting", false, player.is_raining, player.near_campfire, player.get_rain_protection())


static func step_camera(
	player: PlayerController, delta: float, step_smooth_y: float, bike_pitch: float, relax_sway: float
) -> void:
	var veh_moving: bool = false
	var bike_speed: float = 0.0
	var bike_squat: float = 0.0
	var bike_ground_off: float = 0.0
	if player.current_state == PlayerController.PlayerState.RIDING_BIKE and player.active_bike is BicycleController:
		var bike: BicycleController = player.active_bike as BicycleController
		bike_speed = bike.forward_speed
		veh_moving = absf(bike_speed) > 1.0
		bike_squat = bike.get_landing_squat()
		bike_ground_off = bike.get_visual_ground_y()
	elif player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE and player.active_vehicle is VehicleController:
		veh_moving = (player.active_vehicle as VehicleController).linear_velocity.length() > 1.5

	player.camera_rig.step(
		delta, player.current_state, player.is_third_person, step_smooth_y, veh_moving,
		player.has_open_ui_menu(), player.is_on_floor(), Vector2(player.velocity.x, player.velocity.z).length(),
		player.avatar_rig.gait_phase if player.avatar_rig != null else 0.0,
		bike_pitch, relax_sway, bike_speed, bike_squat, bike_ground_off,
		player.is_sprinting_on_foot()
	)


static func apply_exit_state(player: PlayerController, prev: PlayerController.PlayerState) -> void:
	if (
		prev == PlayerController.PlayerState.RIDING_BIKE
		or prev == PlayerController.PlayerState.DRIVING_VEHICLE
		or prev == PlayerController.PlayerState.SITTING_RELAX
		or prev == PlayerController.PlayerState.FISHING
	):
		player.collision_layer = PlayerController.DEFAULT_LAYER
		player.collision_mask = PlayerController.DEFAULT_MASK
		player.camera_rig.reset_orbit()
		if prev == PlayerController.PlayerState.FISHING:
			player.active_fishing = null
		if prev == PlayerController.PlayerState.SITTING_RELAX and player.active_relax_spot != null and is_instance_valid(player.active_relax_spot):
			player.active_relax_spot.set_occupant(null)
			if player.camera_spring != null:
				for rid: RID in player.active_relax_spot.get_collision_rids():
					player.camera_spring.remove_excluded_object(rid)
			player.active_relax_spot = null
		if player.visual_root != null:
			player.visual_root.visible = true
			player.visual_root.position = Vector3.ZERO
		if player.avatar_rig != null:
			player.avatar_rig.reset_neutral_pose()
	elif prev == PlayerController.PlayerState.CAMP_SHELTER:
		player.is_sheltered = false
		GameSettings.set_ambience_sheltered(false)


static func apply_enter_state(
	player: PlayerController, next: PlayerController.PlayerState, bike_pitch: float, relax_kind: StringName
) -> void:
	match next:
		PlayerController.PlayerState.ON_FOOT:
			player.collision_layer = PlayerController.DEFAULT_LAYER
			player.collision_mask = PlayerController.DEFAULT_MASK
			player.is_third_person = player.foot_prefers_third_person
			if player.visual_root != null:
				player.visual_root.visible = true
			if player.avatar_rig != null:
				player.avatar_rig.reset_neutral_pose()
		PlayerController.PlayerState.RIDING_BIKE, PlayerController.PlayerState.SITTING_RELAX:
			player.collision_layer = 0
			player.collision_mask = 0
			player.velocity = Vector3.ZERO
			if next == PlayerController.PlayerState.RIDING_BIKE:
				player.is_third_person = player.vehicle_prefers_third_person
			if player.visual_root != null:
				player.visual_root.visible = true
				player.visual_root.position = Vector3.ZERO
		PlayerController.PlayerState.DRIVING_VEHICLE:
			player.collision_layer = 0
			player.collision_mask = 0
			player.velocity = Vector3.ZERO
			player.is_third_person = player.vehicle_prefers_third_person
			if player.visual_root != null:
				player.visual_root.visible = false
		PlayerController.PlayerState.CAMP_SHELTER:
			player.collision_layer = 0
			player.collision_mask = 0
			player.velocity = Vector3.ZERO
			player.is_sheltered = true
			player.is_third_person = false
			GameSettings.set_ambience_sheltered(true)
		PlayerController.PlayerState.CAMERA_MODE:
			player.is_third_person = false
		PlayerController.PlayerState.FISHING:
			player.collision_layer = PlayerController.DEFAULT_LAYER
			player.collision_mask = PlayerController.DEFAULT_MASK
			player.velocity = Vector3.ZERO
			player.is_third_person = player.foot_prefers_third_person
			if player.visual_root != null:
				player.visual_root.visible = true
				player.visual_root.position = Vector3.ZERO
		PlayerController.PlayerState.UI_MENU:
			player.velocity = Vector3.ZERO
	player.camera_rig.configure_target(next, player.is_third_person, true, bike_pitch, relax_kind)
	player.reset_physics_interpolation()
