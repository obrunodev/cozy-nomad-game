class_name ValleyLayout
extends RefCounted
## Definição geométrica centralizada do Vale 1 km x 1 km (fonte única de verdade).
## Centraliza lago de nascente, rio, ponte sólida, platô do vilarejo, estradas e pontos cênicos.

const WORLD_SIZE: float = 1000.0
const HALF_SIZE: float = 500.0
const HEIGHTMAP_RES: int = 251
const MASK_RES: int = 500
const WATER_Y: float = 3.5
const RIVER_BED_Y: float = 1.6

const VILLAGE_CENTER: Vector2 = Vector2(-210.0, 90.0)
const VILLAGE_HALF_SIZE: Vector2 = Vector2(54.0, 44.0)
const VILLAGE_Y: float = 9.0

const LAKE_CENTER: Vector2 = Vector2(15.0, -205.0)
const LAKE_RADIUS: float = 58.0

const BRIDGE_Z: float = 40.0
const BRIDGE_WEST_X: float = -24.0
const BRIDGE_EAST_X: float = 44.0
const BRIDGE_DECK_Y: float = 7.6
const BRIDGE_WIDTH: float = 8.4

const MAIN_ROAD_HALF_WIDTH: float = 4.0
const MAIN_ROAD_HALF_BLEND: float = 11.0
const DIRT_ROAD_HALF_WIDTH: float = 2.8
const DIRT_ROAD_HALF_BLEND: float = 8.0

var main_road_points: PackedVector2Array = PackedVector2Array()
var main_road_heights: PackedFloat32Array = PackedFloat32Array()
var dirt_roads: Array[PackedVector2Array] = []
var dirt_road_heights: Array[PackedFloat32Array] = []
var scenic_spots: Array[Dictionary] = []


func _init() -> void:
	_build_splines()
	_build_scenic_spots()


## Retorna a coordenada X central do rio para uma dada coordenada Z (para z >= LAKE_CENTER.y).
func river_center_x(z: float) -> float:
	var t: float = clampf((z - LAKE_CENTER.y) / 705.0, 0.0, 1.0)
	var base_x: float = lerpf(LAKE_CENTER.x, 10.0, minf(t * 2.5, 1.0))
	var wave: float = sin((z - BRIDGE_Z) * 0.0085) * 42.0
	# Mantém o trecho sob a ponte bem alinhado ao centro do vão (x = 10.0 em z = 40.0)
	var bridge_flatten: float = 1.0 - exp(-pow((z - BRIDGE_Z) / 55.0, 2.0))
	return lerpf(10.0, base_x + wave, bridge_flatten)


## Distância assinada aproximada até o corpo d'água (negativa dentro da água, positiva fora).
func water_distance(x: float, z: float) -> float:
	var lake_dist: float = Vector2(x, z).distance_to(LAKE_CENTER) - LAKE_RADIUS
	if z < LAKE_CENTER.y:
		return lake_dist
	var rx: float = river_center_x(z)
	var river_half_w: float = 11.5 + 2.0 * sin(z * 0.015)
	var river_dist: float = absf(x - rx) - river_half_w
	return minf(lake_dist, river_dist)


## Retorna verdadeiro se (x, z) estiver sob o vão livre da ponte (onde o rio passa por baixo).
func is_under_bridge_span(x: float, z: float, extra_x: float = 0.0, extra_z: float = 6.0) -> bool:
	return (
		x >= (BRIDGE_WEST_X + extra_x)
		and x <= (BRIDGE_EAST_X - extra_x)
		and absf(z - BRIDGE_Z) <= (BRIDGE_WIDTH * 0.5 + extra_z)
	)


func bridge_center_world() -> Vector3:
	return Vector3((BRIDGE_WEST_X + BRIDGE_EAST_X) * 0.5, BRIDGE_DECK_Y, BRIDGE_Z)


func bridge_length() -> float:
	return BRIDGE_EAST_X - BRIDGE_WEST_X


## Verifica distância até o platô do vilarejo (retângulo com cantos suavemente arredondados).
func village_rect_distance(x: float, z: float) -> float:
	var corner_r: float = 12.0
	var inner_half: Vector2 = VILLAGE_HALF_SIZE - Vector2(corner_r, corner_r)
	var dx: float = maxf(absf(x - VILLAGE_CENTER.x) - inner_half.x, 0.0)
	var dz: float = maxf(absf(z - VILLAGE_CENTER.y) - inner_half.y, 0.0)
	return maxf(Vector2(dx, dz).length() - corner_r, 0.0)


func _build_splines() -> void:
	# Estrada principal: começa na cabeceira Leste da ponte, contorna Leste -> Norte (atrás do lago)
	# -> Oeste -> passa pelo vilarejo -> chega na cabeceira Oeste da ponte.
	var main_ctrl: Array[Vector2] = [
		Vector2(BRIDGE_EAST_X, BRIDGE_Z),
		Vector2(72.0, BRIDGE_Z),
		Vector2(155.0, 52.0),
		Vector2(245.0, -35.0),
		Vector2(250.0, -175.0),
		Vector2(175.0, -295.0),
		Vector2(25.0, -335.0),
		Vector2(-150.0, -305.0),
		Vector2(-265.0, -205.0),
		Vector2(-290.0, -55.0),
		Vector2(-245.0, 50.0),
		Vector2(-156.0, 88.0),
		Vector2(-102.0, 62.0),
		Vector2(-52.0, BRIDGE_Z),
		Vector2(BRIDGE_WEST_X, BRIDGE_Z),
	]
	main_road_points = _sample_centripetal_catmull_rom(main_ctrl, 4.0)

	# Ramal 1 (Nordeste): leva ao Mirante do Pinhal
	var dirt_overlook: Array[Vector2] = [
		Vector2(245.0, -175.0),
		Vector2(278.0, -205.0),
		Vector2(305.0, -242.0),
		Vector2(315.0, -275.0),
	]
	dirt_roads.append(_sample_centripetal_catmull_rom(dirt_overlook, 4.0))

	# Ramal 2 (Sudeste): desce até a Prainha do Rio (mantendo folga segura da calha do rio)
	var dirt_riverbank: Array[Vector2] = [
		Vector2(155.0, 52.0),
		Vector2(165.0, 125.0),
		Vector2(138.0, 190.0),
		Vector2(94.0, 224.0),
	]
	dirt_roads.append(_sample_centripetal_catmull_rom(dirt_riverbank, 4.0))

	# Ramal 3 (Sudoeste): entra na floresta até a Clareira dos Pinheiros
	var dirt_clearing: Array[Vector2] = [
		Vector2(-210.0, 134.0),
		Vector2(-235.0, 200.0),
		Vector2(-278.0, 255.0),
		Vector2(-315.0, 295.0),
	]
	dirt_roads.append(_sample_centripetal_catmull_rom(dirt_clearing, 4.0))


func _build_scenic_spots() -> void:
	scenic_spots = [
		{
			"id": &"lago_das_pinhas",
			"name": "Lago das Pinhas",
			"pos": Vector2(88.0, -210.0),
			"radius": 18.0,
			"target_y": 6.4,
			"tags": [&"lake", &"water", &"forest"],
		},
		{
			"id": &"ponte_do_vale",
			"name": "Vista da Ponte do Vale",
			"pos": Vector2(-58.0, 82.0),
			"radius": 16.0,
			"target_y": 8.2,
			"tags": [&"river", &"bridge", &"road"],
		},
		{
			"id": &"mirante_pinhal",
			"name": "Mirante do Pinhal",
			"pos": Vector2(315.0, -275.0),
			"radius": 20.0,
			"target_y": 17.5,
			"tags": [&"overlook", &"vista", &"signal"],
		},
		{
			"id": &"prainha_do_rio",
			"name": "Prainha do Rio",
			"pos": Vector2(96.0, 224.0),
			"radius": 14.0,
			"target_y": 7.6,
			"tags": [&"river", &"camp", &"bank"],
		},
		{
			"id": &"clareira_pinheiros",
			"name": "Clareira dos Pinheiros",
			"pos": Vector2(-315.0, 295.0),
			"radius": 20.0,
			"target_y": 10.5,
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
