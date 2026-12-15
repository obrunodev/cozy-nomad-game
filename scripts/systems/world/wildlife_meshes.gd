class_name WildlifeMeshes
extends RefCounted
## Malhas estilizadas low-poly e shaders leves de animação para fauna ambiental (borboletas, pássaros, peixes e anéis).


static func make_butterfly_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wing_col := Color.WHITE
	var body_col := Color(0.18, 0.14, 0.12)
	st.set_color(wing_col)
	st.add_vertex(Vector3(-0.015, 0.0, -0.04))
	st.add_vertex(Vector3(-0.14, 0.02, -0.09))
	st.add_vertex(Vector3(-0.11, 0.01, 0.05))
	st.add_vertex(Vector3(-0.015, 0.0, 0.05))
	st.add_vertex(Vector3(-0.10, 0.01, 0.04))
	st.add_vertex(Vector3(-0.07, 0.0, 0.10))

	st.add_vertex(Vector3(0.015, 0.0, -0.04))
	st.add_vertex(Vector3(0.11, 0.01, 0.05))
	st.add_vertex(Vector3(0.14, 0.02, -0.09))
	st.add_vertex(Vector3(0.015, 0.0, 0.05))
	st.add_vertex(Vector3(0.07, 0.0, 0.10))
	st.add_vertex(Vector3(0.10, 0.01, 0.04))

	st.set_color(body_col)
	st.add_vertex(Vector3(-0.012, 0.01, -0.07))
	st.add_vertex(Vector3(0.012, 0.01, -0.07))
	st.add_vertex(Vector3(0.0, -0.01, 0.08))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float flap = sin(TIME * 15.0 + INSTANCE_CUSTOM.x * 6.28318) * 0.75;
	VERTEX.y += abs(VERTEX.x) * flap;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.80;
}"""
	mat.shader = sh
	mesh.surface_set_material(0, mat)
	return mesh


static func make_bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body_c := Color.WHITE
	var beak_c := Color(0.92, 0.68, 0.22)
	_append_prism_box(st, Vector3(0.0, 0.10, 0.0), Vector3(0.11, 0.11, 0.22), body_c)
	_append_prism_box(st, Vector3(0.0, 0.17, -0.10), Vector3(0.09, 0.09, 0.10), body_c)
	_append_prism_box(st, Vector3(0.0, 0.16, -0.17), Vector3(0.03, 0.03, 0.06), beak_c)
	st.set_color(body_c.darkened(0.15))
	st.add_vertex(Vector3(-0.055, 0.13, -0.04))
	st.add_vertex(Vector3(-0.22, 0.14, 0.02))
	st.add_vertex(Vector3(-0.055, 0.13, 0.08))
	st.add_vertex(Vector3(0.055, 0.13, -0.04))
	st.add_vertex(Vector3(0.055, 0.13, 0.08))
	st.add_vertex(Vector3(0.22, 0.14, 0.02))

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float wing_mask = step(0.07, abs(VERTEX.x)) * INSTANCE_CUSTOM.y;
	float flap = sin(TIME * 24.0 + INSTANCE_CUSTOM.x * 6.28318) * 0.75;
	VERTEX.y += abs(VERTEX.x) * flap * wing_mask;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.86;
}"""
	mat.shader = sh
	mesh.surface_set_material(0, mat)
	return mesh


static func make_fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body_c := Color.WHITE
	_append_prism_box(st, Vector3(0.0, 0.0, -0.03), Vector3(0.09, 0.12, 0.28), body_c)
	_append_prism_box(st, Vector3(0.0, 0.0, 0.18), Vector3(0.03, 0.14, 0.14), body_c.darkened(0.18))
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
void vertex() {
	float tail = clamp(VERTEX.z + 0.12, 0.0, 0.40);
	VERTEX.x += sin(TIME * 8.0 + INSTANCE_CUSTOM.x * 6.28318 - VERTEX.z * 9.0) * tail * 0.22;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.35;
}"""
	mat.shader = sh
	mesh.surface_set_material(0, mat)
	return mesh


static func make_ripple_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var r_in: float = 0.36
	var r_out: float = 0.48
	for i: int in segs:
		var a0: float = float(i) * (TAU / float(segs))
		var a1: float = float(i + 1) * (TAU / float(segs))
		var p0_in := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p0_out := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p1_in := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var p1_out := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		st.set_color(Color.WHITE)
		st.add_vertex(p0_in)
		st.add_vertex(p0_out)
		st.add_vertex(p1_out)
		st.add_vertex(p0_in)
		st.add_vertex(p1_out)
		st.add_vertex(p1_in)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


static func _append_prism_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h: Vector3 = size * 0.5
	var c := [
		center + Vector3(-h.x, -h.y, -h.z),
		center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z),
		center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z),
		center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z),
		center + Vector3(-h.x, h.y, h.z),
	]
	var quads := [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	st.set_color(col)
	for q: Array in quads:
		st.add_vertex(c[int(q[0])])
		st.add_vertex(c[int(q[1])])
		st.add_vertex(c[int(q[2])])
		st.add_vertex(c[int(q[0])])
		st.add_vertex(c[int(q[2])])
		st.add_vertex(c[int(q[3])])
