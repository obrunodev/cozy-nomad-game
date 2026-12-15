class_name VisitorPoseHelper
extends RefCounted
## Gerencia acessórios (chapéu, violão, câmera) e poses procedurais extras (aceno, violão, aquecer mãos)
## sobre PlayerAvatarRig sem alterar player_avatar_rig.gd (preservando limite de linhas).


## Configura camadas visíveis em 1ª e 3ª pessoa (RENDER_WORLD) e acopla chapéu/acessórios ao rig.
static func prepare_npc_rig(
	rig: PlayerAvatarRig,
	hat_style: StringName,
	hat_color: Color,
	prop_kind: StringName
) -> MeshInstance3D:
	if rig == null:
		return null

	# PlayerAvatarRig marca os meshes como RENDER_PLAYER_FIRST_PERSON_HIDDEN; NPCs devem aparecer sempre!
	_set_render_layers_recursive(rig, PhysicsLayers.RENDER_WORLD)

	if rig.hair_hat_slot != null and not hat_style.is_empty():
		var hat_mi := MeshInstance3D.new()
		hat_mi.name = "VisitorHat"
		hat_mi.mesh = VisitorMeshes.get_hat_mesh(hat_style, hat_color)
		hat_mi.layers = PhysicsLayers.RENDER_WORLD
		hat_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		rig.hair_hat_slot.add_child(hat_mi)

	var prop_mi: MeshInstance3D = null
	if rig.torso_pivot != null and prop_kind == &"guitar":
		prop_mi = MeshInstance3D.new()
		prop_mi.name = "VisitorGuitarProp"
		prop_mi.mesh = VisitorMeshes.get_guitar_mesh()
		prop_mi.position = Vector3(-0.04, 0.28, -0.19)
		prop_mi.rotation = Vector3(0.08, 0.0, -0.78)
		prop_mi.layers = PhysicsLayers.RENDER_WORLD
		prop_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		prop_mi.visible = false
		rig.torso_pivot.add_child(prop_mi)
	elif rig.torso_pivot != null and prop_kind == &"camera":
		prop_mi = MeshInstance3D.new()
		prop_mi.name = "VisitorCameraProp"
		prop_mi.mesh = VisitorMeshes.get_camera_prop_mesh()
		prop_mi.position = Vector3(0.06, 0.36, -0.16)
		prop_mi.rotation = Vector3(0.05, 0.14, 0.0)
		prop_mi.layers = PhysicsLayers.RENDER_WORLD
		prop_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		prop_mi.visible = true
		rig.torso_pivot.add_child(prop_mi)

	return prop_mi


## Atualiza o rig do visitante: caminhada/idle/sentado base + aceno à campainha, violão ou aquecer mãos.
static func update_npc_pose(
	rig: PlayerAvatarRig,
	delta: float,
	horiz_speed: float,
	is_sitting: bool,
	is_warming_hands: bool,
	holding_guitar: bool,
	wave_timer: float,
	anim_time: float,
	prop_mi: MeshInstance3D = null,
	prop_kind: StringName = &""
) -> void:
	if rig == null:
		return

	if is_sitting:
		rig.update_sitting_relax(delta, &"fire_bench", 0.0, 0.0, 0.0, true)
	else:
		rig.update_on_foot(delta, horiz_speed, 0.0, true, false, 0.0, 0.0, true)

	if prop_mi != null and prop_kind == &"guitar":
		prop_mi.visible = holding_guitar

	# Sobrepõe postura de violão quando está tocando na fogueira
	if holding_guitar and rig.left_arm_pivot != null and rig.right_arm_pivot != null:
		var strum: float = sin(anim_time * 7.5) * 0.22
		rig.left_arm_pivot.basis = Basis.from_euler(Vector3(0.72, 0.34, -0.22))
		rig.left_elbow_pivot.basis = Basis.from_euler(Vector3(1.12, 0.42, 0.0))
		rig.right_arm_pivot.basis = Basis.from_euler(Vector3(0.64, -0.30, 0.18))
		rig.right_elbow_pivot.basis = Basis.from_euler(Vector3(0.92 + strum, -0.34, 0.0))
		if rig.head_pivot != null:
			rig.head_pivot.rotation.z = sin(anim_time * 2.1) * 0.06
			rig.head_pivot.rotation.x = -0.10
	elif is_warming_hands and not is_sitting and rig.left_arm_pivot != null and rig.right_arm_pivot != null:
		var rub: float = sin(anim_time * 4.2) * 0.06
		rig.left_arm_pivot.basis = Basis.from_euler(Vector3(0.65, 0.20, -0.10))
		rig.left_elbow_pivot.basis = Basis.from_euler(Vector3(0.78 + rub, 0.18, 0.0))
		rig.right_arm_pivot.basis = Basis.from_euler(Vector3(0.65, -0.20, 0.10))
		rig.right_elbow_pivot.basis = Basis.from_euler(Vector3(0.78 - rub, -0.18, 0.0))

	# Sobrepõe aceno alegre no braço direito ao ouvir a campainha da bike!
	if wave_timer > 0.0 and rig.right_arm_pivot != null and rig.right_elbow_pivot != null:
		var wave_osc: float = sin(anim_time * 12.0) * 0.36
		rig.right_arm_pivot.basis = Basis.from_euler(Vector3(0.24, 0.0, 2.38 + wave_osc * 0.45))
		rig.right_elbow_pivot.basis = Basis.from_euler(Vector3(0.32, 0.0, wave_osc))
		if rig.head_pivot != null:
			rig.head_pivot.rotation.z = 0.09


static func _set_render_layers_recursive(root: Node, layer_mask: int) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).layers = layer_mask
		for ch: Node in cur.get_children():
			stack.append(ch)
