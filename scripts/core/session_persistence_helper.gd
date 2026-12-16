class_name SessionPersistenceHelper
extends RefCounted
## Serializa e restaura o estado completo da GameSession preservando compatibilidade com saves anteriores.


static func serialize(session: GameSession) -> Dictionary[String, Variant]:
	var owned_vehicles: Array[String] = ["bicycle"]
	if session.village_manager.old_car_owned:
		owned_vehicles.append("old_car")

	var car_pos: Array[float] = [-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0]
	var car_yaw: float = -PI * 0.5
	var car_fuel: float = 0.0
	if session.old_car != null and is_instance_valid(session.old_car):
		car_pos = [
			session.old_car.global_position.x,
			session.old_car.global_position.y,
			session.old_car.global_position.z,
		]
		car_yaw = session.old_car.global_rotation.y
		car_fuel = session.old_car.fuel.fuel_liters

	var camp_dict: Dictionary[String, Variant] = {}
	if session.camp_manager.active_tent != null and is_instance_valid(session.camp_manager.active_tent):
		var tp: Vector3 = session.camp_manager.active_tent.global_position
		camp_dict["tent"] = {
			"pos": [tp.x, tp.z],
			"yaw": session.camp_manager.active_tent.global_rotation.y,
			"tier": session.camp_manager.active_tent.tent_tier,
		}
	if session.camp_manager.active_stove != null and is_instance_valid(session.camp_manager.active_stove):
		var sp: Vector3 = session.camp_manager.active_stove.global_position
		camp_dict["stove"] = {
			"pos": [sp.x, sp.z],
			"yaw": session.camp_manager.active_stove.global_rotation.y,
		}
	var extra_props: Array[Dictionary] = session.camp_manager.serialize_extra_props()
	if not extra_props.is_empty():
		camp_dict["extra_props"] = extra_props

	var p_pos: Vector3 = session.player.global_position
	var p_yaw: float = session.player.get_aim_yaw()
	if (
		session.player.current_state == PlayerController.PlayerState.SITTING_RELAX
		and session.player.active_relax_spot != null
		and is_instance_valid(session.player.active_relax_spot)
	):
		p_pos = session.player.active_relax_spot.get_safe_exit_position(session.player.get_world_3d())
		p_yaw = session.player.active_relax_spot.get_seat_world_yaw()

	var unlocked_list: Array[String] = []
	for cid: StringName in session.player.unlocked_cosmetics:
		unlocked_list.append(String(cid))

	var state: Dictionary[String, Variant] = {
		"version": SaveSystem.SCHEMA_VERSION,
		"day": session.lighting.day_count,
		"hour": session.lighting.hour,
		"weather": String(session.weather.get_weather_id()),
		"forecast_seed": (
			session.weather.forecast.base_seed
			if session.weather.forecast != null
			else WeatherForecast.DEFAULT_SEED
		),
		"money": session.player.needs.money,
		"needs": {
			"hunger": session.player.needs.hunger,
			"energy": session.player.needs.energy,
			"comfort": session.player.needs.comfort,
		},
		"player": {
			"position": [p_pos.x, p_pos.y, p_pos.z],
			"yaw": p_yaw,
			"state": "ON_FOOT",
		},
		"bicycle": {
			"position": [
				session.bike.global_position.x,
				session.bike.global_position.y,
				session.bike.global_position.z,
			],
			"yaw": session.bike.global_rotation.y,
		},
		"bike_upgrades": {
			"pannier": session.village_manager.bike_pannier_owned,
		},
		"vehicles": {
			"owned": owned_vehicles,
			"active": "old_car" if session.village_manager.old_car_owned else "bicycle",
			"fuel": car_fuel,
			"car_position": car_pos,
			"car_yaw": car_yaw,
		},
		"inventory": session.player.inventory.to_dict(),
		"appearance": {
			"data": (
				session.player.appearance.to_dict()
				if session.player.appearance != null
				else AvatarAppearanceData.create_default().to_dict()
			),
			"unlocked_cosmetics": unlocked_list,
		},
		"camp": camp_dict,
		"jobs": session.village_manager.job_board.to_dict(),
		"forage": session.forage_manager.to_dict() if session.forage_manager != null else {},
		"vibetube": session.clip_capture.simulator.to_dict(),
		"journal": session.journal.to_dict(),
		"social": session.visitor_manager.to_dict() if session.visitor_manager != null else {},
	}
	return state


static func apply(session: GameSession, state: Dictionary[String, Variant]) -> void:
	if session.camp_manager != null:
		session.camp_manager.cancel_tripod_recording("")
	if session.fishing_controller != null:
		session.fishing_controller.cancel_fishing()

	var fseed: int = maxi(1, int(state.get("forecast_seed", WeatherForecast.DEFAULT_SEED)))
	session.weather.set_forecast_seed(fseed)
	session.lighting.set_time(int(state.get("day", 1)), float(state.get("hour", 8.0)))
	session.weather.set_weather_by_id(StringName(String(state.get("weather", "clear"))), true)
	session.weather.mark_forecast_block_synced()
	session.sync_announced_day(session.lighting.day_count)

	var raw_journal: Variant = state.get("journal", {})
	if raw_journal is Dictionary:
		session.journal.from_dict(raw_journal as Dictionary)
	else:
		session.journal.clear()

	var raw_needs: Variant = state.get("needs", {})
	if raw_needs is Dictionary:
		session.player.needs.from_dict(raw_needs as Dictionary)
	session.player.needs.money = maxi(0, int(state.get("money", session.player.needs.money)))

	var raw_inv: Variant = state.get("inventory", {})
	if raw_inv is Dictionary and not (raw_inv as Dictionary).is_empty():
		session.player.inventory.from_dict(raw_inv as Dictionary)

	var raw_player: Variant = state.get("player", {})
	if raw_player is Dictionary:
		var pd: Dictionary = raw_player as Dictionary
		var p_arr: Array = pd.get("position", [
			session.player.global_position.x,
			session.player.global_position.y,
			session.player.global_position.z,
		])
		if p_arr.size() >= 3:
			session.player.teleport_to(
				Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])),
				float(pd.get("yaw", 0.0))
			)

	var raw_bike: Variant = state.get("bicycle", {})
	if raw_bike is Dictionary and session.bike != null:
		var bd: Dictionary = raw_bike as Dictionary
		var b_arr: Array = bd.get("position", [])
		if b_arr.size() >= 3:
			session.bike.global_position = Vector3(float(b_arr[0]), float(b_arr[1]), float(b_arr[2]))
			session.bike.global_rotation = Vector3(0.0, float(bd.get("yaw", 0.0)), 0.0)
			session.bike.reset_physics_interpolation()

	var raw_veh: Variant = state.get("vehicles", {})
	if raw_veh is Dictionary:
		var vd: Dictionary = raw_veh as Dictionary
		var owned_arr: Array = vd.get("owned", [])
		var has_car: bool = owned_arr.has("old_car")
		session.village_manager.set_old_car_owned_from_save(has_car)
		if has_car:
			var cp_arr: Array = vd.get("car_position", [-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0])
			var cpos := (
				Vector3(float(cp_arr[0]), float(cp_arr[1]), float(cp_arr[2]))
				if cp_arr.size() >= 3
				else Vector3(-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0)
			)
			var car: VehicleController = session.spawn_old_car(cpos, float(vd.get("car_yaw", -PI * 0.5)))
			car.fuel.fuel_liters = clampf(float(vd.get("fuel", car.fuel.capacity_liters)), 0.0, car.fuel.capacity_liters)

	var raw_bu: Variant = state.get("bike_upgrades", {})
	var has_pannier: bool = (raw_bu is Dictionary) and bool((raw_bu as Dictionary).get("pannier", false))
	session.village_manager.set_bike_pannier_owned_from_save(has_pannier)
	if session.bike != null:
		session.bike.set_pannier_equipped(has_pannier)
	if has_pannier or session.village_manager.old_car_owned:
		session.player.inventory.set_capacity(maxi(24, session.player.inventory.max_units))

	_apply_appearance(session, state.get("appearance", null))

	var raw_jobs: Variant = state.get("jobs", {})
	if raw_jobs is Dictionary:
		session.village_manager.job_board.from_dict(raw_jobs as Dictionary)
	if session.job_props != null:
		session.job_props.sync_to_job_state()

	if session.forage_manager != null:
		var raw_forage: Variant = state.get("forage", {})
		var is_rain: bool = session.weather != null and session.weather.current_weather == WeatherSystem.WeatherKind.RAIN
		session.forage_manager.from_dict(
			raw_forage as Dictionary if raw_forage is Dictionary else {},
			session.lighting.day_count,
			is_rain
		)

	var raw_vt: Variant = state.get("vibetube", {})
	if raw_vt is Dictionary:
		session.clip_capture.simulator.from_dict(raw_vt as Dictionary)
		session.clip_capture.sync_sequence_from_simulator()
		if session.hud != null:
			session.hud.set_morning_badge(session.clip_capture.simulator.has_unseen_morning_summary())

	var raw_camp: Variant = state.get("camp", {})
	if raw_camp is Dictionary:
		var cd: Dictionary = raw_camp as Dictionary
		if cd.has("tent") and cd["tent"] is Dictionary:
			var td: Dictionary = cd["tent"] as Dictionary
			var tpos: Array = td.get("pos", [])
			var t_tier: int = int(td.get("tier", 0))
			if tpos.size() >= 2 and session.camp_manager.active_tent == null:
				session.player.inventory.add_item(&"tent_igloo" if t_tier >= 1 else &"tent", 1)
				session.camp_manager.place_at(&"tent", Vector2(float(tpos[0]), float(tpos[1])), float(td.get("yaw", 0.0)))
		if cd.has("stove") and cd["stove"] is Dictionary:
			var sd: Dictionary = cd["stove"] as Dictionary
			var spos: Array = sd.get("pos", [])
			if spos.size() >= 2 and session.camp_manager.active_stove == null:
				session.player.inventory.add_item(&"camp_stove", 1)
				session.camp_manager.place_at(&"camp_stove", Vector2(float(spos[0]), float(spos[1])), float(sd.get("yaw", 0.0)))
		var raw_ep: Variant = cd.get("extra_props", [])
		if raw_ep is Array:
			session.camp_manager.restore_extra_props(raw_ep as Array)
		else:
			session.camp_manager.clear_extra_props()
	elif session.camp_manager != null:
		session.camp_manager.clear_extra_props()

	if session.visitor_manager != null:
		var raw_social: Variant = state.get("social", {})
		session.visitor_manager.from_dict(raw_social as Dictionary if raw_social is Dictionary else {})


static func _apply_appearance(session: GameSession, raw_app: Variant) -> void:
	session.player.unlocked_cosmetics = AvatarCosmeticsHelper.default_unlocked()
	if not (raw_app is Dictionary) or (raw_app as Dictionary).is_empty():
		session.player.apply_appearance_data(AvatarAppearanceData.create_default())
		return
	var ad: Dictionary = raw_app as Dictionary
	var raw_unlocks: Variant = ad.get("unlocked_cosmetics", [])
	if raw_unlocks is Array:
		for item: Variant in (raw_unlocks as Array):
			session.player.unlock_cosmetic(StringName(String(item)))
	var raw_data: Variant = ad.get("data", null)
	if raw_data is Dictionary:
		session.player.apply_appearance_data(AvatarAppearanceData.from_dict(raw_data as Dictionary))
	else:
		session.player.apply_appearance_data(AvatarAppearanceData.create_default())
