class_name TripodEconomyChecks
extends RefCounted
## Valida tags do Varal/Tripé no ClipCapture, permutas/descontos de marcos e curva de preços da Fase 1.


static func run_all(t: TestRunner, parent_node: Node) -> void:
	await _test_tripod_and_lights_vibetube_tags(t, parent_node)
	_test_milestones_barter_and_price_curve(t)


static func _test_tripod_and_lights_vibetube_tags(t: TestRunner, parent_node: Node) -> void:
	var world_scene: PackedScene = load("res://scenes/world/valley_world.tscn") as PackedScene
	var player_scene: PackedScene = load("res://scenes/player/player.tscn") as PackedScene
	var world: ValleyWorld = world_scene.instantiate() as ValleyWorld
	var player: PlayerController = player_scene.instantiate() as PlayerController
	var lighting := WorldLighting.new()
	lighting.paused = true
	var weather := WeatherSystem.new()
	weather.auto_cycle = false
	var camp := CampManager.new()
	var cap := ClipCapture.new()

	parent_node.add_child(world)
	parent_node.add_child(player)
	parent_node.add_child(lighting)
	parent_node.add_child(weather)
	parent_node.add_child(camp)
	parent_node.add_child(cap)

	player.setup(world.get_surface_mask())
	lighting.setup(world.world_environment, world.sun_light)
	weather.setup(lighting, player, player)
	camp.setup(world, player)
	cap.setup(world, player, camp, lighting, weather, null, null)
	camp.bind_tripod_dependencies(cap, lighting, weather, null)

	await t.wait_physics_frames(3)
	player.activate_camera()

	# Monta varal de luzinhas + placa 1K no Lote 01 (deck nivelado) e tripé diante deles
	var lot1: Dictionary = world.layout.camp_lots[0]
	var lpos: Vector2 = lot1["pos"]
	var lyaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lyaw)
	var p_lights: Vector3 = b * Vector3(0.0, 0.0, -0.8)
	var p_plaque: Vector3 = b * Vector3(1.8, 0.0, -0.7)
	var p_tripod: Vector3 = b * Vector3(-1.4, 0.0, 1.4)
	player.inventory.add_item(&"camp_lights", 1)
	player.inventory.add_item(&"vibetube_plaque", 1)
	player.inventory.add_item(&"camera_tripod", 1)
	t.check(camp.place_at(&"camp_lights", lpos + Vector2(p_lights.x, p_lights.z), lyaw), "TripodChecks coloca Varal de Luzinhas")
	t.check(camp.place_at(&"vibetube_plaque", lpos + Vector2(p_plaque.x, p_plaque.z), lyaw), "TripodChecks coloca Placa 1K")
	t.check(camp.place_at(&"camera_tripod", lpos + Vector2(p_tripod.x, p_tripod.z), lyaw), "TripodChecks coloca Tripé de Celular")

	# De dia (12:00) o varal está apagado -> não ativa tag cozy_camp_lights
	lighting.set_time(1, 12.0)
	var cam_off: Vector3 = b * Vector3(0.3, 0.0, 1.6)
	var cam_xz := lpos + Vector2(cam_off.x, cam_off.z)
	player.teleport_to(Vector3(cam_xz.x, world.height_at(cam_xz.x, cam_xz.y) + 0.08, cam_xz.y), lyaw)
	await t.wait_physics_frames(2)
	var day_frame: Dictionary = cap.inspect_current_frame()
	t.check(not (day_frame["tags"] as Array).has(&"cozy_camp_lights"), "Varal apagado de dia não gera tag cozy_camp_lights")
	t.check((day_frame["tags"] as Array).has(&"vibetube_plaque"), "Placa 1K enquadrada gera tag vibetube_plaque (+12 pts)")

	# À noite (22:30) o varal acende automaticamente e ativa cozy_camp_lights
	lighting.set_time(1, 22.5)
	await t.wait_frames(2)
	var night_frame: Dictionary = cap.inspect_current_frame()
	t.check((night_frame["tags"] as Array).has(&"cozy_camp_lights"), "Varal aceso à noite gera tag cozy_camp_lights (+16 pts)")

	var tripod: CampTripod = camp.get_placed_extra_prop(&"camera_tripod") as CampTripod
	t.check(tripod != null, "CampTripod disponível no CampManager")
	var vlog_clip: ClipData = cap.capture_tripod_clip(CampTripod.MODE_VLOG, tripod.tripod_camera)
	var tl_clip: ClipData = cap.capture_tripod_clip(CampTripod.MODE_TIMELAPSE, tripod.tripod_camera)
	t.check(vlog_clip != null and vlog_clip.tags.has(&"tripod_vlog") and vlog_clip.base_points >= 38.0, "capture_tripod_clip Vlog gera tag tripod_vlog (+28 pts)")
	t.check(tl_clip != null and tl_clip.tags.has(&"timelapse_shot") and tl_clip.base_points >= 40.0, "capture_tripod_clip Time-Lapse gera tag timelapse_shot (+30 pts)")

	# Tendências, título sugerido e comentários reagem às novas tags
	var suggested: String = cap.simulator.trends.suggest_video_title([vlog_clip, tl_clip], VibeTubeSimulator.STYLE_BALANCED)
	t.check("Time-Lapse" in suggested or "Tripé" in suggested or "Vlog" in suggested, "Título sugerido reage ao modo Time-Lapse/Tripé (%s)" % suggested)
	var v_cm := VideoData.new()
	v_cm.tags = [&"cozy_camp_lights", &"tripod_vlog", &"timelapse_shot"]
	var cms: Array[Dictionary] = cap.simulator.comments_gen.generate_comments(v_cm, RandomNumberGenerator.new(), 0.8)
	t.check(cms.size() >= 3, "Comentários gerados para tags do cantinho/tripé")

	# Limpa miniaturas temporárias e nós criados
	for c: ClipData in cap.simulator.clips:
		if not c.thumbnail_path.is_empty() and FileAccess.file_exists(c.thumbnail_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(c.thumbnail_path))
			ThumbnailCache.invalidate_texture(c.thumbnail_path)
	camp.clear_extra_props()
	for n: Node in [cap, camp, weather, lighting, player, world]:
		n.queue_free()
	await t.wait_frames(2)


static func _test_milestones_barter_and_price_curve(t: TestRunner) -> void:
	# Permutas #17: 100 -> mustard_retro, 500 -> vibetube_cap + 30% OFF camp_lights, 1000 -> vibetube_plaque
	var vm := VillageManager.new()
	var sim := VibeTubeSimulator.new(778899)
	vm.set_progression_sources(null, sim, null, null)

	var lights_item: ItemData = vm.shop.get_item(&"camp_lights")
	t.check(lights_item != null and vm.get_item_effective_price(lights_item) == 85, "Sem marco 500, Varal de Luzinhas custa $ 85")

	var inv := Inventory.new()
	inv.setup_starter_pack()
	var needs := NeedsSimulator.new()
	var unlocked_cosmetics: Array[StringName] = AvatarCosmeticsHelper.default_unlocked()
	var unlock_cb: Callable = func(cid: StringName) -> void: AvatarCosmeticsHelper.unlock_id(unlocked_cosmetics, cid)

	sim.subscribers = 1200
	sim.milestones.sync_subscribers(sim.subscribers)
	var clip_a := ClipData.new()
	clip_a.clip_id = &"ma"
	clip_a.tags = [&"campfire_cooking", &"rain"]
	clip_a.base_points = 40.0
	var clip_b := ClipData.new()
	clip_b.clip_id = &"mb"
	clip_b.tags = [&"lake", &"golden_hour"]
	clip_b.base_points = 40.0
	clip_b.scenic_spot_id = &"poco_da_nascente"

	sim.publish_video("Permutas Completas", [clip_a, clip_b], 2, true, needs, VibeTubeSimulator.STYLE_BALANCED)
	var delivered: Array[StringName] = sim.deliver_pending_rewards(inv, vm.shop, unlock_cb)
	t.check(unlocked_cosmetics.has(&"mustard_retro"), "Marco 100 desbloqueia cosmético Mochila Mostarda Retrô")
	t.check(unlocked_cosmetics.has(&"vibetube_cap"), "Marco 500 desbloqueia cosmético Boné VibeTube")
	t.check(inv.has_item(&"vibetube_plaque") and delivered.has(&"vibetube_plaque"), "Marco 1.000 entrega Placa 1K colocável no inventário")

	var disc_price: int = vm.get_item_effective_price(lights_item)
	t.check(disc_price == 59 or disc_price == 60, "Marco 500 aplica 30%% OFF no Varal de Luzinhas ($ 85 -> $ %d)" % disc_price)

	# Curva de preços Fase 1 crescente ($ 30 -> $ 40 -> $ 55 -> $ 85 -> $ 110 -> $ 120 -> $ 140 -> $ 180 -> $ 450)
	var fuel_p: int = vm.shop.get_item(&"fuel_can").price
	var cap_p: int = int(AvatarCosmeticsHelper.get_spec(&"trail_cap")["price"])
	var chair_p: int = vm.shop.get_item(&"folding_chair").price
	var lights_p: int = vm.shop.get_item(&"camp_lights").price
	var radio_p: int = vm.shop.get_item(&"camp_radio").price
	var pan_p: int = vm.shop.get_item(&"bike_pannier").price
	var trip_p: int = vm.shop.get_item(&"camera_tripod").price
	var igloo_p: int = vm.shop.get_item(&"tent_igloo").price
	t.check(
		fuel_p < cap_p and cap_p < chair_p and chair_p < lights_p and lights_p < radio_p and radio_p < pan_p and pan_p < trip_p and trip_p < igloo_p and igloo_p < VillageManager.OLD_CAR_PRICE,
		"Curva de preços Fase 1 monotônica ($%d < $%d < $%d < $%d < $%d < $%d < $%d < $%d < $%d)" % [
			fuel_p, cap_p, chair_p, lights_p, radio_p, pan_p, trip_p, igloo_p, VillageManager.OLD_CAR_PRICE
		]
	)
	vm.free()
