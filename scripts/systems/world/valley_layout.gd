class_name ValleyLayout
extends RefCounted
## Definição geométrica centralizada da Fase 1 ("Camping Recanto do Pinhal", 260 m x 260 m).
## Fonte única de verdade para perímetro cercado, riacho, poço da nascente, ponte, trilhas, lotes e pontos cênicos.

const WORLD_SIZE: float = 260.0
const HALF_SIZE: float = 130.0
const HEIGHTMAP_RES: int = 257
const MASK_RES: int = 520
const WATER_Y: float = 3.2
const RIVER_BED_Y: float = 1.4

# Perímetro cercado jogável do camping (~172 m x 156 m)
const FENCE_MIN_X: float = -86.0
const FENCE_MAX_X: float = 86.0
const FENCE_MIN_Z: float = -78.0
const FENCE_MAX_Z: float = 78.0
const GATE_CENTER_X: float = -10.0
const GATE_HALF_WIDTH: float = 5.5

# Pátio da Portaria, Recepção, Cantina e Área de Convivência
const VILLAGE_CENTER: Vector2 = Vector2(-18.0, 57.0)
const VILLAGE_HALF_SIZE: Vector2 = Vector2(15.5, 11.5)
const VILLAGE_Y: float = 6.15

const CONVIVENCIA_CENTER: Vector2 = Vector2(-26.0, 22.0)
const CONVIVENCIA_HALF_SIZE: Vector2 = Vector2(18.0, 12.0)
const CONVIVENCIA_Y: float = 6.10

const LAKE_CENTER: Vector2 = Vector2(20.0, -54.0)
const LAKE_RADIUS: float = 13.5

const BRIDGE_Z: float = 6.0
const BRIDGE_WEST_X: float = 11.0
const BRIDGE_EAST_X: float = 33.0
const BRIDGE_DECK_Y: float = 6.0
const BRIDGE_WIDTH: float = 5.4

const MAIN_ROAD_HALF_WIDTH: float = 2.5
const MAIN_ROAD_HALF_BLEND: float = 5.5
const DIRT_ROAD_HALF_WIDTH: float = 1.7
const DIRT_ROAD_HALF_BLEND: float = 4.2

const OVERLOOK_POS: Vector2 = Vector2(64.0, -48.0)
const OVERLOOK_Y: float = 10.6

var main_road_points: PackedVector2Array = PackedVector2Array()
var main_road_heights: PackedFloat32Array = PackedFloat32Array()
var dirt_roads: Array[PackedVector2Array] = []
var dirt_road_heights: Array[PackedFloat32Array] = []
var camp_lots: Array[Dictionary] = []
var scenic_spots: Array[Dictionary] = []


func _init() -> void:
	_build_splines()
	_build_camp_lots()
	_build_scenic_spots()


## Retorna a coordenada X central do Riacho das Pedras para uma dada coordenada Z.
func river_center_x(z: float) -> float:
	var wave: float = sin((z - BRIDGE_Z) * 0.042) * 7.5
	var bridge_flatten: float = 1.0 - exp(-pow((z - BRIDGE_Z) / 18.0, 2.0))
	var pond_blend: float = clampf((z - LAKE_CENTER.y) / 18.0, 0.0, 1.0)
	var base_x: float = lerpf(LAKE_CENTER.x, 22.0 + wave, pond_blend)
	return lerpf(22.0, base_x, bridge_flatten)


## Distância assinada aproximada até o corpo d'água (negativa dentro da água, positiva fora).
func water_distance(x: float, z: float) -> float:
	var lake_dist: float = Vector2(x, z).distance_to(LAKE_CENTER) - LAKE_RADIUS
	if z < LAKE_CENTER.y:
		# Poço da Nascente nasce diretamente encostado na colina arborizada Norte (sem fenda artificial no horizonte)
		return lake_dist
	if z > FENCE_MAX_Z + 12.0:
		# Riacho desaparece suavemente sob a mata da colina Sul fora do camping
		var rx_end: float = river_center_x(FENCE_MAX_Z + 12.0)
		return Vector2(x - rx_end, z - (FENCE_MAX_Z + 12.0)).length() - 5.2
	var rx: float = river_center_x(z)
	var river_half_w: float = 5.4 + 0.8 * sin(z * 0.06)
	var river_dist: float = absf(x - rx) - river_half_w
	return minf(lake_dist, river_dist)


## Retorna verdadeiro se (x, z) estiver sob o vão livre da ponte sobre o riacho.
func is_under_bridge_span(x: float, z: float, extra_x: float = 0.0, extra_z: float = 3.0) -> bool:
	return (
		x >= (BRIDGE_WEST_X + extra_x)
		and x <= (BRIDGE_EAST_X - extra_x)
		and absf(z - BRIDGE_Z) <= (BRIDGE_WIDTH * 0.5 + extra_z)
	)


func bridge_center_world() -> Vector3:
	return Vector3((BRIDGE_WEST_X + BRIDGE_EAST_X) * 0.5, BRIDGE_DECK_Y, BRIDGE_Z)


func bridge_length() -> float:
	return BRIDGE_EAST_X - BRIDGE_WEST_X


## Verifica se (x, z) está dentro da área cercada do camping.
func is_inside_fence(x: float, z: float, margin: float = 0.0) -> bool:
	return (
		x >= (FENCE_MIN_X + margin)
		and x <= (FENCE_MAX_X - margin)
		and z >= (FENCE_MIN_Z + margin)
		and z <= (FENCE_MAX_Z - margin)
	)


## Distância assinada ao perímetro da cerca (negativa dentro, 0 na cerca, positiva fora).
func fence_signed_distance(x: float, z: float) -> float:
	var dx: float = maxf(FENCE_MIN_X - x, x - FENCE_MAX_X)
	var dz: float = maxf(FENCE_MIN_Z - z, z - FENCE_MAX_Z)
	if dx > 0.0 and dz > 0.0:
		return Vector2(dx, dz).length()
	return maxf(dx, dz)


## Verifica distância até o pátio da Portaria / Recepção.
func village_rect_distance(x: float, z: float) -> float:
	return _rounded_rect_distance(x, z, VILLAGE_CENTER, VILLAGE_HALF_SIZE, 6.0)


## Verifica distância até a área de Serviços e Convivência (Vestiário, Redário, Fogueira).
func convivencia_rect_distance(x: float, z: float) -> float:
	return _rounded_rect_distance(x, z, CONVIVENCIA_CENTER, CONVIVENCIA_HALF_SIZE, 6.0)


## Verifica se (x, z) está dentro de um lote de acampamento preparado (para permitir armar barraca/fogueira).
func get_camp_lot_at(x: float, z: float, pad_margin: float = 0.0) -> Dictionary:
	var p := Vector2(x, z)
	for lot: Dictionary in camp_lots:
		var center: Vector2 = lot["pos"]
		var r: float = float(lot["radius"]) + pad_margin
		if p.distance_to(center) <= r:
			return lot
	return {}


func is_inside_camp_lot(x: float, z: float, pad_margin: float = 0.0) -> bool:
	return not get_camp_lot_at(x, z, pad_margin).is_empty()


func _rounded_rect_distance(
	x: float, z: float, center: Vector2, half_size: Vector2, corner_r: float
) -> float:
	var inner_half: Vector2 = half_size - Vector2(corner_r, corner_r)
	var dx: float = maxf(absf(x - center.x) - inner_half.x, 0.0)
	var dz: float = maxf(absf(z - center.y) - inner_half.y, 0.0)
	return maxf(Vector2(dx, dz).length() - corner_r, 0.0)


func _build_splines() -> void:
	# Alameda principal de cascalho: estrada externa -> Portaria -> Recepção -> Convivência -> cabeceira Oeste da ponte
	var main_ctrl: Array[Vector2] = [
		Vector2(-12.0, 122.0),
		Vector2(-10.0, 100.0),
		Vector2(-10.0, 78.0),
		Vector2(-10.0, 56.0),
		Vector2(-8.0, 36.0),
		Vector2(-6.0, 18.0),
		Vector2(0.0, 8.0),
		Vector2(6.0, BRIDGE_Z),
		Vector2(BRIDGE_WEST_X, BRIDGE_Z),
	]
	main_road_points = _sample_centripetal_catmull_rom(main_ctrl, 2.0)

	# Trilha 1 (Oeste): circuito de terra batida pelo Bosque dos Pinheiros ligando os Lotes 01 a 05
	var dirt_west_loop: Array[Vector2] = [
		Vector2(-32.0, 52.0),
		Vector2(-44.0, 42.0),
		Vector2(-56.0, 22.0),
		Vector2(-60.0, -4.0),
		Vector2(-50.0, -34.0),
		Vector2(-26.0, -44.0),
		Vector2(-10.0, -24.0),
		Vector2(-6.0, 14.0),
	]
	dirt_roads.append(_sample_centripetal_catmull_rom(dirt_west_loop, 2.0))

	# Trilha 2 (Nordeste): parte da cabeceira Leste da ponte e sobe suavemente até o Mirante da Serra
	var dirt_overlook: Array[Vector2] = [
		Vector2(BRIDGE_EAST_X, BRIDGE_Z),
		Vector2(38.0, BRIDGE_Z),
		Vector2(46.0, 3.0),
		Vector2(52.0, -8.0),
		Vector2(54.0, -22.0),
		Vector2(58.0, -36.0),
		OVERLOOK_POS,
	]
	dirt_roads.append(_sample_centripetal_catmull_rom(dirt_overlook, 2.0))

	# Trilha 3 (Sudeste): ramal suave à margem Leste descendo até o Lote Ribeirinho e a Prainha do Riacho
	var dirt_riverbank: Array[Vector2] = [
		Vector2(45.5, 9.0),
		Vector2(50.0, 20.0),
		Vector2(50.5, 33.0),
		Vector2(46.0, 46.0),
	]
	dirt_roads.append(_sample_centripetal_catmull_rom(dirt_riverbank, 2.0))


func _build_camp_lots() -> void:
	camp_lots = [
		{
			"id": &"lote_01",
			"name": "Lote 01 · Deck do Redário",
			"pos": Vector2(-46.0, 26.0),
			"radius": 5.5,
			"target_y": 6.5,
			"style": &"deck",
			"yaw": -0.65,
		},
		{
			"id": &"lote_02",
			"name": "Lote 02 · Pinhal Oeste",
			"pos": Vector2(-72.0, -4.0),
			"radius": 5.5,
			"target_y": 6.9,
			"style": &"gravel",
			"yaw": -PI * 0.5,
		},
		{
			"id": &"lote_03",
			"name": "Lote 03 · Deck do Bosque",
			"pos": Vector2(-54.0, -50.0),
			"radius": 5.5,
			"target_y": 7.0,
			"style": &"deck",
			"yaw": -2.2,
		},
		{
			"id": &"lote_04",
			"name": "Lote 04 · Vista da Nascente",
			"pos": Vector2(-18.0, -56.0),
			"radius": 5.5,
			"target_y": 6.2,
			"style": &"gravel",
			"yaw": -1.2,
		},
		{
			"id": &"lote_05",
			"name": "Lote 05 · Coração do Pinhal",
			"pos": Vector2(-32.0, -14.0),
			"radius": 5.8,
			"target_y": 6.7,
			"style": &"gravel",
			"yaw": 0.5,
		},
		{
			"id": &"lote_06",
			"name": "Lote 06 · Deck Ribeirinho",
			"pos": Vector2(60.0, 28.0),
			"radius": 5.5,
			"target_y": 5.8,
			"style": &"deck",
			"yaw": PI * 0.5,
		},
		{
			"id": &"lote_07",
			"name": "Lote 07 · Clareira da Mata",
			"pos": Vector2(66.0, -14.0),
			"radius": 6.8,
			"target_y": 7.6,
			"style": &"clearing",
			"yaw": PI * 0.5,
		},
	]


func _build_scenic_spots() -> void:
	scenic_spots = [
		{
			"id": &"poco_da_nascente",
			"name": "Poço da Nascente",
			"pos": Vector2(1.0, -54.0),
			"radius": 7.5,
			"target_y": 5.4,
			"tags": [&"lake", &"water", &"forest"],
		},
		{
			"id": &"ponte_do_riacho",
			"name": "Ponte do Riacho",
			"pos": Vector2(3.0, 17.0),
			"radius": 6.5,
			"target_y": 6.1,
			"tags": [&"river", &"bridge", &"road"],
		},
		{
			"id": &"mirante_da_serra",
			"name": "Mirante da Serra",
			"pos": OVERLOOK_POS,
			"radius": 8.0,
			"target_y": OVERLOOK_Y,
			"tags": [&"overlook", &"vista", &"signal"],
		},
		{
			"id": &"prainha_do_riacho",
			"name": "Prainha do Riacho",
			"pos": Vector2(45.0, 47.0),
			"radius": 7.0,
			"target_y": 5.1,
			"tags": [&"river", &"camp", &"bank"],
		},
		{
			"id": &"clareira_mata_funda",
			"name": "Clareira da Mata Funda",
			"pos": Vector2(62.0, -18.5),
			"radius": 7.5,
			"target_y": 7.6,
			"tags": [&"deep_forest", &"camp", &"night_wildlife"],
		},
	]


## Spline Catmull-Rom centrípeta (alpha = 0.5): evita laços/overshoot em curvas fechadas.
func _sample_centripetal_catmull_rom(control_points: Array[Vector2], spacing: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	if control_points.size() < 2:
		return result

	var pts: Array[Vector2] = []
	var first_ext: Vector2 = control_points[0] + (control_points[0] - control_points[1])
	var last_idx: int = control_points.size() - 1
	var last_ext: Vector2 = control_points[last_idx] + (control_points[last_idx] - control_points[last_idx - 1])
	pts.append(first_ext)
	for p: Vector2 in control_points:
		pts.append(p)
	pts.append(last_ext)

	for i: int in range(1, pts.size() - 2):
		var p0: Vector2 = pts[i - 1]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[i + 2]

		var seg_len: float = p1.distance_to(p2)
		var steps: int = maxi(2, int(ceilf(seg_len / spacing)))
		var t0: float = 0.0
		var t1: float = t0 + pow(maxf(p0.distance_to(p1), 0.001), 0.5)
		var t2: float = t1 + pow(maxf(p1.distance_to(p2), 0.001), 0.5)
		var t3: float = t2 + pow(maxf(p2.distance_to(p3), 0.001), 0.5)

		for s: int in steps:
			if i > 1 and s == 0:
				continue
			var u: float = lerpf(t1, t2, float(s) / float(steps))
			result.append(_eval_catmull(p0, p1, p2, p3, t0, t1, t2, t3, u))

	result.append(control_points[last_idx])
	return result


func _eval_catmull(
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	t0: float, t1: float, t2: float, t3: float, t: float
) -> Vector2:
	var a1: Vector2 = ((t1 - t) / (t1 - t0)) * p0 + ((t - t0) / (t1 - t0)) * p1
	var a2: Vector2 = ((t2 - t) / (t2 - t1)) * p1 + ((t - t1) / (t2 - t1)) * p2
	var a3: Vector2 = ((t3 - t) / (t3 - t2)) * p2 + ((t - t2) / (t3 - t2)) * p3
	var b1: Vector2 = ((t2 - t) / (t2 - t0)) * a1 + ((t - t0) / (t2 - t0)) * a2
	var b2: Vector2 = ((t3 - t) / (t3 - t1)) * a2 + ((t - t1) / (t3 - t1)) * a3
	return ((t2 - t) / (t2 - t1)) * b1 + ((t - t1) / (t2 - t1)) * b2
