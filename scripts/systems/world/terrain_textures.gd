class_name TerrainTextures
extends RefCounted
## Gera texturas estilizadas tileáveis nítidas (albedo+height em RGBA8 e normal map) sem cache estático vazando ObjectDB.
## Usado pelo shader do terreno com height-based blending para eliminar o efeito blur fosco das estradas.

const TEX_SIZE: int = 128

var grass_albedo_h: ImageTexture = null
var forest_albedo_h: ImageTexture = null
var dirt_albedo_h: ImageTexture = null
var gravel_albedo_h: ImageTexture = null
var sand_albedo_h: ImageTexture = null


func generate_all() -> void:
	grass_albedo_h = _build_grass_texture()
	forest_albedo_h = _build_forest_texture()
	dirt_albedo_h = _build_dirt_texture()
	gravel_albedo_h = _build_gravel_texture()
	sand_albedo_h = _build_sand_texture()


func _build_grass_texture() -> ImageTexture:
	var n1: FastNoiseLite = _make_seamless_noise(101, 0.08, 3)
	var n2: FastNoiseLite = _make_seamless_noise(202, 0.24, 2)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 4)

	for y: int in TEX_SIZE:
		for x: int in TEX_SIZE:
			var a: float = _tile_noise(n1, x, y) * 0.5 + 0.5
			var b: float = _tile_noise(n2, x, y) * 0.5 + 0.5
			# Paleta natural de campina serrana (verde sálvia/musgo acolhedor, sem verde neon artificial)
			var blade: float = sin(float(x) * 0.55 + a * 5.0) * 0.5 + 0.5
			var h: float = clampf(a * 0.48 + b * 0.34 + blade * 0.18, 0.0, 1.0)
			var col: Color = Color(0.25, 0.39, 0.19).lerp(Color(0.36, 0.49, 0.24), h)
			if b > 0.78:
				col = col.lerp(Color(0.41, 0.51, 0.25), 0.28)
			_write_rgba(bytes, x, y, col, h)

	return _finalize_texture(bytes)


func _build_forest_texture() -> ImageTexture:
	var n1: FastNoiseLite = _make_seamless_noise(303, 0.07, 3)
	var n2: FastNoiseLite = _make_seamless_noise(404, 0.28, 2)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 4)

	for y: int in TEX_SIZE:
		for x: int in TEX_SIZE:
			var a: float = _tile_noise(n1, x, y) * 0.5 + 0.5
			var b: float = _tile_noise(n2, x, y) * 0.5 + 0.5
			var needle: float = _hash2(x, y)
			# Solo de pinhal harmonizado com a campina: musgo macio + agulhas secas sutis
			var col: Color = Color(0.22, 0.34, 0.18).lerp(Color(0.31, 0.30, 0.19), smoothstep(0.40, 0.78, a))
			var h: float = clampf(a * 0.50 + b * 0.35 + needle * 0.15, 0.0, 1.0)
			if needle > 0.87:
				col = col.lerp(Color(0.41, 0.33, 0.21), 0.55)
				h = minf(h + 0.18, 1.0)
			elif b < 0.24:
				col = col.darkened(0.10)
			_write_rgba(bytes, x, y, col, h)

	return _finalize_texture(bytes)


func _build_dirt_texture() -> ImageTexture:
	var n1: FastNoiseLite = _make_seamless_noise(505, 0.08, 3)
	var n2: FastNoiseLite = _make_seamless_noise(606, 0.32, 2)
	var pebbles: Array[Vector3] = _scatter_tile_pebbles(707, 62, 2.0, 4.4)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 4)

	for y: int in TEX_SIZE:
		for x: int in TEX_SIZE:
			var a: float = _tile_noise(n1, x, y) * 0.5 + 0.5
			var b: float = _tile_noise(n2, x, y) * 0.5 + 0.5
			# Terra batida quente com grãos e pequenas pedrinhas embutidas
			var col: Color = Color(0.46, 0.35, 0.24).lerp(Color(0.60, 0.48, 0.34), a * 0.7 + b * 0.3)
			var h: float = clampf(0.32 + a * 0.34 + b * 0.20, 0.0, 1.0)

			var peb: float = _sample_pebbles(pebbles, float(x), float(y))
			if peb > 0.0:
				col = col.lerp(Color(0.64, 0.59, 0.52), peb * 0.72)
				h = clampf(h + peb * 0.38, 0.0, 1.0)
			_write_rgba(bytes, x, y, col, h)

	return _finalize_texture(bytes)


func _build_gravel_texture() -> ImageTexture:
	var n1: FastNoiseLite = _make_seamless_noise(808, 0.12, 2)
	var pebbles_big: Array[Vector3] = _scatter_tile_pebbles(909, 130, 3.0, 6.2)
	var pebbles_small: Array[Vector3] = _scatter_tile_pebbles(919, 180, 1.6, 3.2)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 4)

	for y: int in TEX_SIZE:
		for x: int in TEX_SIZE:
			var base_n: float = _tile_noise(n1, x, y) * 0.5 + 0.5
			# Leito de terra/areia fina sob brita quente estilizada (sem brilho branco estourado)
			var col: Color = Color(0.39, 0.36, 0.31).lerp(Color(0.47, 0.44, 0.38), base_n)
			var h: float = 0.24 + base_n * 0.16

			var p_big: Vector2 = _sample_pebbles_with_id(pebbles_big, float(x), float(y))
			var p_sm: Vector2 = _sample_pebbles_with_id(pebbles_small, float(x), float(y))
			if p_big.x > 0.0:
				var tone: float = lerpf(0.46, 0.61, p_big.y)
				var stone_col := Color(tone, tone * 0.95, tone * 0.88)
				col = col.lerp(stone_col, p_big.x)
				h = maxf(h, 0.45 + p_big.x * 0.52)
			elif p_sm.x > 0.0:
				var tone_s: float = lerpf(0.41, 0.56, p_sm.y)
				var stone_s := Color(tone_s, tone_s * 0.94, tone_s * 0.86)
				col = col.lerp(stone_s, p_sm.x * 0.88)
				h = maxf(h, 0.36 + p_sm.x * 0.42)
			_write_rgba(bytes, x, y, col, clampf(h, 0.0, 1.0))

	return _finalize_texture(bytes)


func _build_sand_texture() -> ImageTexture:
	var n1: FastNoiseLite = _make_seamless_noise(1111, 0.09, 3)
	var pebbles: Array[Vector3] = _scatter_tile_pebbles(1212, 95, 2.4, 5.2)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 4)

	for y: int in TEX_SIZE:
		for x: int in TEX_SIZE:
			var a: float = _tile_noise(n1, x, y) * 0.5 + 0.5
			var col: Color = Color(0.61, 0.55, 0.43).lerp(Color(0.73, 0.67, 0.54), a)
			var h: float = 0.26 + a * 0.22
			var p: Vector2 = _sample_pebbles_with_id(pebbles, float(x), float(y))
			if p.x > 0.0:
				var st_col: Color = Color(0.52, 0.51, 0.48).lerp(Color(0.68, 0.64, 0.58), p.y)
				col = col.lerp(st_col, p.x * 0.85)
				h = maxf(h, 0.42 + p.x * 0.45)
			_write_rgba(bytes, x, y, col, clampf(h, 0.0, 1.0))

	return _finalize_texture(bytes)


func _make_seamless_noise(seed_val: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


## Amostra ruído 4D-emulado em toro 2D para tile perfeito sem costuras nas bordas.
func _tile_noise(n: FastNoiseLite, x: int, y: int) -> float:
	var u: float = float(x) / float(TEX_SIZE)
	var v: float = float(y) / float(TEX_SIZE)
	var r: float = float(TEX_SIZE) / TAU
	var a: float = u * TAU
	var b: float = v * TAU
	var nx: float = cos(a) * r
	var ny: float = sin(a) * r
	var nz: float = cos(b) * r + sin(b) * r * 0.5
	return n.get_noise_3d(nx, ny, nz)


func _scatter_tile_pebbles(seed_val: int, count: int, min_r: float, max_r: float) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var out: Array[Vector3] = []
	for _i: int in count:
		out.append(Vector3(
			rng.randf_range(0.0, float(TEX_SIZE)),
			rng.randf_range(0.0, float(TEX_SIZE)),
			rng.randf_range(min_r, max_r)
		))
	return out


func _sample_pebbles(pebbles: Array[Vector3], fx: float, fy: float) -> float:
	var best: float = 0.0
	var sz: float = float(TEX_SIZE)
	var half: float = sz * 0.5
	for p: Vector3 in pebbles:
		var dx: float = absf(fx - p.x)
		if dx > half:
			dx = sz - dx
		var dy: float = absf(fy - p.y)
		if dy > half:
			dy = sz - dy
		var d2: float = dx * dx + dy * dy
		var r2: float = p.z * p.z
		if d2 < r2:
			var t: float = 1.0 - sqrt(d2) / p.z
			best = maxf(best, smoothstep(0.0, 0.55, t))
	return best


func _sample_pebbles_with_id(pebbles: Array[Vector3], fx: float, fy: float) -> Vector2:
	var best: float = 0.0
	var best_id: float = 0.5
	var sz: float = float(TEX_SIZE)
	var half: float = sz * 0.5
	for i: int in pebbles.size():
		var p: Vector3 = pebbles[i]
		var dx: float = absf(fx - p.x)
		if dx > half:
			dx = sz - dx
		var dy: float = absf(fy - p.y)
		if dy > half:
			dy = sz - dy
		var d2: float = dx * dx + dy * dy
		var r2: float = p.z * p.z
		if d2 < r2:
			var t: float = smoothstep(0.0, 0.45, 1.0 - sqrt(d2) / p.z)
			if t > best:
				best = t
				best_id = fmod(float(i) * 0.6180339, 1.0)
	return Vector2(best, best_id)


func _hash2(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) ^ 1274126177
	n = (n ^ (n >> 13)) * 1274126177
	return float(n & 0xFFFF) / 65535.0


func _write_rgba(bytes: PackedByteArray, x: int, y: int, col: Color, height_val: float) -> void:
	var idx: int = (y * TEX_SIZE + x) * 4
	bytes[idx + 0] = clampi(int(roundf(col.r * 255.0)), 0, 255)
	bytes[idx + 1] = clampi(int(roundf(col.g * 255.0)), 0, 255)
	bytes[idx + 2] = clampi(int(roundf(col.b * 255.0)), 0, 255)
	bytes[idx + 3] = clampi(int(roundf(height_val * 255.0)), 0, 255)


func _finalize_texture(bytes: PackedByteArray) -> ImageTexture:
	var img: Image = Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
