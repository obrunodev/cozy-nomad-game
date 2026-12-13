class_name StepClimbHelper
extends RefCounted
## Utilitário para subida suave de pequenos degraus (decks de madeira de 0.16 m, bordas até 0.26 m)
## em CharacterBody3D no Jolt Physics, sem escalar cercas, muros ou mesas altas.


## Tenta subir um degrau baixo após move_and_slide() detectar bloqueio frontal no chão.
## Retorna a altura efetivamente vencida (> 0.0 se subiu; 0.0 caso contrário).
static func try_step_up(
	body: CharacterBody3D,
	wish_velocity_xz: Vector3,
	delta: float,
	max_step_height: float = 0.26,
	min_advance: float = 0.14
) -> float:
	var wish_flat := Vector3(wish_velocity_xz.x, 0.0, wish_velocity_xz.z)
	var wish_speed: float = wish_flat.length()
	if wish_speed < 0.15:
		return 0.0

	var wish_dir: Vector3 = wish_flat / wish_speed

	var floor_cos: float = cos(body.floor_max_angle)

	# Só tenta step-up quando houve colisão mais íngreme que floor_max_angle opondo o avanço
	# (cápsulas batendo em quinas de 0.16 m geram n.y ~0.50, menor que cos(46°) mas > 0.35)
	var blocked_by_step: bool = false
	for i: int in body.get_slide_collision_count():
		var col: KinematicCollision3D = body.get_slide_collision(i)
		var n: Vector3 = col.get_normal()
		var n_horiz := Vector3(n.x, 0.0, n.z)
		if n.y < floor_cos - 0.01 and n_horiz.length_squared() > 0.04:
			if n_horiz.normalized().dot(wish_dir) < -0.20:
				blocked_by_step = true
				break
	if not blocked_by_step:
		return 0.0

	var base_xf: Transform3D = body.global_transform

	# 1) Verifica espaço livre acima até max_step_height
	var up_col := KinematicCollision3D.new()
	var up_motion := Vector3(0.0, max_step_height, 0.0)
	var actual_up: float = max_step_height
	if body.test_move(base_xf, up_motion, up_col):
		actual_up = up_col.get_travel().y
		if actual_up < 0.05:
			return 0.0

	var elevated_xf: Transform3D = base_xf
	elevated_xf.origin.y += actual_up

	# 2) Avança horizontalmente na altura elevada; se ainda colidir, é obstáculo alto (parede/cerca)
	var advance_dist: float = clampf(maxf(wish_speed * delta * 1.6, min_advance), 0.12, 0.34)
	var fwd_motion: Vector3 = wish_dir * advance_dist
	if body.test_move(elevated_xf, fwd_motion):
		return 0.0

	# 3) Projeta para baixo para pousar exatamente no topo caminhável do degrau
	var stepped_xf: Transform3D = elevated_xf
	stepped_xf.origin += fwd_motion
	var down_col := KinematicCollision3D.new()
	var down_motion := Vector3(0.0, -(actual_up + 0.06), 0.0)
	if not body.test_move(stepped_xf, down_motion, down_col):
		return 0.0

	if down_col.get_normal().y < floor_cos:
		return 0.0

	var step_dy: float = actual_up + down_col.get_travel().y
	if step_dy <= 0.02 or step_dy > max_step_height + 0.025:
		return 0.0

	# Pousa suavemente sobre o degrau mantendo a velocidade horizontal pretendida
	body.global_position = stepped_xf.origin + down_col.get_travel() + Vector3(0.0, 0.004, 0.0)
	body.velocity.x = wish_flat.x
	body.velocity.z = wish_flat.z
	body.velocity.y = 0.0
	return step_dy


## Procura uma posição segura e livre de obstáculos sólidos ao desmontar de bicicleta ou veículo.
static func find_safe_exit_position(world_3d: World3D, veh: Node3D) -> Vector3:
	var candidates: Array[Vector3] = []
	var exit_marker: Node3D = veh.get_node_or_null("ExitAnchor") as Node3D
	if exit_marker != null:
		candidates.append(exit_marker.global_position)
	candidates.append(veh.to_global(Vector3(-1.35, 0.15, 0.0)))
	candidates.append(veh.to_global(Vector3(1.35, 0.15, 0.0)))
	candidates.append(veh.to_global(Vector3(0.0, 0.15, 1.85)))

	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.65

	for pos: Vector3 in candidates:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.92, 0.0))
		query.collision_mask = PhysicsLayers.WORLD_SOLID
		var hits: Array[Dictionary] = space.intersect_shape(query, 1)
		if hits.is_empty():
			return pos
	return veh.global_position + Vector3(0.0, 0.3, 1.5)
