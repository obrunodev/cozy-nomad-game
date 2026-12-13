class_name SurfaceMask
extends RefCounted
## Fonte única de verdade em RAM (PackedByteArray) para tipos de superfície do vale.
## Zero GPU->CPU readback: terreno, vegetação, física de pneus e acampamento leem daqui.

enum SurfaceType {
	NATURAL_GRASS = 0,
	FOREST_FLOOR = 1,
	DIRT_ROAD = 2,
	ASPHALT = 3,
	SAND_BANK = 4,
	WATER = 5,
	CAMP_PAD_OR_BUILDING = 6,
}

const PROHIBITED_VEGETATION_TYPES: Array[int] = [
	SurfaceType.DIRT_ROAD,
	SurfaceType.ASPHALT,
	SurfaceType.WATER,
	SurfaceType.CAMP_PAD_OR_BUILDING,
]

var world_size: float = 1000.0
var half_size: float = 500.0
var resolution: int = 500
var cell_size: float = 2.0
var data: PackedByteArray = PackedByteArray()


func _init(p_world_size: float = 1000.0, p_resolution: int = 500) -> void:
	world_size = p_world_size
	half_size = p_world_size * 0.5
	resolution = p_resolution
	cell_size = p_world_size / float(p_resolution)
	data.resize(resolution * resolution)
	data.fill(SurfaceType.NATURAL_GRASS)


func world_to_cell(world_x: float, world_z: float) -> Vector2i:
	var cx: int = clampi(int(floorf((world_x + half_size) / cell_size)), 0, resolution - 1)
	var cz: int = clampi(int(floorf((world_z + half_size) / cell_size)), 0, resolution - 1)
	return Vector2i(cx, cz)


func cell_to_world_center(cx: int, cz: int) -> Vector2:
	return Vector2(
		-half_size + (float(cx) + 0.5) * cell_size,
		-half_size + (float(cz) + 0.5) * cell_size
	)


func is_inside_world(world_x: float, world_z: float, margin: float = 0.0) -> bool:
	var lim: float = half_size - margin
	return absf(world_x) <= lim and absf(world_z) <= lim


func get_surface_cell(cx: int, cz: int) -> int:
	if cx < 0 or cz < 0 or cx >= resolution or cz >= resolution:
		return SurfaceType.NATURAL_GRASS
	return data[cz * resolution + cx]


func set_surface_cell(cx: int, cz: int, surface_type: int) -> void:
	if cx < 0 or cz < 0 or cx >= resolution or cz >= resolution:
		return
	data[cz * resolution + cx] = surface_type


func get_surface_at(world_x: float, world_z: float) -> int:
	var c: Vector2i = world_to_cell(world_x, world_z)
	return data[c.y * resolution + c.x]


func set_surface_at(world_x: float, world_z: float, surface_type: int) -> void:
	var c: Vector2i = world_to_cell(world_x, world_z)
	data[c.y * resolution + c.x] = surface_type


func is_prohibited_for_vegetation(surface_type: int) -> bool:
	return (
		surface_type == SurfaceType.DIRT_ROAD
		or surface_type == SurfaceType.ASPHALT
		or surface_type == SurfaceType.WATER
		or surface_type == SurfaceType.CAMP_PAD_OR_BUILDING
	)


## Valida footprint completo (centro + 4 cardeais + 4 diagonais) na máscara.
## Garante que nenhuma vegetação ou prop vaze sobre estrada, água ou platô.
func is_footprint_allowed_for_vegetation(
	world_x: float, world_z: float, radius: float, margin: float = 1.2
) -> bool:
	var check_r: float = radius + margin
	if not is_inside_world(world_x, world_z, check_r + 2.0):
		return false

	var diag: float = check_r * 0.70710678
	var offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(check_r, 0.0),
		Vector2(-check_r, 0.0),
		Vector2(0.0, check_r),
		Vector2(0.0, -check_r),
		Vector2(diag, diag),
		Vector2(-diag, diag),
		Vector2(diag, -diag),
		Vector2(-diag, -diag),
	]
	for off: Vector2 in offsets:
		var surface: int = get_surface_at(world_x + off.x, world_z + off.y)
		if is_prohibited_for_vegetation(surface):
			return false
	return true


## Valida se um footprint é permitido apenas sobre tipos explicitamente aceitos (ex.: acampamento).
func is_footprint_within_types(
	world_x: float, world_z: float, radius: float, allowed_types: PackedInt32Array
) -> bool:
	if not is_inside_world(world_x, world_z, radius + 2.0):
		return false
	var offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(radius, 0.0),
		Vector2(-radius, 0.0),
		Vector2(0.0, radius),
		Vector2(0.0, -radius),
	]
	for off: Vector2 in offsets:
		var surface: int = get_surface_at(world_x + off.x, world_z + off.y)
		if not allowed_types.has(surface):
			return false
	return true


## Gera duas texturas RGBA8 de pesos (splat_a e splat_b) diretamente da máscara em RAM.
## Evita artefatos de interpolação de IDs inteiros nas bordas entre materiais.
func build_splat_textures() -> Array[ImageTexture]:
	var bytes_a := PackedByteArray()
	var bytes_b := PackedByteArray()
	var total: int = resolution * resolution
	bytes_a.resize(total * 4)
	bytes_b.resize(total * 4)

	for i: int in total:
		var s: int = data[i]
		var b_idx: int = i * 4
		bytes_a[b_idx + 0] = 255 if s == SurfaceType.NATURAL_GRASS else 0
		bytes_a[b_idx + 1] = 255 if s == SurfaceType.FOREST_FLOOR else 0
		bytes_a[b_idx + 2] = 255 if s == SurfaceType.DIRT_ROAD else 0
		bytes_a[b_idx + 3] = 255 if s == SurfaceType.ASPHALT else 0

		bytes_b[b_idx + 0] = 255 if s == SurfaceType.SAND_BANK else 0
		bytes_b[b_idx + 1] = 255 if s == SurfaceType.WATER else 0
		bytes_b[b_idx + 2] = 255 if s == SurfaceType.CAMP_PAD_OR_BUILDING else 0
		bytes_b[b_idx + 3] = 255

	var img_a: Image = Image.create_from_data(resolution, resolution, false, Image.FORMAT_RGBA8, bytes_a)
	var img_b: Image = Image.create_from_data(resolution, resolution, false, Image.FORMAT_RGBA8, bytes_b)

	var tex_a: ImageTexture = ImageTexture.create_from_image(img_a)
	var tex_b: ImageTexture = ImageTexture.create_from_image(img_b)

	var out: Array[ImageTexture] = []
	out.append(tex_a)
	out.append(tex_b)
	return out
