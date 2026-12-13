class_name WorldMaterials
extends RefCounted
## Cache compartilhado de materiais estilizados/cozy (evita instâncias duplicadas em runtime).

static var _cache: Dictionary[StringName, StandardMaterial3D] = {}


static func get_vertex_color_material(
	key: StringName = &"foliage_vc", roughness: float = 0.90, cull_disabled: bool = false
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	mat.metallic = 0.0
	if cull_disabled:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache[key] = mat
	return mat


static func get_solid_material(
	key: StringName, color: Color, roughness: float = 0.88, metallic: float = 0.0
) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_cache[key] = mat
	return mat


static func clear_cache() -> void:
	_cache.clear()
