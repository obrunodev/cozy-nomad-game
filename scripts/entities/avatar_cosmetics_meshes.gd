class_name AvatarCosmeticsMeshes
extends RefCounted
## Malhas modulares de chapéus, capa de chuva e mochilas do avatar (Issue #17).
## Contrato: pivô local no slot correspondente (HeadPivot, TorsoPivot ou BackpackSlot), folga >= 1.5 cm sem z-fighting.

static var _cache: Dictionary[StringName, ArrayMesh] = {}


static func get_hat_mesh(hat_id: StringName) -> ArrayMesh:
	if hat_id == &"none" or hat_id.is_empty():
		return null
	var key := StringName("p_hat_" + String(hat_id))
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match hat_id:
		&"trail_cap":
			var olive := Color(0.24, 0.44, 0.30)
			var panel := Color(0.88, 0.82, 0.66)
			var visor := Color(0.20, 0.36, 0.24)
			_box(st, Vector3(0.0, 0.365, 0.005), Vector3(0.390, 0.105, 0.396), olive)
			_box(st, Vector3(0.0, 0.365, -0.194), Vector3(0.24, 0.080, 0.022), panel)
			_box(st, Vector3(0.0, 0.325, -0.255), Vector3(0.29, 0.028, 0.16), visor)
		&"nomad_beanie":
			var knit := Color(0.74, 0.30, 0.24)
			var cuff := Color(0.58, 0.22, 0.18)
			var pom := Color(0.94, 0.88, 0.76)
			_box(st, Vector3(0.0, 0.368, 0.004), Vector3(0.394, 0.125, 0.400), knit)
			_box(st, Vector3(0.0, 0.305, 0.004), Vector3(0.414, 0.068, 0.420), cuff)
			_box(st, Vector3(0.0, 0.452, 0.004), Vector3(0.095, 0.080, 0.095), pom)
		&"explorer_hat":
			var khaki := Color(0.70, 0.60, 0.42)
			var band := Color(0.36, 0.22, 0.14)
			_box(st, Vector3(0.0, 0.376, 0.0), Vector3(0.62, 0.032, 0.62), khaki)
			_box(st, Vector3(0.0, 0.448, 0.0), Vector3(0.392, 0.115, 0.392), khaki.lightened(0.06))
			_box(st, Vector3(0.0, 0.406, 0.0), Vector3(0.410, 0.036, 0.410), band)
		&"vibetube_cap":
			var coral := Color(0.92, 0.30, 0.26)
			var dark_visor := Color(0.18, 0.18, 0.22)
			var badge_white := Color(0.98, 0.96, 0.92)
			_box(st, Vector3(0.0, 0.365, 0.005), Vector3(0.390, 0.105, 0.396), coral)
			_box(st, Vector3(0.0, 0.325, -0.255), Vector3(0.29, 0.028, 0.16), dark_visor)
			_box(st, Vector3(0.0, 0.368, -0.200), Vector3(0.11, 0.065, 0.020), badge_white)
			_box(st, Vector3(0.004, 0.368, -0.212), Vector3(0.04, 0.036, 0.012), coral)
		_:
			return null

	return _commit_mesh(st, key, &"cosmetic_hat_vc", 0.86)


## Detalhes da Capa de Chuva Amarela anexados em TorsoPivot (saia impermeável, capuz dobrado e aba frontal).
static func get_raincoat_extras_mesh() -> ArrayMesh:
	if _cache.has(&"p_raincoat_extras"):
		return _cache[&"p_raincoat_extras"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var yellow := Color(0.96, 0.78, 0.16)
	var yellow_trim := Color(0.84, 0.62, 0.10)
	var snap := Color(0.24, 0.25, 0.28)

	# Barra comprida da capa abaixo do cinto (folga >= 1.3 cm fora do cinto 0.48 x 0.26)
	_box(st, Vector3(0.0, -0.02, 0.0), Vector3(0.506, 0.14, 0.286), yellow)
	# Aba frontal com botões escuros (em Z = -0.128, saliente sobre o torso em -0.120)
	_box(st, Vector3(0.0, 0.30, -0.128), Vector3(0.065, 0.48, 0.022), yellow_trim)
	for by: float in [0.14, 0.28, 0.42]:
		_box(st, Vector3(0.0, by, -0.142), Vector3(0.028, 0.028, 0.012), snap)
	# Capuz dobrado na gola traseira (y = 0.555..0.625, fora da mochila e do cabelo)
	_box(st, Vector3(0.0, 0.565, 0.075), Vector3(0.32, 0.075, 0.19), yellow_trim)

	return _commit_mesh(st, &"p_raincoat_extras", &"raincoat_vc", 0.52)


static func get_backpack_mesh(backpack_id: StringName) -> ArrayMesh:
	if backpack_id == &"starter_pack" or backpack_id.is_empty():
		return EntityMeshes.get_backpack_mesh()
	var key := StringName("p_pack_" + String(backpack_id))
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match backpack_id:
		&"expedition_olive":
			var main_c := Color(0.24, 0.36, 0.24)
			var pocket := Color(0.32, 0.44, 0.30)
			var leather := Color(0.42, 0.26, 0.14)
			var mat_roll := Color(0.26, 0.54, 0.62)
			var brass := Color(0.86, 0.72, 0.32)
			_box(st, Vector3(0.0, 0.02, 0.01), Vector3(0.40, 0.48, 0.23), main_c)
			_box(st, Vector3(0.0, -0.08, 0.135), Vector3(0.30, 0.20, 0.06), pocket)
			_box(st, Vector3(-0.22, -0.04, 0.02), Vector3(0.07, 0.22, 0.14), pocket)
			_box(st, Vector3(0.22, -0.04, 0.02), Vector3(0.07, 0.22, 0.14), pocket)
			_box(st, Vector3(0.0, 0.31, 0.01), Vector3(0.46, 0.14, 0.14), mat_roll)
			_box(st, Vector3(-0.10, 0.07, 0.132), Vector3(0.042, 0.36, 0.026), leather)
			_box(st, Vector3(0.10, 0.07, 0.132), Vector3(0.042, 0.36, 0.026), leather)
			_box(st, Vector3(-0.10, -0.02, 0.148), Vector3(0.052, 0.04, 0.016), brass)
			_box(st, Vector3(0.10, -0.02, 0.148), Vector3(0.052, 0.04, 0.016), brass)
		&"mustard_retro":
			var mustard := Color(0.90, 0.66, 0.18)
			var mustard_dk := Color(0.74, 0.50, 0.12)
			var leather := Color(0.48, 0.28, 0.14)
			var cream_roll := Color(0.94, 0.90, 0.78)
			var badge := Color(0.90, 0.32, 0.24)
			_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.38, 0.45, 0.21), mustard)
			_box(st, Vector3(0.0, -0.08, 0.116), Vector3(0.28, 0.18, 0.06), mustard_dk)
			_box(st, Vector3(0.0, 0.28, 0.0), Vector3(0.42, 0.12, 0.12), cream_roll)
			_box(st, Vector3(-0.10, 0.05, 0.114), Vector3(0.042, 0.36, 0.026), leather)
			_box(st, Vector3(0.10, 0.05, 0.114), Vector3(0.042, 0.36, 0.026), leather)
			_box(st, Vector3(0.0, 0.08, 0.122), Vector3(0.09, 0.06, 0.02), badge)
		_:
			return EntityMeshes.get_backpack_mesh()

	return _commit_mesh(st, key, &"cosmetic_pack_vc", 0.86)


static func clear_cache() -> void:
	_cache.clear()


static func _commit_mesh(
	st: SurfaceTool, cache_key: StringName, mat_key: StringName, roughness: float
) -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(mat_key, roughness, false))
	_cache[cache_key] = mesh
	return mesh


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var p000: Vector3 = center + Vector3(-h.x, -h.y, -h.z)
	var p100: Vector3 = center + Vector3(h.x, -h.y, -h.z)
	var p110: Vector3 = center + Vector3(h.x, h.y, -h.z)
	var p010: Vector3 = center + Vector3(-h.x, h.y, -h.z)
	var p001: Vector3 = center + Vector3(-h.x, -h.y, h.z)
	var p101: Vector3 = center + Vector3(h.x, -h.y, h.z)
	var p111: Vector3 = center + Vector3(h.x, h.y, h.z)
	var p011: Vector3 = center + Vector3(-h.x, h.y, h.z)

	_quad(st, p100, p000, p010, p110, color)
	_quad(st, p001, p101, p111, p011, color)
	_quad(st, p000, p001, p011, p010, color.darkened(0.05))
	_quad(st, p101, p100, p110, p111, color.darkened(0.05))
	_quad(st, p011, p111, p110, p010, color.lightened(0.06))
	_quad(st, p000, p100, p101, p001, color.darkened(0.10))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
