class_name TerrainGenerator
extends RefCounted
## Gerador determinístico do terreno da Fase 1 ("Camping Recanto do Pinhal", 260 m x 260 m).
## Ordem fixa: 1) Anfiteatro + colinas externas -> 2) Riacho e poço -> 3) Platôs e lotes -> 4) Trilhas SDF (<= 10%) -> 5) Ponte -> 6) SurfaceMask.

const MAP_SEED: int = 472026
const MAX_ROAD_GRADE: float = 0.080

var layout: ValleyLayout = null
var surface_mask: SurfaceMask = null
var grid_res: int = ValleyLayout.HEIGHTMAP_RES
var cell_size: float = ValleyLayout.WORLD_SIZE / float(ValleyLayout.HEIGHTMAP_RES - 1)
var heights: PackedFloat32Array = PackedFloat32Array()


func generate(p_layout: ValleyLayout) -> void:
	layout = p_layout
	grid_res = ValleyLayout.HEIGHTMAP_RES
	cell_size = ValleyLayout.WORLD_SIZE / float(grid_res - 1)
	surface_mask = SurfaceMask.new(ValleyLayout.WORLD_SIZE, ValleyLayout.MASK_RES)
	heights.resize(grid_res * grid_res)

	_step_1_base_relief()
	_step_2_hydrography_and_banks()
	_step_3_camp_plateaus_and_lots()
	_step_4_carve_roads_with_grade_limit()
	_step_5_finalize_bridge_abutments_and_channel()
	_step_6_paint_surface_mask()


## Consulta exata na grade de relevo (alinhada à triangulação 10 -> 01 do HeightMapShape3D no Jolt).
func height_at(world_x: float, world_z: float) -> float:
	var fx: float = clampf((world_x + ValleyLayout.HALF_SIZE) / cell_size, 0.0, float(grid_res - 1))
	var fz: float = clampf((world_z + ValleyLayout.HALF_SIZE) / cell_size, 0.0, float(grid_res - 1))
	var ix: int = mini(int(floorf(fx)), grid_res - 2)
	var iz: int = mini(int(floorf(fz)), grid_res - 2)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)

	var h00: float = heights[iz * grid_res + ix]
	var h10: float = heights[iz * grid_res + ix + 1]
	var h01: float = heights[(iz + 1) * grid_res + ix]
	var h11: float = heights[(iz + 1) * grid_res + ix + 1]

	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


## Inclinação máxima local (tan(theta) = dy / dx) em torno de (x, z).
func slope_at(world_x: float, world_z: float, sample_step: float = 1.5) -> float:
	var hx_pos: float = height_at(world_x + sample_step, world_z)
	var hx_neg: float = height_at(world_x - sample_step, world_z)
	var hz_pos: float = height_at(world_x, world_z + sample_step)
	var hz_neg: float = height_at(world_x, world_z - sample_step)
	var dx: float = (hx_pos - hx_neg) / (sample_step * 2.0)
	var dz: float = (hz_pos - hz_neg) / (sample_step * 2.0)
	return sqrt(dx * dx + dz * dz)


## Constrói a malha visual (ArrayMesh) com a mesma triangulação do HeightMapShape3D.
func build_terrain_mesh() -> ArrayMesh:
	var vert_count: int = grid_res * grid_res
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	vertices.resize(vert_count)
	normals.resize(vert_count)
	uvs.resize(vert_count)

	var inv_res: float = 1.0 / float(grid_res - 1)
	for iz: int in grid_res:
		var wz: float = -ValleyLayout.HALF_SIZE + float(iz) * cell_size
		var vz: float = float(iz) * inv_res
		for ix: int in grid_res:
			var wx: float = -ValleyLayout.HALF_SIZE + float(ix) * cell_size
			var idx: int = iz * grid_res + ix
			vertices[idx] = Vector3(wx, heights[idx], wz)
			uvs[idx] = Vector2(float(ix) * inv_res, vz)

	for iz: int in grid_res:
		var iz_prev: int = maxi(iz - 1, 0)
		var iz_next: int = mini(iz + 1, grid_res - 1)
		for ix: int in grid_res:
			var ix_prev: int = maxi(ix - 1, 0)
			var ix_next: int = mini(ix + 1, grid_res - 1)
			var hl: float = heights[iz * grid_res + ix_prev]
			var hr: float = heights[iz * grid_res + ix_next]
			var hu: float = heights[iz_prev * grid_res + ix]
			var hd: float = heights[iz_next * grid_res + ix]
			var span_x: float = float(ix_next - ix_prev) * cell_size
			var span_z: float = float(iz_next - iz_prev) * cell_size
			var n: Vector3 = Vector3((hl - hr) / span_x, 1.0, (hu - hd) / span_z).normalized()
			normals[iz * grid_res + ix] = n

	var quad_count: int = (grid_res - 1) * (grid_res - 1)
	var indices := PackedInt32Array()
	indices.resize(quad_count * 6)
	var ptr: int = 0
	for iz: int in (grid_res - 1):
		for ix: int in (grid_res - 1):
			var i00: int = iz * grid_res + ix
			var i10: int = i00 + 1
			var i01: int = (iz + 1) * grid_res + ix
			var i11: int = i01 + 1
			indices[ptr + 0] = i00
			indices[ptr + 1] = i10
			indices[ptr + 2] = i01
			indices[ptr + 3] = i10
			indices[ptr + 4] = i11
			indices[ptr + 5] = i01
			ptr += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Constrói o HeightMapShape3D exatamente a partir dos mesmos heights[].
func build_collision_shape() -> HeightMapShape3D:
	var shape := HeightMapShape3D.new()
	shape.map_width = grid_res
	shape.map_depth = grid_res
	shape.map_data = heights.duplicate()
	return shape


func _step_1_base_relief() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = MAP_SEED
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.48

	var detail := FastNoiseLite.new()
	detail.seed = MAP_SEED + 73
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.frequency = 0.032
	detail.fractal_octaves = 2

	for iz: int in grid_res:
		var wz: float = -ValleyLayout.HALF_SIZE + float(iz) * cell_size
		for ix: int in grid_res:
			var wx: float = -ValleyLayout.HALF_SIZE + float(ix) * cell_size
			# Relevo natural ondulado de serra (evita plano artificial, mantendo o camping confortável)
			var base: float = 6.7 + noise.get_noise_2d(wx, wz) * 1.9 + detail.get_noise_2d(wx, wz) * 0.45

			# Elevação suave no quadrante Nordeste para o Mirante da Serra
			var overlook_dist: float = Vector2(wx, wz).distance_to(ValleyLayout.OVERLOOK_POS)
			var overlook_boost: float = 4.2 * _smoothstep(54.0, 10.0, overlook_dist)

			# Colinas arborizadas fechando o horizonte 360° do lado de fora da cerca do camping
			var fdist: float = layout.fence_signed_distance(wx, wz)
			var rim: float = 0.0
			if fdist > 2.0:
				var rim_t: float = _smoothstep(2.0, 42.0, fdist)
				var rim_var: float = 0.78 + 0.44 * (noise.get_noise_2d(wx * 1.3, wz * 1.3) * 0.5 + 0.5)
				rim = 16.5 * rim_t * rim_var
				# Mantém corredor livre para a estrada de acesso saindo do Portão Sul
				if wz > ValleyLayout.FENCE_MAX_Z - 4.0:
					var gate_dx: float = absf(wx - ValleyLayout.GATE_CENTER_X)
					var gate_cut: float = _smoothstep(7.0, 22.0, gate_dx)
					rim *= gate_cut

			heights[iz * grid_res + ix] = maxf(base + overlook_boost + rim, ValleyLayout.WATER_Y + 1.6)


func _step_2_hydrography_and_banks() -> void:
	for iz: int in grid_res:
		var wz: float = -ValleyLayout.HALF_SIZE + float(iz) * cell_size
		for ix: int in grid_res:
			var wx: float = -ValleyLayout.HALF_SIZE + float(ix) * cell_size
			var wdist: float = layout.water_distance(wx, wz)
			if wdist < 13.0:
				var idx: int = iz * grid_res + ix
				var h: float = heights[idx]
				if wdist <= 0.0:
					var depth_t: float = clampf(-wdist / 4.2, 0.0, 1.0)
					var bed: float = lerpf(ValleyLayout.WATER_Y - 0.55, ValleyLayout.RIVER_BED_Y, depth_t)
					heights[idx] = minf(h, bed)
				else:
					var bank_t: float = _smoothstep(0.0, 13.0, wdist)
					var target_bank: float = lerpf(ValleyLayout.WATER_Y + 0.22, maxf(h, ValleyLayout.WATER_Y + 1.8), bank_t)
					heights[idx] = lerpf(target_bank, h, _smoothstep(4.5, 13.0, wdist))


func _step_3_camp_plateaus_and_lots() -> void:
	for iz: int in grid_res:
		var wz: float = -ValleyLayout.HALF_SIZE + float(iz) * cell_size
		for ix: int in grid_res:
			var wx: float = -ValleyLayout.HALF_SIZE + float(ix) * cell_size
			var idx: int = iz * grid_res + ix

			# 1) Pátio da Portaria / Recepção
			var vdist: float = layout.village_rect_distance(wx, wz)
			if vdist < 10.0:
				var vt: float = 1.0 - _smoothstep(0.0, 10.0, vdist)
				heights[idx] = lerpf(heights[idx], ValleyLayout.VILLAGE_Y, vt)

			# 2) Área de Convivência (Vestiário, Redário e Fogueira Coletiva)
			var cdist: float = layout.convivencia_rect_distance(wx, wz)
			if cdist < 10.0:
				var ct: float = 1.0 - _smoothstep(0.0, 10.0, cdist)
				heights[idx] = lerpf(heights[idx], ValleyLayout.CONVIVENCIA_Y, ct)

			if layout.water_distance(wx, wz) <= 3.5:
				continue

			# 3) Bolsões nivelados dos 7 lotes de acampamento
			for lot: Dictionary in layout.camp_lots:
				var lpos: Vector2 = lot["pos"]
				var lrad: float = float(lot["radius"])
				var ty: float = float(lot["target_y"])
				var d: float = Vector2(wx, wz).distance_to(lpos)
				if d < lrad + 6.5:
					var lt: float = 1.0 - _smoothstep(lrad, lrad + 6.5, d)
					heights[idx] = lerpf(heights[idx], ty, lt)

			# 4) Clareiras niveladas dos pontos cênicos
			for spot: Dictionary in layout.scenic_spots:
				var spos: Vector2 = spot["pos"]
				var srad: float = float(spot["radius"])
				var sy: float = float(spot["target_y"])
				var sd: float = Vector2(wx, wz).distance_to(spos)
				if sd < srad + 7.5:
					var st: float = 1.0 - _smoothstep(srad, srad + 7.5, sd)
					heights[idx] = lerpf(heights[idx], sy, st)


func _step_4_carve_roads_with_grade_limit() -> void:
	# Alameda principal (acesso Sul -> Portaria -> Recepção -> Convivência -> cabeceira Oeste da ponte)
	var start_main_h: float = ValleyLayout.VILLAGE_Y
	layout.main_road_heights = _build_smoothed_road_profile(
		layout.main_road_points, true, start_main_h, ValleyLayout.BRIDGE_DECK_Y, true
	)
	_carve_road_polyline(
		layout.main_road_points,
		layout.main_road_heights,
		ValleyLayout.MAIN_ROAD_HALF_WIDTH + 0.8,
		ValleyLayout.MAIN_ROAD_HALF_BLEND,
		true
	)

	# 3 trilhas internas de terra batida
	layout.dirt_road_heights.clear()
	for r_idx: int in layout.dirt_roads.size():
		var pts: PackedVector2Array = layout.dirt_roads[r_idx]
		var start_h: float = height_at(pts[0].x, pts[0].y)
		var end_h: float = height_at(pts[pts.size() - 1].x, pts[pts.size() - 1].y)
		if r_idx == 0:
			start_h = ValleyLayout.VILLAGE_Y
		elif r_idx == 1:
			# Trilha do Mirante parte exatamente da cabeceira Leste da ponte e sobe até OVERLOOK_Y
			start_h = ValleyLayout.BRIDGE_DECK_Y
			end_h = ValleyLayout.OVERLOOK_Y
		elif r_idx == 2:
			# Trilha da Prainha parte da trilha Leste e desce suavemente até a prainha
			end_h = 5.4
		var profile: PackedFloat32Array = _build_smoothed_road_profile(pts, true, start_h, end_h)
		layout.dirt_road_heights.append(profile)
		_carve_road_polyline(
			pts,
			profile,
			ValleyLayout.DIRT_ROAD_HALF_WIDTH + 0.8,
			ValleyLayout.DIRT_ROAD_HALF_BLEND,
			false
		)


func _step_5_finalize_bridge_abutments_and_channel() -> void:
	# Rebaixa todo o terreno sob o vão real da ponte (incluindo bordas do tabuleiro)
	# para evitar qualquer face coplanar (z-fighting) entre a estrada de cascalho/terra e o tabuleiro.
	var cut_west_x: float = ValleyLayout.BRIDGE_WEST_X - 0.5
	var cut_east_x: float = ValleyLayout.BRIDGE_EAST_X + 0.5
	for iz: int in grid_res:
		var wz: float = -ValleyLayout.HALF_SIZE + float(iz) * cell_size
		if absf(wz - ValleyLayout.BRIDGE_Z) > 14.0:
			continue
		for ix: int in grid_res:
			var wx: float = -ValleyLayout.HALF_SIZE + float(ix) * cell_size
			var idx: int = iz * grid_res + ix
			if wx >= cut_west_x and wx <= cut_east_x:
				if absf(wz - ValleyLayout.BRIDGE_Z) <= ValleyLayout.BRIDGE_WIDTH * 0.5 + 4.0:
					var edge_dist: float = minf(wx - cut_west_x, cut_east_x - wx)
					var clear_drop: float = lerpf(0.32, 4.4, _smoothstep(0.0, 5.8, edge_dist))
					heights[idx] = minf(heights[idx], ValleyLayout.BRIDGE_DECK_Y - clear_drop)
				if layout.water_distance(wx, wz) <= 1.2:
					heights[idx] = minf(heights[idx], ValleyLayout.RIVER_BED_Y + 0.2)


func _step_6_paint_surface_mask() -> void:
	var forest_noise := FastNoiseLite.new()
	forest_noise.seed = MAP_SEED + 311
	forest_noise.frequency = 0.026

	var mres: int = surface_mask.resolution
	for cz: int in mres:
		for cx: int in mres:
			var wp: Vector2 = surface_mask.cell_to_world_center(cx, cz)
			var wx: float = wp.x
			var wz: float = wp.y

			var h: float = height_at(wx, wz)
			var wdist: float = layout.water_distance(wx, wz)

			# 1) Água e margens de seixos/areia do Riacho das Pedras
			if wdist <= 0.4 or h <= ValleyLayout.WATER_Y + 0.05:
				surface_mask.set_surface_cell(cx, cz, SurfaceMask.SurfaceType.WATER)
				continue
			if wdist <= 3.6:
				surface_mask.set_surface_cell(cx, cz, SurfaceMask.SurfaceType.SAND_BANK)
				continue

			# 2) Solo de floresta predominante (bosques densos e fora da cerca) + clareiras de grama
			var fn: float = forest_noise.get_noise_2d(wx, wz)
			if not layout.is_inside_fence(wx, wz, 8.0) or fn > -0.18:
				surface_mask.set_surface_cell(cx, cz, SurfaceMask.SurfaceType.FOREST_FLOOR)
			else:
				surface_mask.set_surface_cell(cx, cz, SurfaceMask.SurfaceType.NATURAL_GRASS)

			# 3) Pátio da Portaria/Recepção e núcleo da Área de Convivência (solo compactado reservado)
			if layout.village_rect_distance(wx, wz) <= 0.6:
				surface_mask.set_surface_cell(cx, cz, SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING)
			elif layout.convivencia_rect_distance(wx, wz) <= -2.5:
				surface_mask.set_surface_cell(cx, cz, SurfaceMask.SurfaceType.NATURAL_GRASS)

	# 4) Lotes de acampamento preparados (cascalho nítido nos piquetes, grama limpa sob decks e clareiras)
	for lot: Dictionary in layout.camp_lots:
		var lpos: Vector2 = lot["pos"]
		var style: StringName = lot["style"]
		var paint_r: float = 3.6 if style == &"gravel" else 4.6
		var surf_t: int = (
			SurfaceMask.SurfaceType.ASPHALT
			if style == &"gravel"
			else SurfaceMask.SurfaceType.NATURAL_GRASS
		)
		_paint_disc_on_mask(lpos, paint_r, surf_t)

	# 5) Trilhas de terra batida
	for pts: PackedVector2Array in layout.dirt_roads:
		_paint_polyline_on_mask(pts, ValleyLayout.DIRT_ROAD_HALF_WIDTH, SurfaceMask.SurfaceType.DIRT_ROAD, false)

	# 6) Alameda principal de cascalho compactado (maior prioridade)
	_paint_polyline_on_mask(
		layout.main_road_points, ValleyLayout.MAIN_ROAD_HALF_WIDTH, SurfaceMask.SurfaceType.ASPHALT, true
	)


func _build_smoothed_road_profile(
	pts: PackedVector2Array, pin_ends: bool, start_h: float, end_h: float, pin_reception: bool = false
) -> PackedFloat32Array:
	var n: int = pts.size()
	var prof := PackedFloat32Array()
	prof.resize(n)
	for i: int in n:
		var p: Vector2 = pts[i]
		var sampled: float = maxf(height_at(p.x, p.y), ValleyLayout.WATER_Y + 1.5)
		if pin_reception and layout.village_rect_distance(p.x, p.y) <= 4.0:
			sampled = ValleyLayout.VILLAGE_Y
		prof[i] = sampled

	if pin_ends and n >= 4:
		prof[0] = start_h
		prof[1] = start_h
		prof[n - 2] = end_h
		prof[n - 1] = end_h

	for _iter: int in 90:
		if pin_ends and n >= 4:
			prof[0] = start_h
			prof[1] = start_h
			prof[n - 2] = end_h
			prof[n - 1] = end_h
		if pin_reception:
			for i: int in n:
				if layout.village_rect_distance(pts[i].x, pts[i].y) <= 4.0:
					prof[i] = ValleyLayout.VILLAGE_Y
		for i: int in range(1, n - 1):
			prof[i] = (prof[i - 1] + prof[i] * 2.0 + prof[i + 1]) * 0.25
		if pin_ends and n >= 4:
			prof[0] = start_h
			prof[1] = start_h
			prof[n - 2] = end_h
			prof[n - 1] = end_h
		if pin_reception:
			for i: int in n:
				if layout.village_rect_distance(pts[i].x, pts[i].y) <= 4.0:
					prof[i] = ValleyLayout.VILLAGE_Y
		for i: int in range(1, n):
			var ds: float = maxf(pts[i].distance_to(pts[i - 1]), 0.1)
			var max_dy: float = ds * MAX_ROAD_GRADE
			prof[i] = clampf(prof[i], prof[i - 1] - max_dy, prof[i - 1] + max_dy)
		for i: int in range(n - 2, -1, -1):
			var ds: float = maxf(pts[i + 1].distance_to(pts[i]), 0.1)
			var max_dy: float = ds * MAX_ROAD_GRADE
			prof[i] = clampf(prof[i], prof[i + 1] - max_dy, prof[i + 1] + max_dy)

	return prof


func _carve_road_polyline(
	pts: PackedVector2Array,
	prof: PackedFloat32Array,
	half_flat: float,
	half_blend: float,
	skip_bridge_span: bool
) -> void:
	var n: int = pts.size()
	if n < 2:
		return

	var best_dist := PackedFloat32Array()
	var best_h := PackedFloat32Array()
	var total: int = grid_res * grid_res
	best_dist.resize(total)
	best_h.resize(total)
	best_dist.fill(1e9)
	best_h.fill(0.0)

	var pad_cells: int = int(ceilf(half_blend / cell_size)) + 1
	for s: int in (n - 1):
		var a: Vector2 = pts[s]
		var b: Vector2 = pts[s + 1]
		var ha: float = prof[s]
		var hb: float = prof[s + 1]
		var min_x: float = minf(a.x, b.x)
		var max_x: float = maxf(a.x, b.x)
		var min_z: float = minf(a.y, b.y)
		var max_z: float = maxf(a.y, b.y)

		var ix0: int = clampi(int(floorf((min_x + ValleyLayout.HALF_SIZE) / cell_size)) - pad_cells, 0, grid_res - 1)
		var ix1: int = clampi(int(ceilf((max_x + ValleyLayout.HALF_SIZE) / cell_size)) + pad_cells, 0, grid_res - 1)
		var iz0: int = clampi(int(floorf((min_z + ValleyLayout.HALF_SIZE) / cell_size)) - pad_cells, 0, grid_res - 1)
		var iz1: int = clampi(int(ceilf((max_z + ValleyLayout.HALF_SIZE) / cell_size)) + pad_cells, 0, grid_res - 1)

		var ab: Vector2 = b - a
		var ab_len_sq: float = maxf(ab.length_squared(), 0.0001)
		for iz: int in range(iz0, iz1 + 1):
			var wz: float = -ValleyLayout.HALF_SIZE + float(iz) * cell_size
			for ix: int in range(ix0, ix1 + 1):
				var wx: float = -ValleyLayout.HALF_SIZE + float(ix) * cell_size
				if skip_bridge_span and layout.is_under_bridge_span(wx, wz, 1.0, 5.0):
					continue
				var t: float = clampf((Vector2(wx, wz) - a).dot(ab) / ab_len_sq, 0.0, 1.0)
				var closest: Vector2 = a + ab * t
				var dist: float = Vector2(wx, wz).distance_to(closest)
				if dist < half_blend:
					var idx: int = iz * grid_res + ix
					if dist < best_dist[idx]:
						best_dist[idx] = dist
						best_h[idx] = lerpf(ha, hb, t)

	for i: int in total:
		var d: float = best_dist[i]
		if d < half_blend:
			var blend: float = 1.0 - _smoothstep(half_flat, half_blend, d)
			heights[i] = lerpf(heights[i], best_h[i], blend)


func _paint_polyline_on_mask(
	pts: PackedVector2Array, half_width: float, surface_type: int, skip_bridge_span: bool
) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var m_cell: float = surface_mask.cell_size
	var m_res: int = surface_mask.resolution
	var pad: int = int(ceilf(half_width / m_cell)) + 1

	for s: int in (n - 1):
		var a: Vector2 = pts[s]
		var b: Vector2 = pts[s + 1]
		var min_x: float = minf(a.x, b.x)
		var max_x: float = maxf(a.x, b.x)
		var min_z: float = minf(a.y, b.y)
		var max_z: float = maxf(a.y, b.y)

		var cx0: int = clampi(int(floorf((min_x + ValleyLayout.HALF_SIZE) / m_cell)) - pad, 0, m_res - 1)
		var cx1: int = clampi(int(ceilf((max_x + ValleyLayout.HALF_SIZE) / m_cell)) + pad, 0, m_res - 1)
		var cz0: int = clampi(int(floorf((min_z + ValleyLayout.HALF_SIZE) / m_cell)) - pad, 0, m_res - 1)
		var cz1: int = clampi(int(ceilf((max_z + ValleyLayout.HALF_SIZE) / m_cell)) + pad, 0, m_res - 1)

		var ab: Vector2 = b - a
		var ab_len_sq: float = maxf(ab.length_squared(), 0.0001)
		for cz: int in range(cz0, cz1 + 1):
			for cx: int in range(cx0, cx1 + 1):
				var wp: Vector2 = surface_mask.cell_to_world_center(cx, cz)
				if skip_bridge_span and layout.is_under_bridge_span(wp.x, wp.y, 0.5, 1.5):
					continue
				if surface_mask.get_surface_cell(cx, cz) == SurfaceMask.SurfaceType.WATER:
					continue
				var t: float = clampf((wp - a).dot(ab) / ab_len_sq, 0.0, 1.0)
				var dist: float = wp.distance_to(a + ab * t)
				if dist <= half_width:
					surface_mask.set_surface_cell(cx, cz, surface_type)


func _paint_disc_on_mask(center: Vector2, radius: float, surface_type: int) -> void:
	var m_cell: float = surface_mask.cell_size
	var m_res: int = surface_mask.resolution
	var pad: int = int(ceilf(radius / m_cell)) + 1
	var cx0: int = clampi(int(floorf((center.x + ValleyLayout.HALF_SIZE) / m_cell)) - pad, 0, m_res - 1)
	var cx1: int = clampi(int(ceilf((center.x + ValleyLayout.HALF_SIZE) / m_cell)) + pad, 0, m_res - 1)
	var cz0: int = clampi(int(floorf((center.y + ValleyLayout.HALF_SIZE) / m_cell)) - pad, 0, m_res - 1)
	var cz1: int = clampi(int(ceilf((center.y + ValleyLayout.HALF_SIZE) / m_cell)) + pad, 0, m_res - 1)

	for cz: int in range(cz0, cz1 + 1):
		for cx: int in range(cx0, cx1 + 1):
			var wp: Vector2 = surface_mask.cell_to_world_center(cx, cz)
			if wp.distance_to(center) <= radius:
				if surface_mask.get_surface_cell(cx, cz) != SurfaceMask.SurfaceType.WATER:
					surface_mask.set_surface_cell(cx, cz, surface_type)


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0
	var t: float = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
