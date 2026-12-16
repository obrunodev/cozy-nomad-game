class_name WardrobeDriveChecks
extends RefCounted
## Testes de customização no WardrobeUI, Capa de Chuva (-60% conforto) e Alforje da Bike (24 slots).


static func run_pre_car_checks(t: TestRunner, session: GameSession) -> void:
	var player: PlayerController = session.player
	var bike: BicycleController = session.bike
	var village: VillageManager = session.village_manager
	var wardrobe: WardrobeUI = session.wardrobe_ui

	# 1) Efeito funcional da Capa de Chuva no NeedsSimulator (-60% perda de conforto fora do abrigo)
	var n_plain := NeedsSimulator.new()
	var n_coat := NeedsSimulator.new()
	n_plain.comfort = 80.0
	n_coat.comfort = 80.0
	n_plain.step(1.0, &"walking", false, true, false, 0.0)
	n_coat.step(1.0, &"walking", false, true, false, 0.60)
	var loss_plain: float = 80.0 - n_plain.comfort
	var loss_coat: float = 80.0 - n_coat.comfort
	t.check(loss_plain > 10.0, "Sem capa na chuva conforto cai %.1f/h" % loss_plain)
	t.check_near(loss_coat, loss_plain * 0.40, 0.05, "Capa de chuva reduz perda na chuva em 60%% (%.2f vs %.2f)" % [loss_coat, loss_plain])

	# 2) Alforje / Cestinha da Bike ($ 120, visual acoplado + 24 slots)
	t.check(player.inventory.max_units == 16 and not bike.pannier_equipped, "Mochila começa com 16 slots e bike sem alforje")
	player.needs.add_money(400)
	var money_before_pan: int = player.needs.money
	t.check(village.buy_shop_item(&"bike_pannier"), "Compra Alforje da Bike por $ 120")
	t.check(player.needs.money == money_before_pan - VillageManager.BIKE_PANNIER_PRICE, "Alforje desconta $ 120")
	t.check(village.bike_pannier_owned and bike.pannier_equipped, "Alforje marcado como comprado e equipado na bike")
	t.check(bike.pannier_nodes.size() >= 2, "Alforje adiciona cestinha dianteira + bolsas traseiras na bike")
	t.check(player.inventory.max_units == 24, "Alforje amplia capacidade da mochila para 24 slots")
	t.check(not village.buy_shop_item(&"bike_pannier"), "Impede comprar Alforje duplicado")

	# 3) WardrobeUI: comprar e vestir Capa de Chuva Amarela + Chapéu de Explorador + prévia ao vivo
	session.lighting.set_time(1, 14.0)
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	var b_pos: Vector3 = bike.global_position
	var bike_off := Vector3(-1.35, 0.0, -0.35)
	var show_x: float = b_pos.x + bike_off.x
	var show_z: float = b_pos.z + bike_off.z
	var yaw_to_cam: float = atan2(-bike_off.x, 2.2)
	player.teleport_to(Vector3(show_x, session.world.height_at(show_x, show_z) + 0.08, show_z), yaw_to_cam)
	await t.wait_physics_frames(3)

	t.check(wardrobe != null, "WardrobeUI instanciado na GameSession")
	if wardrobe != null:
		wardrobe.open_wardrobe(&"gear")
		await t.wait_frames(3)
		t.check(wardrobe.is_open(), "WardrobeUI abre corretamente")
		t.check(wardrobe.buy_or_equip_cosmetic(&"raincoat_yellow"), "Compra e veste Capa de Chuva Amarela ($ 130)")
		t.check(wardrobe.buy_or_equip_cosmetic(&"explorer_hat"), "Compra e veste Chapéu de Explorador ($ 65)")
		wardrobe.set_appearance_color(&"hair", AvatarCosmeticsHelper.HAIR_PRESETS[2]["color"] as Color)
		t.check_near(player.get_rain_protection(), 0.60, 0.01, "Avatar com capa amarela aplica rain_protection = 0.60")

		# Verifica layers 1ª pessoa + sombra real em chapéu, extras da capa e mochila
		var coat_mi: MeshInstance3D = player.avatar_rig.torso_pivot.get_node_or_null("RaincoatExtrasMesh") as MeshInstance3D
		var hat_mi: MeshInstance3D = player.avatar_rig.hair_hat_slot.get_node_or_null("PlayerHatMesh") as MeshInstance3D
		var pack_mi: MeshInstance3D = player.avatar_rig.backpack_slot.get_node_or_null("StarterBackpack") as MeshInstance3D
		t.check(coat_mi != null and coat_mi.visible, "Extras da capa de chuva visíveis no torso")
		t.check(hat_mi != null and hat_mi.visible, "Chapéu de explorador visível na cabeça")
		t.check(
			coat_mi.layers == PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
			and hat_mi.layers == PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
			and (pack_mi == null or pack_mi.layers == PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN),
			"Chapéu, capa e mochila herdam layer oculto da 1ª pessoa mantendo sombra real"
		)
		t.check(
			hat_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			and coat_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
			"Cosméticos mantêm cast_shadow = ON no mundo"
		)

		wardrobe.rotate_preview(deg_to_rad(25.0))
		await t.wait_frames(4)
		await t.take_shot("drive_12_wardrobe_ui")
		wardrobe.close_menu()
		await t.wait_frames(2)
		t.check(not wardrobe.is_open() and player.camera.current, "Fechar WardrobeUI restaura câmera do jogador")

	# 4) Fotos visuais: 3ª pessoa com capa + chapéu ao lado da bike com alforje, e 1ª pessoa limpa!
	player.set_view_mode(true)
	player.set_camera_orbit_yaw(deg_to_rad(145.0))
	await t.wait_physics_frames(4)
	await t.take_shot("drive_13_raincoat_hat_bike_pannier")

	player.set_camera_orbit_yaw(0.0)
	player.set_view_mode(false)
	await t.wait_physics_frames(4)
	await t.take_shot("drive_14_first_person_hat_raincoat")


static func verify_reload_persistence(t: TestRunner, session: GameSession) -> void:
	t.check(session.village_manager.bike_pannier_owned, "Reload preserva posse do Alforje da Bike")
	t.check(session.bike.pannier_equipped, "Reload reequipa visual do Alforje na bicicleta")
	t.check(session.player.inventory.max_units >= 24, "Reload mantém mochila >= 24 slots com Alforje")
	t.check(
		session.player.appearance != null
		and session.player.appearance.outfit_id == &"raincoat_yellow"
		and session.player.appearance.hat_id == &"explorer_hat",
		"Reload preserva outfit (raincoat_yellow) e chapéu (explorer_hat)"
	)
	t.check_near(session.player.get_rain_protection(), 0.60, 0.01, "Reload mantém proteção de chuva (0.60)")
	t.check(
		session.player.unlocked_cosmetics.has(&"raincoat_yellow")
		and session.player.unlocked_cosmetics.has(&"explorer_hat"),
		"Reload preserva lista unlocked_cosmetics"
	)
