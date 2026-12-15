class_name FishingMeshes
extends RefCounted
## Malhas estilizadas modulares da vara de pesca telescópica e da boia flutuante.
## Contrato: 1 u = 1 m, empunhadura em (0, 0, 0), haste apontando para -Z até ROD_TIP_LOCAL.

const ROD_TIP_LOCAL: Vector3 = Vector3(0.0, 0.0, -1.78)
const BOBBER_LINE_LOCAL: Vector3 = Vector3(0.0, 0.12, 0.0)

static var _cache: Dictionary[StringName, ArrayMesh] = {}


static func get_fishing_rod_mesh() -> ArrayMesh:
	if _cache.has(&"fishing_rod"):
		return _cache[&"fishing_rod"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cork := Color(0.68, 0.50, 0.30)
	var grip_ring := Color(0.22, 0.24, 0.26)
	var reel_body := Color(0.24, 0.40, 0.48)
	var silver := Color(0.76, 0.78, 0.80)
	var shaft_base := Color(0.74, 0.54, 0.26)
	var shaft_mid := Color(0.82, 0.65, 0.34)
	var tip_orange := Color(0.96, 0.46, 0.22)

	# Cabo traseiro de cortiça (empunhadura centrada em z = 0)
	_append_z_taper(st, 0.14, -0.18, 0.022, 0.020, 6, cork)
	_append_z_taper(st, -0.18, -0.24, 0.024, 0.024, 6, grip_ring)

	# Molinete compacto abaixo do cabo
	_append_box(st, Vector3(0.0, -0.050, -0.20), Vector3(0.045, 0.060, 0.082), reel_body)
	_append_box(st, Vector3(0.036, -0.050, -0.20), Vector3(0.032, 0.018, 0.018), silver)

	# Haste telescópica afilada em 3 gomos + ponteira coral visível
	_append_z_taper(st, -0.24, -0.82, 0.017, 0.013, 6, shaft_base)
	_append_z_taper(st, -0.82, -1.36, 0.013, 0.0095, 6, shaft_mid)
	_append_z_taper(st, -1.36, -1.70, 0.0095, 0.007, 6, shaft_mid.lightened(0.08))
	_append_z_taper(st, -1.70, -1.78, 0.007, 0.0055, 6, tip_orange)

	# Passadores sutis ao longo da haste
	for gz: float in [-0.54, -0.98, -1.38, -1.74]:
		_append_box(st, Vector3(0.0, -0.018, gz), Vector3(0.016, 0.018, 0.012), silver)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"fishing_vc", 0.72, false))
	_cache[&"fishing_rod"] = mesh
	return mesh


static func get_bobber_mesh() -> ArrayMesh:
	if _cache.has(&"fishing_bobber"):
		return _cache[&"fishing_bobber"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var white_bot := Color(0.95, 0.94, 0.88)
	var coral_top := Color(0.96, 0.28, 0.20)
	var stem_yellow := Color(0.98, 0.86, 0.30)

	# Pivô em y = 0 (superfície da água): metade inferior branca + topo coral + antena amarela
	_append_y_prism(st, Vector3(0.0, -0.075, 0.0), 0.025, 0.068, 0.075, 8, white_bot)
	_append_y_prism(st, Vector3(0.0, 0.0, 0.0), 0.068, 0.032, 0.075, 8, coral_top)
	_append_y_prism(st, Vector3(0.0, 0.072, 0.0), 0.012, 0.009, 0.068, 6, stem_yellow)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"fishing_bobber_vc", 0.55, false))
	_cache[&"fishing_bobber"] = mesh
	return mesh


static func create_unshaded_alpha_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	return mat


static func build_fishing_visual_nodes(parent: Node3D) -> Dictionary:
	var rod := Node3D.new()
	rod.name = "FishingRod3D"
	rod.top_level = true
	parent.add_child(rod)

	var rod_mi := MeshInstance3D.new()
	rod_mi.name = "RodMesh"
	rod_mi.mesh = get_fishing_rod_mesh()
	rod_mi.layers = PhysicsLayers.RENDER_WORLD
	rod_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	rod.add_child(rod_mi)

	var bobber := Node3D.new()
	bobber.name = "FishingBobber"
	bobber.top_level = true
	parent.add_child(bobber)

	var bobber_mi := MeshInstance3D.new()
	bobber_mi.name = "BobberMesh"
	bobber_mi.mesh = get_bobber_mesh()
	bobber_mi.layers = PhysicsLayers.RENDER_WORLD
	bobber_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bobber.add_child(bobber_mi)

	var line_imm := ImmediateMesh.new()
	var line_mi := MeshInstance3D.new()
	line_mi.name = "FishingLine3D"
	line_mi.top_level = true
	line_mi.mesh = line_imm
	line_mi.material_override = create_unshaded_alpha_material(Color(0.95, 0.96, 0.92, 0.82))
	line_mi.layers = PhysicsLayers.RENDER_WORLD
	line_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(line_mi)

	var ripple_mat: StandardMaterial3D = create_unshaded_alpha_material(Color(0.92, 0.97, 1.0, 0.60))
	var ripple_mi := MeshInstance3D.new()
	ripple_mi.name = "FishingRipple"
	ripple_mi.top_level = true
	ripple_mi.mesh = WildlifeMeshes.make_ripple_ring_mesh()
	ripple_mi.material_override = ripple_mat
	ripple_mi.layers = PhysicsLayers.RENDER_WORLD
	ripple_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ripple_mi.visible = false
	parent.add_child(ripple_mi)

	return {
		"rod_node": rod,
		"rod_mesh_instance": rod_mi,
		"bobber_node": bobber,
		"line_mesh_instance": line_mi,
		"line_imm": line_imm,
		"ripple_mesh_instance": ripple_mi,
		"ripple_mat": ripple_mat,
	}


static func _append_z_taper(
	st: SurfaceTool, z_start: float, z_end: float, r_start: float, r_end: float, sides: int, color: Color
) -> void:
	var step: float = TAU / float(sides)
	var c0 := Vector3(0.0, 0.0, z_start)
	var c1 := Vector3(0.0, 0.0, z_end)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var p0 := Vector3(cos(a0) * r_start, sin(a0) * r_start, z_start)
		var p1 := Vector3(cos(a1) * r_start, sin(a1) * r_start, z_start)
		var q0 := Vector3(cos(a0) * r_end, sin(a0) * r_end, z_end)
		var q1 := Vector3(cos(a1) * r_end, sin(a1) * r_end, z_end)
		_add_tri(st, p0, q0, q1, color)
		_add_tri(st, p0, q1, p1, color)
		_add_tri(st, c0, p1, p0, color.darkened(0.08))
		_add_tri(st, c1, q0, q1, color.lightened(0.06))


static func _append_y_prism(
	st: SurfaceTool, base_center: Vector3, r_bot: float, r_top: float, height: float, sides: int, color: Color
) -> void:
	var top_center: Vector3 = base_center + Vector3(0.0, height, 0.0)
	var step: float = TAU / float(sides)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var b0: Vector3 = base_center + Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var b1: Vector3 = base_center + Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var t0: Vector3 = top_center + Vector3(cos(a0) * r_top, 0.0, sin(a0) * r_top)
		var t1: Vector3 = top_center + Vector3(cos(a1) * r_top, 0.0, sin(a1) * r_top)
		_add_tri(st, b0, t0, t1, color)
		_add_tri(st, b0, t1, b1, color)
		_add_tri(st, top_center, t1, t0, color.lightened(0.06))
		_add_tri(st, base_center, b0, b1, color.darkened(0.10))


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var p000: Vector3 = center + Vector3(-h.x, -h.y, -h.z)
	var p100: Vector3 = center + Vector3(h.x, -h.y, -h.z)
	var p110: Vector3 = center + Vector3(h.x, h.y, -h.z)
	var p010: Vector3 = center + Vector3(-h.x, h.y, -h.z)
	var p001: Vector3 = center + Vector3(-h.x, -h.y, h.z)
	var p101: Vector3 = center + Vector3(h.x, -h.y, h.z)
	var p111: Vector3 = center + Vector3(h.x, h.y, h.z)
	var p011: Vector3 = center + Vector3(-h.x, h.y, h.z)

	_add_tri(st, p100, p000, p010, color)
	_add_tri(st, p100, p010, p110, color)
	_add_tri(st, p001, p101, p111, color)
	_add_tri(st, p001, p111, p011, color)
	_add_tri(st, p000, p001, p011, color.darkened(0.04))
	_add_tri(st, p000, p011, p010, color.darkened(0.04))
	_add_tri(st, p101, p100, p110, color.darkened(0.04))
	_add_tri(st, p101, p110, p111, color.darkened(0.04))
	_add_tri(st, p011, p111, p110, color.lightened(0.06))
	_add_tri(st, p011, p110, p010, color.lightened(0.06))
	_add_tri(st, p000, p100, p101, color.darkened(0.10))
	_add_tri(st, p000, p101, p001, color.darkened(0.10))


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
