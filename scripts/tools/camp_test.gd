extends TestRunner
## Valida PlacementValidator híbrido (lotes preparados com deck/brita + clareiras livres), nova barraca iglu,
## fogareiro, receitas e modo abrigo (--camp-test).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BICYCLE_SCENE: PackedScene = preload("res://scenes/vehicles/bicycle.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")
const CAMP_UI_SCENE: PackedScene = preload("res://scenes/ui/camp_ui.tscn")

var _world: ValleyWorld = null
var _player: PlayerController = null
var _bike: BicycleController = null
var _camp: CampManager = null
var _hud: GameHUD = null
var _camp_ui: CampUI = null


func run() -> void:
	_world = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	main.add_child(_world)

	_player = PLAYER_SCENE.instantiate() as PlayerController
	main.add_child(_player)
	_player.setup(_world.get_surface_mask())

	_bike = BICYCLE_SCENE.instantiate() as BicycleController
	main.add_child(_bike)

	_camp = CampManager.new()
	_camp.name = "CampManager"
	main.add_child(_camp)
	_camp.setup(_world, _player)

	_hud = HUD_SCENE.instantiate() as GameHUD
	main.add_child(_hud)
	_hud.setup(_player)

	_camp_ui = CAMP_UI_SCENE.instantiate() as CampUI
	main.add_child(_camp_ui)
	_camp_ui.setup(_camp, _player, _hud)

	await wait_physics_frames(3)
	_player.activate_camera()

	await _test_placement_rejections_and_hybrid_acceptance()
	await _test_build_cook_shelter_sleep_and_pack()
	await _test_cooking_ritual_and_buffs()
	await _test_relax_spots_and_sitting_relax()
	await _test_extra_props_and_tripod()
	await JuiceUxChecks.run_camp_checks(self, _world, _player, _camp, _hud)

	finish()


func _test_placement_rejections_and_hybrid_acceptance() -> void:
	var w3d: World3D = _world.get_world_3d()

	# 1) Alameda de cascalho -> rejeitado
	var road_pt: Vector2 = _world.layout.main_road_points[36]
	var res_road: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, road_pt, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_road.valid, "PlacementValidator rejeita estrada de cascalho (%s)" % res_road.reason)

	# 2) Água / Poço da Nascente -> rejeitado
	var res_water: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, ValleyLayout.LAKE_CENTER, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_water.valid, "PlacementValidator rejeita água (%s)" % res_water.reason)

	# 3) Pátio reservado da Portaria / Recepção -> rejeitado
	var res_village: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, ValleyLayout.VILLAGE_CENTER, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_village.valid, "PlacementValidator rejeita pátio da Recepção (%s)" % res_village.reason)

	# 4) Árvore real dentro da cerca (StaticBody3D via intersect_shape no Jolt!) -> rejeitado
	var inner_tree_xz := Vector2.ZERO
	for txf: Transform3D in _world.prop_scatter.tree_transforms:
		if _world.layout.is_inside_fence(txf.origin.x, txf.origin.z, 8.0):
			inner_tree_xz = Vector2(txf.origin.x, txf.origin.z)
			break
	var res_tree: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, inner_tree_xz, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_tree.valid, "PlacementValidator rejeita obstáculo StaticBody3D (árvore) via intersect_shape (%s)" % res_tree.reason)

	# 5) Fora da área cercada -> rejeitado
	var res_outside: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, Vector2(106.0, 0.0), 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_outside.valid, "PlacementValidator rejeita fora da cerca do camping (%s)" % res_outside.reason)

	# Foto 1: Prévia vermelha (inválida) sobre a alameda
	var cam_road := Vector3(road_pt.x - 4.8, _world.height_at(road_pt.x - 4.8, road_pt.y) + 0.08, road_pt.y)
	_player.teleport_to(cam_road, -PI * 0.5)
	_player.set_view_mode(false)
	_camp.start_placing(&"tent")
	_camp.update_ghost_at(road_pt, PI * 0.5)
	await wait_frames(2)
	check(not _camp.last_validation.valid, "Prévia na estrada fica vermelha (inválida)")
	await take_shot("camp_01_preview_invalid")

	# 6) MODO HÍBRIDO A — Lote preparado com Deck de Madeira (Lote 01) -> aceito e apoia sobre o deck!
	var lot1: Dictionary = _world.layout.camp_lots[0]
	var lot1_pos: Vector2 = lot1["pos"]
	var lot1_yaw: float = float(lot1["yaw"])
	var res_deck: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, lot1_pos, lot1_yaw, CampTent.FOOTPRINT_SIZE
	)
	check(res_deck.valid, "Modo híbrido aceita Lote 01 com deck de madeira (%s)" % res_deck.reason)
	check(
		res_deck.ground_y >= _world.height_at(lot1_pos.x, lot1_pos.y) + 0.10,
		"Barraca apoia exatamente no topo do deck elevado (deck_y=%.2f vs terreno=%.2f)" % [
			res_deck.ground_y, _world.height_at(lot1_pos.x, lot1_pos.y)
		]
	)

	# 7) MODO HÍBRIDO B — Lote de Brita (Lote 05) e Clareira Natural Livre (Lote 07) -> ambos aceitos!
	var lot5_pos: Vector2 = _world.layout.camp_lots[4]["pos"]
	var res_gravel: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, lot5_pos, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(res_gravel.valid, "Modo híbrido aceita piquete de cascalho Lote 05 (%s)" % res_gravel.reason)

	var free_clearing := Vector2(66.0, -14.0)
	var res_free: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, free_clearing, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(res_free.valid, "Modo híbrido aceita clareira natural livre na mata (%s)" % res_free.reason)

	# Foto 2: Prévia verde (válida) sobre o deck do Lote 01
	var b := Basis(Vector3.UP, lot1_yaw)
	var view_off: Vector3 = b * Vector3(0.0, 0.0, -5.8)
	var p_pos := Vector3(lot1_pos.x + view_off.x, _world.height_at(lot1_pos.x + view_off.x, lot1_pos.y + view_off.z) + 0.08, lot1_pos.y + view_off.z)
	var to_lot := (lot1_pos - Vector2(p_pos.x, p_pos.z)).normalized()
	_player.teleport_to(p_pos, atan2(-to_lot.x, -to_lot.y))
	_camp.rotate_placement(deg_to_rad(30.0))
	check_near(_camp.placement_yaw_offset, deg_to_rad(30.0), 0.001, "Rotação da prévia de acampamento ajusta placement_yaw_offset")
	_camp.update_ghost_at(lot1_pos, lot1_yaw)
	await wait_frames(2)
	check(_camp.last_validation.valid, "Prévia no deck do Lote 01 fica verde (válida)")
	await take_shot("camp_02_preview_valid")
	_camp.cancel_placing()
	check_near(_camp.placement_yaw_offset, 0.0, 0.001, "Cancelar prévia zera rotação de acampamento")


func _test_build_cook_shelter_sleep_and_pack() -> void:
	var lot1: Dictionary = _world.layout.camp_lots[0]
	var lot_pos: Vector2 = lot1["pos"]
	var lot_yaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lot_yaw)

	var tent_off: Vector3 = b * Vector3(0.0, 0.0, 0.55)
	var stove_off: Vector3 = b * Vector3(0.0, 0.0, -1.75)
	var bike_off: Vector3 = b * Vector3(-3.6, 0.0, 0.8)

	var tent_xz := Vector2(lot_pos.x + tent_off.x, lot_pos.y + tent_off.z)
	var stove_xz := Vector2(lot_pos.x + stove_off.x, lot_pos.y + stove_off.z)
	var bike_xz := Vector2(lot_pos.x + bike_off.x, lot_pos.y + bike_off.z)

	_bike.global_position = Vector3(bike_xz.x, _world.height_at(bike_xz.x, bike_xz.y) + 0.05, bike_xz.y)
	_bike.global_rotation = Vector3(0.0, lot_yaw + 0.4, 0.0)
	_bike.reset_physics_interpolation()

	check(_camp.place_at(&"tent", tent_xz, lot_yaw), "Montagem da barraca clássica solo (Tier 0) no deck do Lote 01")
	check(_camp.active_tent != null and _camp.active_tent.tent_tier == 0, "Barraca inicial nasce no Tier 0 (clássica solo)")
	check(not _player.inventory.has_item(&"tent"), "Montar barraca consome item da mochila")

	check(_camp.place_at(&"camp_stove", stove_xz, lot_yaw), "Montagem do fogareiro diante da barraca")
	check(not _player.inventory.has_item(&"camp_stove"), "Montar fogareiro consome item da mochila")

	await wait_physics_frames(3)

	# Valida que montar outra coisa em cima da barraca já existente é bloqueado via intersect_shape!
	var overlap: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		_world.get_world_3d(), _world.terrain, _world.layout, tent_xz, lot_yaw, CampStove.FOOTPRINT_SIZE
	)
	check(not overlap.valid, "intersect_shape bloqueia sobrepor fogareiro em cima da barraca")

	# Testa cozinhar receita quente
	_player.needs.hunger = 45.0
	_player.needs.comfort = 55.0
	var ramen_before: int = _player.inventory.get_count(&"ramen_pack")
	check(_camp.cook_recipe(&"hot_ramen"), "Cozinhar Lámen Quente com sucesso")
	check(_player.inventory.get_count(&"ramen_pack") == ramen_before - 1, "Receita consome 1 ramen_pack")
	check(_player.needs.hunger > 80.0, "Refeição quente recupera fome (obtido %.1f)" % _player.needs.hunger)
	check(_player.needs.comfort > 70.0, "Refeição quente eleva conforto (obtido %.1f)" % _player.needs.comfort)

	# Foto 3: Acampamento montado no Lote 01 (nova barraca iglu no deck + fogareiro + bike + bosque)
	var cam_off: Vector3 = b * Vector3(1.6, 0.0, -5.8)
	var view_xz := Vector2(lot_pos.x + cam_off.x, lot_pos.y + cam_off.z)
	var view_pos := Vector3(view_xz.x, _world.height_at(view_xz.x, view_xz.y) + 0.08, view_xz.y)
	var camp_dir := (lot_pos - view_xz).normalized()
	_player.teleport_to(view_pos, atan2(-camp_dir.x, -camp_dir.y))
	_player.set_view_mode(true)
	await wait_frames(4)
	await take_shot("camp_03_campsite_setup")

	# Entra na barraca -> CAMP_SHELTER + filtro passa-baixa + 1ª pessoa
	_camp.enter_tent_shelter(_camp.active_tent)
	_camp_ui.open_shelter_menu()
	await wait_frames(3)
	check(_player.current_state == PlayerController.PlayerState.CAMP_SHELTER, "Estado entra em CAMP_SHELTER")
	check(not _player.is_third_person, "Dentro da barraca força visão em 1ª pessoa")
	check(GameSettings.is_ambience_sheltered(), "Entrar na barraca ativa LowPassFilter no barramento Ambience")
	await take_shot("camp_04_inside_tent")

	# Opção 1: Ficar ouvindo a noite
	_camp.set_listening_to_night(true)
	_camp_ui.close_menu()
	check(_camp.listening_in_shelter, "Modo 'Ficar ouvindo a noite' permanece ativo no abrigo")

	# Opção 2: Dormir até 06:30
	_player.needs.energy = 20.0
	Events.time_changed.emit(1, 23.0)
	_camp.sleep_until_morning(1.0)
	check(_player.needs.energy >= 90.0, "Dormir na barraca recupera energia (obtido %.1f)" % _player.needs.energy)

	# Sair e recolher tudo de volta para a mochila
	_camp.exit_shelter()
	check(_player.current_state == PlayerController.PlayerState.ON_FOOT, "Sair da barraca volta para ON_FOOT")
	check(not GameSettings.is_ambience_sheltered(), "Sair da barraca desliga LowPassFilter")

	check(_camp.pack_tent() and _player.inventory.has_item(&"tent"), "Recolher barraca simples devolve item à mochila")
	check(_camp.pack_stove() and _player.inventory.has_item(&"camp_stove"), "Recolher fogareiro devolve item à mochila")
	await wait_physics_frames(2)

	# Testa o Upgrade para a Barraca Iglu Conforto (Tier 1) via ShopSystem!
	var shop := ShopSystem.new()
	_player.needs.add_money(220)
	check(shop.buy_item(&"tent_igloo", _player.inventory, _player.needs), "Compra do upgrade Barraca Iglu Conforto ($ 180)")
	check(_player.inventory.has_item(&"tent_igloo") and not _player.inventory.has_item(&"tent"), "Upgrade substitui barraca simples pela Iglu na mochila")
	check(_camp.place_at(&"tent", tent_xz, lot_yaw), "Montagem da Barraca Iglu (Upgrade Tier 1) no deck")
	check(_camp.active_tent != null and _camp.active_tent.tent_tier == 1, "Barraca montada após upgrade é Tier 1 (Iglu)")
	check(_camp.active_tent.get_shelter_quality() > 1.15, "Barraca Iglu oferece bônus de qualidade de abrigo (%.2f)" % _camp.active_tent.get_shelter_quality())
	_player.teleport_to(view_pos, atan2(-camp_dir.x, -camp_dir.y))
	_player.set_view_mode(true)
	await wait_frames(3)
	await take_shot("camp_05_igloo_upgrade")
	check(_camp.pack_tent() and _player.inventory.has_item(&"tent_igloo"), "Recolher Barraca Iglu devolve tent_igloo à mochila")


func _test_cooking_ritual_and_buffs() -> void:
	# 1) Testes puros de CookingBuffs e receitas de 2 ingredientes
	var buffs := CookingBuffs.new()
	buffs.apply_buff(CookingBuffs.BUFF_WELL_FED, CookingBuffs.WELL_FED_DURATION_HOURS)
	check_near(buffs.energy_drain_mult(), 0.80, 0.001, "Buff well_fed reduz gasto de energia em 20%")
	buffs.apply_buff(CookingBuffs.BUFF_MORNING_COFFEE, CookingBuffs.MORNING_COFFEE_DURATION_HOURS)
	check_near(buffs.speed_mult(), 1.12, 0.001, "Buff morning_coffee aumenta velocidade em 12%")

	var needs_no_buff := NeedsSimulator.new()
	var needs_with_buff := NeedsSimulator.new()
	needs_with_buff.buffs.apply_buff(CookingBuffs.BUFF_WELL_FED, 3.0)
	needs_no_buff.step(1.0, &"walking")
	needs_with_buff.step(1.0, &"walking")
	check(
		needs_with_buff.energy > needs_no_buff.energy and not is_nan(needs_with_buff.energy),
		"NeedsSimulator gasta menos energia com buff well_fed (%.2f vs %.2f)" % [needs_with_buff.energy, needs_no_buff.energy]
	)
	needs_with_buff.step(3.5, &"idle")
	check(not needs_with_buff.buffs.has_buff(CookingBuffs.BUFF_WELL_FED), "Buff well_fed expira após 3 h de jogo")

	# Receita com 2 ingredientes opcionais (Chá de Amoras & Ervas)
	var test_inv := Inventory.new()
	var test_needs := NeedsSimulator.new()
	var cs := CookingSystem.new()
	var berry_tea: RecipeData = cs.get_recipe(&"berry_herb_tea")
	test_inv.add_item(&"wild_berry", 1)
	check(not cs.can_cook(berry_tea, test_inv), "Chá de Amoras & Ervas exige também wild_herb")
	test_inv.add_item(&"wild_herb", 1)
	check(cs.can_cook(berry_tea, test_inv), "Chá de Amoras & Ervas liberado com ambos os ingredientes")
	check(cs.cook(berry_tea, test_inv, test_needs, false), "Cozinha Chá de Amoras & Ervas normal")
	check(test_inv.get_count(&"wild_berry") == 0 and test_inv.get_count(&"wild_herb") == 0, "Receita de 2 ingredientes consome ambos")

	# 2) Mini-ritual visual na UI (acerto na zona dourada -> Caprichado +35% conforto; erro -> prato normal sem queimar!)
	var lot1: Dictionary = _world.layout.camp_lots[0]
	var lot_pos: Vector2 = lot1["pos"]
	var lot_yaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lot_yaw)
	var stove_off: Vector3 = b * Vector3(0.0, 0.0, -1.75)
	var stove_xz := Vector2(lot_pos.x + stove_off.x, lot_pos.y + stove_off.z)
	check(_camp.place_at(&"camp_stove", stove_xz, lot_yaw), "Monta fogareiro para teste do mini-ritual")

	var cam_off: Vector3 = b * Vector3(1.1, 0.0, -4.6)
	var view_xz := Vector2(lot_pos.x + cam_off.x, lot_pos.y + cam_off.z)
	var view_pos := Vector3(view_xz.x, _world.height_at(view_xz.x, view_xz.y) + 0.08, view_xz.y)
	var look_dir := (stove_xz - view_xz).normalized()
	_player.teleport_to(view_pos, atan2(-look_dir.x, -look_dir.y))
	_player.set_view_mode(false, true)
	await wait_frames(3)

	var journal := NomadJournal.new()
	var clip_cap := ClipCapture.new()
	main.add_child(clip_cap)
	clip_cap.setup(_world, _player, _camp, null, null, null)
	var on_detail := func(rid: StringName, perfect: bool) -> void:
		journal.record_recipe_cooked(rid, perfect)
		if perfect:
			clip_cap.mark_perfect_cook_window(rid, ClipCapture.PERFECT_COOK_WINDOW_SEC)
	_camp.recipe_cooked_detailed.connect(on_detail)

	_player.inventory.add_item(&"coffee_grounds", 2)
	_player.inventory.add_item(&"ramen_pack", 2)
	_player.inventory.add_item(&"marshmallow_pack", 1)

	var ritual_ui: CookingRitualUI = _camp_ui.get_ritual_ui()
	check(ritual_ui != null, "CampUI instancia CookingRitualUI")

	# Acerto na zona dourada -> Café Coado Caprichado ★
	_player.needs.comfort = 40.0
	_player.needs.energy = 40.0
	var coffee_rec: RecipeData = _camp.cooking.get_recipe(&"morning_coffee")
	_camp_ui._start_cooking_ritual(coffee_rec, &"cooking")
	ritual_ui.step(CookingRitualUI.DEFAULT_DURATION * 0.66)
	check(ritual_ui.is_in_golden_zone(), "Barra do mini-ritual alcança zona dourada (~66%)")
	await wait_frames(2)
	await take_shot("camp_09_cooking_ritual")
	check(ritual_ui.trigger_action(), "Toque na zona dourada gera prato Caprichado ★")
	ritual_ui.step(0.8)
	check(not _player.has_open_ui_menu(), "Mini-ritual restaura cursor e HUD após concluir")

	var expected_caprichado_conf: float = 40.0 + coffee_rec.comfort_restore * 1.35
	check_near(_player.needs.comfort, expected_caprichado_conf, 0.1, "Prato Caprichado aplica +35% de conforto")
	check(_player.needs.buffs.has_buff(CookingBuffs.BUFF_WELL_FED), "Prato Caprichado ativa buff well_fed")
	check(_player.needs.buffs.has_buff(CookingBuffs.BUFF_MORNING_COFFEE), "Café Coado ativa buff de velocidade morning_coffee")
	check(journal.recipes_mastered.has(&"morning_coffee"), "Prato Caprichado registra maestria no NomadJournal")
	check(clip_cap.is_perfect_cook_window_active(), "Prato Caprichado abre janela de 15s para clipe Culinária Perfeita")

	var frame_cook: Dictionary = clip_cap.inspect_current_frame()
	check((frame_cook["tags"] as Array).has(&"perfect_cooking"), "ClipCapture detecta tag perfect_cooking durante janela de 15s")
	clip_cap.step_cooking_window(16.0)
	check(not clip_cap.is_perfect_cook_window_active(), "Janela de Culinária Perfeita expira após 15s")

	# Errar zona dourada ou deixar terminar -> sai prato normal (nunca queima/desperdiça!)
	_player.needs.hunger = 30.0
	var ramen_before_miss: int = _player.inventory.get_count(&"ramen_pack")
	ritual_ui.start_ritual(_camp.cooking.get_recipe(&"hot_ramen"), _camp)
	ritual_ui.step(0.5)
	check(not ritual_ui.trigger_action(), "Clicar fora da zona dourada não acerta Caprichado")
	ritual_ui.step(0.8)
	check(_player.inventory.get_count(&"ramen_pack") == ramen_before_miss - 1, "Erro no mini-ritual consome 1 ingrediente para prato normal")
	check(_player.needs.hunger >= 70.0, "Errar zona dourada nunca queima: prato normal recupera fome integralmente (%.1f)" % _player.needs.hunger)

	# Timeout sem clicar -> também sai prato normal sem desperdiçar!
	_player.needs.hunger = 30.0
	ritual_ui.start_ritual(_camp.cooking.get_recipe(&"hot_ramen"), _camp)
	ritual_ui.step(CookingRitualUI.DEFAULT_DURATION + 0.1)
	ritual_ui.step(0.8)
	check(_player.needs.hunger >= 70.0, "Deixar o tempo acabar sem clicar também entrega o prato normal sem queimar")

	# Marshmallow na Brasa + Lenha na Fogueira Coletiva
	_player.needs.comfort = 40.0
	check(_camp.cook_recipe(&"roasted_marshmallow", false), "Marshmallow na Brasa funciona na Fogueira Coletiva")
	check(_player.needs.comfort >= 65.0, "Marshmallow na Brasa eleva conforto (+26)")
	_player.inventory.add_item(&"firewood", 1)
	check(_camp.add_firewood_to_communal_firepit(), "Lenha na Fogueira Coletiva funciona e restaura conforto")

	_camp.recipe_cooked_detailed.disconnect(on_detail)
	clip_cap.queue_free()
	check(_camp.pack_stove(), "Recolhe fogareiro após mini-ritual")
	await wait_physics_frames(2)


func _test_relax_spots_and_sitting_relax() -> void:
	check(_world.village != null and _world.village.relax_spots.size() == 7, "VillageDistrict cria 7 RelaxSpots (4 bancos fogueira + 3 redes)")
	check(_world.campground_details != null and _world.campground_details.overlook_bench != null, "Mirante da Serra possui OverlookBench interativo")

	# 1) Sentar em um banco da Fogueira Coletiva + alternar câmera + Relaxar 1h + levantar sem ejeção do Jolt
	var fire_bench: RelaxSpot = _world.village.relax_spots[3] # primeiro FireBench_1
	for rs: RelaxSpot in _world.village.relax_spots:
		if rs.spot_kind == &"fire_bench":
			fire_bench = rs
			break
	var approach_pos: Vector3 = fire_bench.get_safe_exit_position(_world.get_world_3d())
	_player.teleport_to(approach_pos, fire_bench.get_seat_world_yaw())
	await wait_physics_frames(3)

	check(fire_bench.can_interact(_player), "RelaxSpot da fogueira disponível para interação")
	fire_bench.interact(_player)
	check(_player.current_state == PlayerController.PlayerState.SITTING_RELAX, "Interact no RelaxSpot senta o jogador")
	_player.stand_up_from_relax_spot()
	await wait_physics_frames(2)
	check(_player.sit_in_relax_spot(fire_bench), "Jogador senta em RelaxSpot da Fogueira Coletiva")
	check(_player.current_state == PlayerController.PlayerState.SITTING_RELAX, "Estado transita para SITTING_RELAX")
	check(fire_bench.occupant == _player and not fire_bench.can_interact(_player), "RelaxSpot registra occupant e bloqueia 2º ocupante")

	_player.toggle_view_mode()
	await wait_physics_frames(4)
	check(_player.is_third_person, "Alternância 1ª <-> 3ª pessoa funciona sentado")
	_player.set_camera_orbit_yaw(deg_to_rad(145.0))
	await wait_frames(3)
	await take_shot("camp_06_firepit_sit")
	_player.set_camera_orbit_yaw(0.0)

	_player.needs.energy = 45.0
	_player.needs.comfort = 40.0
	check(_player.relax_one_hour(), "Ação rápida 'Relaxar 1 hora' dispara corretamente")
	check(_player.needs.energy > 55.0 and _player.needs.comfort > 60.0, "Relaxar 1 hora recupera energia e conforto")

	check(_player.stand_up_from_relax_spot(), "Jogador levanta do banco da fogueira")
	await wait_physics_frames(4)
	check(_player.current_state == PlayerController.PlayerState.ON_FOOT, "Levantar retorna para ON_FOOT")
	check(fire_bench.occupant == null and fire_bench.can_interact(_player), "RelaxSpot libera occupant ao levantar")
	check(_player.global_position.y >= ValleyLayout.CONVIVENCIA_Y - 0.15, "Jogador sai em ExitAnchor acima do chão sem atravessar terreno")

	# 2) Deitar na Rede do Redário + balanço suave
	var hammock: RelaxSpot = null
	for rs: RelaxSpot in _world.village.relax_spots:
		if rs.spot_kind == &"hammock":
			hammock = rs
			break
	check(hammock != null, "Rede interativa encontrada no Redário")
	if hammock != null:
		check(_player.sit_in_relax_spot(hammock), "Jogador deita na rede do Redário")
		await wait_physics_frames(25)
		check(absf(hammock.get_current_sway()) > 0.005, "Rede balança suavemente enquanto ocupada")
		_player.set_view_mode(true, true)
		_player.set_camera_orbit_yaw(deg_to_rad(65.0))
		await wait_frames(3)
		await take_shot("camp_07_hammock_relax")
		_player.set_camera_orbit_yaw(0.0)
		check(_player.stand_up_from_relax_spot(), "Jogador levanta da rede")
		await wait_physics_frames(3)
		check(_player.current_state == PlayerController.PlayerState.ON_FOOT, "Sair da rede retorna para ON_FOOT")

	# 3) Banco do Mirante da Serra
	var overlook: RelaxSpot = _world.campground_details.overlook_bench
	check(_player.sit_in_relax_spot(overlook), "Jogador senta no Banco do Mirante")
	_player.set_view_mode(false, true)
	await wait_frames(3)
	await take_shot("camp_08_overlook_bench")
	check(_player.stand_up_from_relax_spot(), "Jogador levanta no deck do Mirante")
	await wait_physics_frames(3)
	check(
		_player.global_position.y >= _world.height_at(_player.global_position.x, _player.global_position.z) - 0.1,
		"Levantar no Mirante pousa em segurança sobre o deck de madeira"
	)


func _test_extra_props_and_tripod() -> void:
	var lighting := WorldLighting.new()
	lighting.paused = true
	main.add_child(lighting)
	lighting.setup(_world.world_environment, _world.sun_light)
	lighting.set_time(1, 13.0)

	var weather := WeatherSystem.new()
	weather.auto_cycle = false
	main.add_child(weather)
	weather.setup(lighting, _player, _player)

	var capture := ClipCapture.new()
	main.add_child(capture)
	capture.setup(_world, _player, _camp, lighting, weather, null, null)
	_camp.bind_tripod_dependencies(capture, lighting, weather, _hud)

	var lot1: Dictionary = _world.layout.camp_lots[0]
	var lpos: Vector2 = lot1["pos"]
	var lyaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lyaw)

	for pid: StringName in CampPropCatalog.all_ids():
		_player.inventory.add_item(pid, 1)
	_player.inventory.add_item(&"tent_igloo", 1)
	_player.inventory.add_item(&"camp_stove", 1)
	_camp.place_at(&"tent", lpos + Vector2((b * Vector3(0.0, 0.0, 0.9)).x, (b * Vector3(0.0, 0.0, 0.9)).z), lyaw)
	_camp.place_at(&"camp_stove", lpos + Vector2((b * Vector3(0.0, 0.0, -1.6)).x, (b * Vector3(0.0, 0.0, -1.6)).z), lyaw)

	var p_chair: Vector3 = b * Vector3(-1.75, 0.0, -0.75)
	var p_radio: Vector3 = b * Vector3(-1.55, 0.0, -1.75)
	var p_lights: Vector3 = b * Vector3(2.2, 0.0, 0.4)
	var p_plaque: Vector3 = b * Vector3(2.2, 0.0, -1.4)
	var p_tripod: Vector3 = b * Vector3(-0.3, 0.0, -3.4)
	check(_camp.place_at(&"folding_chair", Vector2(lpos.x + p_chair.x, lpos.y + p_chair.z), lyaw + 0.4), "Monta Cadeira Dobrável")
	check(_camp.place_at(&"camp_radio", Vector2(lpos.x + p_radio.x, lpos.y + p_radio.z), lyaw), "Monta Rádio Portátil")
	check(_camp.place_at(&"camp_lights", Vector2(lpos.x + p_lights.x, lpos.y + p_lights.z), lyaw + PI * 0.5), "Monta Varal de Luzinhas")
	check(_camp.place_at(&"vibetube_plaque", Vector2(lpos.x + p_plaque.x, lpos.y + p_plaque.z), lyaw - 0.3), "Monta Placa 1K")
	check(_camp.place_at(&"camera_tripod", Vector2(lpos.x + p_tripod.x, lpos.y + p_tripod.z), lyaw + PI), "Monta Tripé de Celular")
	check(not _camp.start_placing(&"folding_chair"), "Bloqueia duplicar prop extra já montado")

	# Varal: max 1 OmniLight3D, desliga de dia, liga automaticamente à noite
	var lights := _camp.get_placed_extra_prop(&"camp_lights") as CampLights
	check(lights != null and not lights.is_lit(), "Varal inicia apagado de dia (13:00)")
	check(lights.string_light_omni != null and not lights.string_light_omni.shadow_enabled and lights.string_light_omni.distance_fade_enabled, "Varal usa 1 OmniLight3D sem sombra com distance_fade")
	lighting.set_time(1, 22.75)
	await wait_frames(2)
	check(lights.is_lit(), "Varal acende automaticamente à noite (22:45)")

	# Sentar na cadeira dobrável + ciclo no Rádio Portátil
	var chair := _camp.get_placed_extra_prop(&"folding_chair") as CampFoldingChair
	check(chair != null and _player.sit_in_relax_spot(chair), "Jogador senta na Cadeira Dobrável")
	_player.stand_up_from_relax_spot()
	var radio := _camp.get_placed_extra_prop(&"camp_radio") as CampRadio
	check(radio != null and radio.audio_player.bus == &"Ambience", "Rádio opera no barramento Ambience")
	radio.interact(_player)
	check(radio.active_station == 0, "1º [E] no Rádio toca Violão Lo-Fi")
	radio.interact(_player)
	check(radio.active_station == 1, "2º [E] no Rádio troca para Acústico da Serra")
	radio.interact(_player)
	check(radio.active_station == -1, "3º [E] desliga Rádio")

	# Tripé Vlog 3ª Pessoa (8 s): jogador anda livremente no quadro + clipe tripod_vlog + retorno seguro da câmera
	var tripod := _camp.get_placed_extra_prop(&"camera_tripod") as CampTripod
	var px0: Vector3 = Vector3(lpos.x, _world.height_at(lpos.x, lpos.y) + 0.08, lpos.y)
	_player.teleport_to(px0, lyaw)
	check(_camp.start_tripod_vlog(tripod), "Inicia Vlog 3ª Pessoa no Tripé")
	check(tripod.tripod_camera.current and _player.tripod_move_active, "Tripé ativa câmera dedicada e movimento relativo livre")
	_player.set_simulated_input(true, Vector2(0.8, 0.4), false, false)
	await wait_physics_frames(15)
	_player.set_simulated_input(false)
	check(_player.global_position.distance_to(px0) > 0.2, "Jogador se move livremente diante do Tripé durante Vlog")
	tripod.step_recording(8.2)
	check(not tripod.is_recording() and _player.camera.current and not _player.tripod_move_active, "Vlog 8 s encerra e restaura câmera do jogador")
	check(capture.simulator.clips.size() >= 1 and capture.simulator.clips[-1].tags.has(&"tripod_vlog"), "Vlog no Tripé gera tag tripod_vlog")

	# Time-Lapse com virada de meia-noite (23:15 -> Dia 2 00:45) + retorno seguro por distância > 18 m e [Esc]
	lighting.set_time(1, 23.25)
	weather.set_forecast_seed(WeatherForecast.DEFAULT_SEED)
	check(_camp.start_tripod_timelapse(tripod), "Inicia Time-Lapse no Tripé")
	tripod.step_recording(4.2)
	check(lighting.day_count == 2 and lighting.hour >= 0.65 and lighting.hour <= 0.85, "Time-Lapse avança 1,5 h com virada segura de dia (Dia %d, %.2fh)" % [lighting.day_count, lighting.hour])
	check(not lighting.paused == false and capture.simulator.clips[-1].tags.has(&"timelapse_shot"), "Time-Lapse restaura paused e gera tag timelapse_shot")
	lighting.paused = true

	# Cancelamento por distância > 18 m e por cancelamento direto
	_camp.start_tripod_vlog(tripod)
	_player.teleport_to(tripod.global_position + Vector3(0.0, 0.2, -20.0), 0.0)
	tripod.step_recording(0.1)
	check(not tripod.is_recording() and _player.camera.current, "Afastar > 18 m do Tripé cancela gravação e devolve câmera")
	_player.teleport_to(px0, lyaw)
	_camp.start_tripod_vlog(tripod)
	_camp.cancel_tripod_recording()
	check(not tripod.is_recording() and _player.camera.current, "Esc / cancelamento encerra Tripé e restaura câmera")

	# Foto noturna do cantinho decorado (#17)
	lighting.set_time(2, 22.6)
	var v_off: Vector3 = b * Vector3(-2.6, 0.0, -5.6)
	var v_xz := Vector2(lpos.x + v_off.x, lpos.y + v_off.z)
	var v_dir := (lpos - v_xz).normalized()
	_player.teleport_to(Vector3(v_xz.x, _world.height_at(v_xz.x, v_xz.y) + 0.08, v_xz.y), atan2(-v_dir.x, -v_dir.y))
	_player.set_view_mode(false)
	await wait_physics_frames(4)
	await take_shot("camp_10_decorated_night")

	check(_camp.pack_extra_prop(&"folding_chair") and _player.inventory.has_item(&"folding_chair"), "Recolher Cadeira Dobrável devolve para mochila")
	for c: ClipData in capture.simulator.clips:
		if not c.thumbnail_path.is_empty() and FileAccess.file_exists(c.thumbnail_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(c.thumbnail_path))
			ThumbnailCache.invalidate_texture(c.thumbnail_path)
	_camp.clear_extra_props()
	_camp.pack_tent()
	_camp.pack_stove()
	for n: Node in [capture, weather, lighting]:
		n.queue_free()
