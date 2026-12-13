extends TestRunner
## Valida PlacementValidator (intersect_shape no Jolt), barraca, fogareiro, receitas e modo abrigo (--camp-test).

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

	await _test_placement_rejections_and_acceptance()
	await _test_build_cook_shelter_sleep_and_pack()

	finish()


func _test_placement_rejections_and_acceptance() -> void:
	var w3d: World3D = _world.get_world_3d()

	# 1) Estrada de asfalto -> rejeitado
	var road_pt: Vector2 = _world.layout.main_road_points[20]
	var res_road: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, road_pt, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_road.valid, "PlacementValidator rejeita estrada de asfalto (%s)" % res_road.reason)

	# 2) Água / Lago -> rejeitado
	var res_water: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, ValleyLayout.LAKE_CENTER, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_water.valid, "PlacementValidator rejeita água (%s)" % res_water.reason)

	# 3) Platô do vilarejo -> rejeitado
	var res_village: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, ValleyLayout.VILLAGE_CENTER, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_village.valid, "PlacementValidator rejeita platô do vilarejo (%s)" % res_village.reason)

	# 4) Em cima de árvore real (StaticBody3D via intersect_shape no Jolt!) -> rejeitado
	var tree_xf: Transform3D = _world.prop_scatter.tree_transforms[0]
	var tree_xz := Vector2(tree_xf.origin.x, tree_xf.origin.z)
	var res_tree: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, tree_xz, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_tree.valid, "PlacementValidator rejeita obstáculo StaticBody3D (árvore) via intersect_shape (%s)" % res_tree.reason)

	# 5) Declive íngreme real na encosta da moldura do vale (derivada máxima em x ~= 440 -> ~30%)
	var steep_pos := Vector2(440.0, 0.0)
	var res_steep: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, steep_pos, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(not res_steep.valid, "PlacementValidator rejeita declive íngreme (%s)" % res_steep.reason)

	# Foto 1: Prévia vermelha (inválida) sobre a estrada
	var cam_road := Vector3(road_pt.x - 5.5, _world.height_at(road_pt.x - 5.5, road_pt.y) + 0.08, road_pt.y)
	_player.teleport_to(cam_road, -PI * 0.5)
	_player.set_view_mode(false)
	_camp.start_placing(&"tent")
	_camp.update_ghost_at(road_pt, PI * 0.5)
	await wait_frames(2)
	check(not _camp.last_validation.valid, "Prévia na estrada fica vermelha (inválida)")
	await take_shot("camp_01_preview_invalid")

	# 6) Clareira plana fora do ramal de terra (Clareira dos Pinheiros, lado Leste livre) -> aceito!
	var clearing := Vector2(-304.0, 297.0)
	var res_clear: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		w3d, _world.terrain, _world.layout, clearing, 0.0, CampTent.FOOTPRINT_SIZE
	)
	check(res_clear.valid, "PlacementValidator aceita clareira plana (%s)" % res_clear.reason)

	# Foto 2: Prévia verde (válida) na clareira
	var p_pos := Vector3(clearing.x, _world.height_at(clearing.x, clearing.y - 5.2) + 0.08, clearing.y - 5.2)
	_player.teleport_to(p_pos, PI)
	_camp.update_ghost_at(clearing, 0.0)
	await wait_frames(2)
	check(_camp.last_validation.valid, "Prévia na clareira fica verde (válida)")
	await take_shot("camp_02_preview_valid")
	_camp.cancel_placing()


func _test_build_cook_shelter_sleep_and_pack() -> void:
	var tent_xz := Vector2(-304.0, 297.0)
	var stove_xz := Vector2(-304.0, 293.0)

	# Estaciona a bicicleta próxima ao acampamento para compor a cena real
	_bike.global_position = Vector3(-307.6, _world.height_at(-307.6, 295.5) + 0.05, 295.5)
	_bike.global_rotation = Vector3(0.0, 0.5, 0.0)
	_bike.reset_physics_interpolation()

	check(_camp.place_at(&"tent", tent_xz, 0.0), "Montagem da barraca na clareira")
	check(not _player.inventory.has_item(&"tent"), "Montar barraca consome item da mochila")

	check(_camp.place_at(&"camp_stove", stove_xz, 0.0), "Montagem do fogareiro diante da barraca")
	check(not _player.inventory.has_item(&"camp_stove"), "Montar fogareiro consome item da mochila")

	await wait_physics_frames(3)

	# Valida que montar outra coisa em cima da barraca já existente é bloqueado via intersect_shape!
	var overlap: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		_world.get_world_3d(), _world.terrain, _world.layout, tent_xz, 0.0, CampStove.FOOTPRINT_SIZE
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

	# Foto 3: Acampamento montado (barraca + fogareiro com fumaça + bicicleta + jogador 3ª pessoa)
	var view_pos := Vector3(-301.0, _world.height_at(-301.0, 289.2) + 0.08, 289.2)
	var camp_dir := (Vector2(-304.5, 295.0) - Vector2(view_pos.x, view_pos.z)).normalized()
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

	check(_camp.pack_tent() and _player.inventory.has_item(&"tent"), "Recolher barraca devolve item à mochila")
	check(_camp.pack_stove() and _player.inventory.has_item(&"camp_stove"), "Recolher fogareiro devolve item à mochila")
