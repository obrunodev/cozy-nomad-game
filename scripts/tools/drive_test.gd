extends TestRunner
## Valida locomoção a pé, alternância 1ª/3ª pessoa, bicicleta (reta, ponte, curva, subida), necessidades e HUD (--drive-test).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BICYCLE_SCENE: PackedScene = preload("res://scenes/vehicles/bicycle.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")

var _world: ValleyWorld = null
var _player: PlayerController = null
var _bike: BicycleController = null
var _hud: GameHUD = null


func run() -> void:
	_test_needs_and_inventory_headless()

	_world = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	main.add_child(_world)

	_player = PLAYER_SCENE.instantiate() as PlayerController
	main.add_child(_player)
	_player.setup(_world.get_surface_mask())

	_bike = BICYCLE_SCENE.instantiate() as BicycleController
	main.add_child(_bike)

	_hud = HUD_SCENE.instantiate() as GameHUD
	main.add_child(_hud)
	_hud.setup(_player)
	_hud.set_signal_available(true)

	await wait_physics_frames(3)
	_player.activate_camera()

	await _test_on_foot_and_hybrid_camera()
	await _test_bicycle_mount_bridge_curve_and_climb()
	await _test_hud_1080p_snapshot()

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
	var start_pos := Vector3(-186.0, _world.height_at(-186.0, 90.0) + 0.05, 90.0)
	_player.teleport_to(start_pos, -PI * 0.5) # olhando para +X
	_bike.global_position = Vector3(-178.5, _world.height_at(-178.5, 90.0) + 0.05, 90.0)
	_bike.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)
	_bike.reset_physics_interpolation()

	await wait_physics_frames(3)
	check(_player.current_state == PlayerController.PlayerState.ON_FOOT, "Jogador inicia em ON_FOOT")
	check(not _player.is_third_person, "A pé inicia em 1ª pessoa")
	check(
		(_player.camera.cull_mask & PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN) == 0,
		"1ª pessoa oculta camada do avatar na câmera (sem clipping)"
	)
	await take_shot("drive_01_foot_fp_720p")

	# Alterna para 3ª pessoa a pé (deve exibir personagem + mochila nas costas)
	_player.toggle_view_mode()
	await wait_frames(2)
	check(_player.is_third_person, "Alternância 1ª -> 3ª pessoa a pé ativa is_third_person")
	check(_player.camera_spring.spring_length > 2.0, "SpringArm3D recua em 3ª pessoa")
	check(
		(_player.camera.cull_mask & PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN) != 0,
		"3ª pessoa exibe personagem, roupa e mochila nas costas"
	)

	# Caminha em frente até próximo da bicicleta
	_player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(55)
	_player.set_simulated_input(true, Vector2.ZERO, false, false)
	await wait_physics_frames(4)

	var walked_dist: float = Vector2(_player.global_position.x - start_pos.x, _player.global_position.z - start_pos.z).length()
	check(walked_dist >= 3.0, "Caminhada a pé desloca jogador (obtido %.2f m)" % walked_dist)
	check(
		absf(_player.global_position.y - _world.height_at(_player.global_position.x, _player.global_position.z)) <= 0.5,
		"Jogador permanece apoiado no terreno ao caminhar"
	)
	await take_shot("drive_02_foot_tp_720p")


func _test_bicycle_mount_bridge_curve_and_climb() -> void:
	# Aproxima da bicicleta e interage pelo InteractionComponent
	_player.teleport_to(_bike.global_position + Vector3(-1.4, 0.05, 0.0), -PI * 0.5)
	await wait_physics_frames(3)
	check(
		_player.interaction.current_target == _bike,
		"InteractionComponent detecta a bicicleta próxima"
	)
	var ok_interact: bool = _player.interaction.trigger_interaction(_player)
	check(ok_interact, "Interação com bicicleta dispara com sucesso")
	check(
		_player.current_state == PlayerController.PlayerState.RIDING_BIKE,
		"Montar transita estado para RIDING_BIKE"
	)
	check(_player.is_third_person, "Bicicleta ativa 3ª pessoa por padrão")

	# 1) Reta atravessando a ponte de Oeste para Leste (x = -34 -> +50, z = 40)
	_bike.global_position = Vector3(-34.0, ValleyLayout.BRIDGE_DECK_Y + 0.06, ValleyLayout.BRIDGE_Z)
	_bike.global_rotation = Vector3(0.0, -PI * 0.5, 0.0) # frente -Z apontando para +X
	_bike.forward_speed = 0.0
	_bike.reset_physics_interpolation()
	await wait_physics_frames(2)

	_player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(180)
	await take_shot("drive_03_bike_tp_720p")
	await wait_physics_frames(180)

	check(
		_bike.global_position.x > 10.0,
		"Bicicleta avança sobre a ponte (x final=%.1f)" % _bike.global_position.x
	)
	check(
		_bike.global_position.y >= ValleyLayout.BRIDGE_DECK_Y - 0.5,
		"Bicicleta atravessa a ponte sem cair no rio (y=%.2f)" % _bike.global_position.y
	)

	# 2) Curva fechada
	var yaw_before: float = _bike.global_rotation.y
	_player.set_simulated_input(true, Vector2(1.0, 1.0), false, false)
	await wait_physics_frames(45)
	var yaw_delta: float = absf(angle_difference(yaw_before, _bike.global_rotation.y))
	check(yaw_delta >= deg_to_rad(25.0), "Curva na bicicleta altera direção (delta=%.1f°)" % rad_to_deg(yaw_delta))

	# 3) Subida no Ramal do Mirante (Nordeste: de (248, -178) rumo a (315, -275))
	var climb_start := Vector2(248.0, -178.0)
	var climb_dir := (Vector2(315.0, -275.0) - climb_start).normalized()
	var climb_yaw: float = atan2(-climb_dir.x, -climb_dir.y)
	var y0: float = _world.height_at(climb_start.x, climb_start.y)
	_bike.global_position = Vector3(climb_start.x, y0 + 0.08, climb_start.y)
	_bike.global_rotation = Vector3(0.0, climb_yaw, 0.0)
	_bike.forward_speed = 3.0
	_bike.reset_physics_interpolation()
	await wait_physics_frames(2)

	_player.set_simulated_input(true, Vector2(0.0, 1.0), false, false)
	await wait_physics_frames(220)
	_player.set_simulated_input(true, Vector2.ZERO, false, true)
	await wait_physics_frames(30)

	var y1: float = _bike.global_position.y
	check(y1 > y0 + 1.2, "Bicicleta vence subida do Mirante (y0=%.2f -> y1=%.2f)" % [y0, y1])

	# 4) Alternar para 1ª pessoa na bike e desmontar com segurança
	_player.toggle_view_mode()
	check(not _player.is_third_person, "Toggle na bicicleta permite visão em 1ª pessoa (guidão)")
	_player.dismount_bike()
	await wait_physics_frames(3)
	check(_player.current_state == PlayerController.PlayerState.ON_FOOT, "Desmontar retorna estado para ON_FOOT")
	check(_player.collision_layer == PhysicsLayers.ACTORS, "Colisão do jogador restaurada ao desmontar")


func _test_hud_1080p_snapshot() -> void:
	if is_headless or shots_dir.is_empty():
		return
	_player.set_view_mode(true)
	var prev_size: Vector2i = DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait_frames(4)
	await take_shot("drive_04_hud_1080p")
	DisplayServer.window_set_size(prev_size)
	await wait_frames(2)
