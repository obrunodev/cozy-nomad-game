class_name CampMeshes
extends RefCounted
## Malhas estilizadas de acampamento:
## - Tier 0 (Inicial): Barraca Clássica Solo de 1 pessoa (compacta, lona verde-oliva, hastes, estacas e colchonete simples).
## - Tier 1 (Upgrade): Barraca Iglu Conforto (domo bicolor, sobreteto com aba, arcos cruzados, lamparina e interior completo).
## Contrato: 1 u = 1 m, pivô no centro da base (y = 0), frente aberta em -Z.

static var _cache: Dictionary[StringName, ArrayMesh] = {}


static func get_tent_mesh_for_tier(tier: int) -> ArrayMesh:
	return get_igloo_tent_mesh() if tier >= 1 else get_tent_mesh()


## Barraca Inicial Tier 0: Clássica Solo de 1 pessoa (~1.64 x 1.24 x 2.28 m, pivô y = 0, frente -Z).
static func get_tent_mesh() -> ArrayMesh:
	if _cache.has(&"tent_classic_solo"):
		return _cache[&"tent_classic_solo"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_ground := Color(0.20, 0.23, 0.25)
	var col_canvas_out := Color(0.45, 0.54, 0.35)
	var col_canvas_trim := Color(0.35, 0.43, 0.27)
	var col_canvas_in := Color(0.76, 0.71, 0.58)
	var col_ridge_strip := Color(0.72, 0.65, 0.48)
	var col_pole := Color(0.62, 0.64, 0.66)
	var col_rope := Color(0.84, 0.80, 0.68)
	var col_stake := Color(0.48, 0.47, 0.45)
	var col_flap := Color(0.50, 0.59, 0.39)
	var col_mat := Color(0.34, 0.42, 0.50)
	var col_bag := Color(0.22, 0.36, 0.46)
	var col_pillow := Color(0.90, 0.87, 0.78)
	var col_lamp := Color(1.0, 0.86, 0.48)

	var half_w: float = 0.82
	var half_l: float = 1.14
	var peak_h: float = 1.22
	var wall_t: float = 0.045

	# 1) Lona de piso impermeável simples apoiada exatamente em y = 0.0
	_box(st, Vector3(0.0, 0.028, 0.0), Vector3(half_w * 2.0 + 0.04, 0.056, half_l * 2.0 + 0.04), col_ground)

	# 2) Paredes inclinadas esquerda e direita (canadense clássica de 1 pessoa, espessura real, aberta em -Z)
	_sloped_wall(st, -1.0, half_l * 2.0, half_w, peak_h, wall_t, col_canvas_out, col_canvas_in)
	_sloped_wall(st, 1.0, half_l * 2.0, half_w, peak_h, wall_t, col_canvas_out, col_canvas_in)

	# Faixas de reforço acima da lona de piso (sem sobrepor lateral do piso) e cumeeira cáqui
	_box(st, Vector3(-half_w, 0.108, 0.0), Vector3(0.05, 0.096, half_l * 2.02), col_canvas_trim)
	_box(st, Vector3(half_w, 0.108, 0.0), Vector3(0.05, 0.096, half_l * 2.02), col_canvas_trim)
	_box(st, Vector3(0.0, peak_h - 0.01, 0.0), Vector3(0.11, 0.06, half_l * 2.04), col_ridge_strip)

	# 3) Parede traseira fechada (+Z) recuada 1.5 cm sob o beiral (evita z-fighting com borda das paredes inclinadas)
	_back_gable(st, half_l - wall_t * 0.5 - 0.015, half_w, peak_h, wall_t, col_canvas_out.darkened(0.05), col_canvas_in)

	# 4) Hastes finas de alumínio com raios distintos na junção do topo (evita coplanaridade no pico)
	_strut(st, Vector3(-half_w + 0.04, 0.0, -half_l - 0.02), Vector3(0.0, peak_h + 0.01, -half_l - 0.02), 0.018, col_pole)
	_strut(st, Vector3(half_w - 0.04, 0.0, -half_l - 0.02), Vector3(0.0, peak_h + 0.01, -half_l - 0.02), 0.015, col_pole)
	_strut(st, Vector3(0.0, 0.0, half_l + 0.03), Vector3(0.0, peak_h + 0.01, half_l + 0.03), 0.017, col_pole)
	_strut(st, Vector3(0.0, peak_h + 0.01, -half_l - 0.08), Vector3(0.0, peak_h + 0.01, half_l + 0.08), 0.022, col_pole)

	# 5) Abas da porta triangular amarradas para os lados na entrada frontal (-Z)
	_box(st, Vector3(-0.64, 0.34, -half_l - 0.02), Vector3(0.16, 0.56, 0.10), col_flap)
	_box(st, Vector3(0.64, 0.34, -half_l - 0.02), Vector3(0.16, 0.56, 0.10), col_flap)
	_box(st, Vector3(-0.64, 0.34, -half_l - 0.02), Vector3(0.18, 0.035, 0.12), col_rope)
	_box(st, Vector3(0.64, 0.34, -half_l - 0.02), Vector3(0.18, 0.035, 0.12), col_rope)

	# 6) 2 cordas esticadoras clássicas (frente e trás da cumeeira) + estacas cravadas em y = 0.0 + 4 pinos de canto
	_strut(st, Vector3(0.0, peak_h, -half_l - 0.05), Vector3(0.0, 0.04, -half_l - 0.46), 0.011, col_rope)
	_box(st, Vector3(0.0, 0.07, -half_l - 0.46), Vector3(0.04, 0.14, 0.04), col_stake)
	_strut(st, Vector3(0.0, peak_h, half_l + 0.05), Vector3(0.0, 0.04, half_l + 0.46), 0.011, col_rope)
	_box(st, Vector3(0.0, 0.07, half_l + 0.46), Vector3(0.04, 0.14, 0.04), col_stake)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var peg_pos := Vector3(sx * (half_w + 0.14), 0.06, sz * (half_l - 0.08))
			_box(st, peg_pos, Vector3(0.035, 0.12, 0.035), col_stake)

	# 7) Interior humilde e aconchegante de 1 pessoa: colchonete fino, saco de dormir, travesseiro e mini-lanterna
	_box(st, Vector3(0.0, 0.075, 0.06), Vector3(0.86, 0.045, 1.82), col_mat)
	_box(st, Vector3(0.0, 0.115, 0.12), Vector3(0.76, 0.065, 1.56), col_bag)
	_box(st, Vector3(0.0, 0.165, 0.72), Vector3(0.52, 0.085, 0.30), col_pillow)
	_box(st, Vector3(0.0, peak_h - 0.15, -0.25), Vector3(0.08, 0.09, 0.08), col_lamp)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"camp_vc", 0.90, false))
	_cache[&"tent_classic_solo"] = mesh
	return mesh


## Barraca Upgrade Tier 1: Iglu/Domo Conforto (~2.4 x 1.54 x 2.55 m, pivô y = 0, frente -Z).
static func get_igloo_tent_mesh() -> ArrayMesh:
	if _cache.has(&"tent_igloo"):
		return _cache[&"tent_igloo"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_base := Color(0.20, 0.24, 0.28)
	var col_wall_out := Color(0.92, 0.86, 0.72)
	var col_wall_in := Color(0.84, 0.74, 0.56)
	var col_fly := Color(0.84, 0.42, 0.20)
	var col_fly_trim := Color(0.72, 0.34, 0.16)
	var col_pole := Color(0.22, 0.23, 0.26)
	var col_flap := Color(0.88, 0.78, 0.60)
	var col_rope := Color(0.86, 0.82, 0.70)
	var col_stake := Color(0.56, 0.54, 0.50)
	var col_mat := Color(0.56, 0.39, 0.24)
	var col_bag := Color(0.22, 0.48, 0.35)
	var col_blanket := Color(0.82, 0.44, 0.24)
	var col_pillow := Color(0.95, 0.92, 0.84)
	var col_pack := Color(0.28, 0.42, 0.54)
	var col_lantern := Color(1.0, 0.88, 0.44)

	_box(st, Vector3(0.0, 0.045, 0.0), Vector3(2.14, 0.09, 2.26), col_base)
	_box(st, Vector3(0.0, 0.015, -1.42), Vector3(1.18, 0.03, 0.52), col_mat)

	var rings_z: Array[float] = [-1.12, -0.60, 0.0, 0.60, 1.12]
	var rings_rx: Array[float] = [0.96, 1.14, 1.20, 1.12, 0.94]
	var rings_ry: Array[float] = [1.22, 1.44, 1.50, 1.42, 1.16]
	var arch_segs: int = 8
	var wall_thick: float = 0.055

	var outer_rings: Array[Array] = []
	var inner_rings: Array[Array] = []
	for r_i: int in rings_z.size():
		var rz: float = rings_z[r_i]
		var rx: float = rings_rx[r_i]
		var ry: float = rings_ry[r_i]
		var out_pts: Array[Vector3] = []
		var in_pts: Array[Vector3] = []
		for s_i: int in (arch_segs + 1):
			var ang: float = PI - (float(s_i) / float(arch_segs)) * PI
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			out_pts.append(Vector3(ca * rx, 0.07 + sa * ry, rz))
			in_pts.append(Vector3(ca * (rx - wall_thick), 0.07 + sa * (ry - wall_thick), rz))
		outer_rings.append(out_pts)
		inner_rings.append(in_pts)

	for r_i: int in (rings_z.size() - 1):
		var o0: Array = outer_rings[r_i]
		var o1: Array = outer_rings[r_i + 1]
		var i0: Array = inner_rings[r_i]
		var i1: Array = inner_rings[r_i + 1]
		for s_i: int in arch_segs:
			var a0: Vector3 = o0[s_i]
			var a1: Vector3 = o0[s_i + 1]
			var b0: Vector3 = o1[s_i]
			var b1: Vector3 = o1[s_i + 1]
			var is_upper: bool = s_i >= 2 and s_i <= (arch_segs - 3)
			var c_out: Color = col_fly if is_upper else col_wall_out
			if r_i == 0 or r_i == rings_z.size() - 2:
				c_out = c_out.darkened(0.04)
			_quad(st, a0, b0, b1, a1, c_out)

			var ia0: Vector3 = i0[s_i]
			var ia1: Vector3 = i0[s_i + 1]
			var ib0: Vector3 = i1[s_i]
			var ib1: Vector3 = i1[s_i + 1]
			_quad(st, ia1, ib1, ib0, ia0, col_wall_in)

	var front_o: Array = outer_rings[0]
	var front_i: Array = inner_rings[0]
	for s_i: int in arch_segs:
		_quad(st, front_o[s_i], front_o[s_i + 1], front_i[s_i + 1], front_i[s_i], col_fly_trim)

	var back_o: Array = outer_rings[rings_z.size() - 1]
	var back_i: Array = inner_rings[rings_z.size() - 1]
	var back_center_o := Vector3(0.0, 0.45, 1.24)
	var back_center_i := Vector3(0.0, 0.45, 1.15)
	for s_i: int in arch_segs:
		var c_back: Color = col_fly if (s_i >= 2 and s_i <= arch_segs - 3) else col_wall_out.darkened(0.05)
		_tri(st, back_o[s_i], back_center_o, back_o[s_i + 1], c_back)
		_tri(st, back_i[s_i + 1], back_center_i, back_i[s_i], col_wall_in.darkened(0.05))
	_tri(st, back_o[0], Vector3(0.0, 0.07, 1.16), back_center_o, col_wall_out.darkened(0.08))
	_tri(st, back_center_o, Vector3(0.0, 0.07, 1.16), back_o[arch_segs], col_wall_out.darkened(0.08))

	var visor_pts_back: Array[Vector3] = []
	var visor_pts_front: Array[Vector3] = []
	for s_i: int in range(2, arch_segs - 1):
		var ang: float = PI - (float(s_i) / float(arch_segs)) * PI
		var pb := Vector3(cos(ang) * 1.03, 0.09 + sin(ang) * 1.28, -1.06)
		var pf := Vector3(cos(ang) * 0.90, 0.14 + sin(ang) * 1.18, -1.44)
		visor_pts_back.append(pb)
		visor_pts_front.append(pf)
	# Aba frontal (visor) com espessura real de 2.4 cm (evita faces frente/verso coladas em 0 mm)
	var visor_thick := Vector3(0.0, -0.024, 0.0)
	for k: int in (visor_pts_back.size() - 1):
		var fb0: Vector3 = visor_pts_front[k]
		var bb0: Vector3 = visor_pts_back[k]
		var bb1: Vector3 = visor_pts_back[k + 1]
		var fb1: Vector3 = visor_pts_front[k + 1]
		var fb0_in: Vector3 = fb0 + visor_thick
		var bb0_in: Vector3 = bb0 + visor_thick
		var bb1_in: Vector3 = bb1 + visor_thick
		var fb1_in: Vector3 = fb1 + visor_thick
		_quad(st, fb0, bb0, bb1, fb1, col_fly)
		_quad(st, fb1_in, bb1_in, bb0_in, fb0_in, col_fly_trim)
		_quad(st, fb0_in, fb0, fb1, fb1_in, col_fly_trim)

	# Arcos cruzados com leve folga vertical no topo (+1.4 cm no 2º arco) sem faces coplanares no ápice
	for diag: float in [-1.0, 1.0]:
		var arch_lift: float = 0.014 if diag > 0.0 else 0.0
		var prev_p := Vector3.ZERO
		for k: int in 9:
			var t: float = float(k) / 8.0
			var ang: float = PI - t * PI
			var cur := Vector3(cos(ang) * 1.18, 0.04 + sin(ang) * (1.52 + arch_lift), diag * cos(ang) * 1.04)
			if k > 0:
				_strut(st, prev_p, cur, 0.028, col_pole)
			prev_p = cur

	_box(st, Vector3(-0.84, 0.50, -1.16), Vector3(0.18, 0.72, 0.16), col_flap)
	_box(st, Vector3(0.84, 0.50, -1.16), Vector3(0.18, 0.72, 0.16), col_flap)
	_box(st, Vector3(-0.84, 0.50, -1.16), Vector3(0.20, 0.05, 0.18), col_pole)
	_box(st, Vector3(0.84, 0.50, -1.16), Vector3(0.20, 0.05, 0.18), col_pole)

	var corners: Array[Array] = [
		[Vector3(-0.98, 0.86, -0.82), Vector3(-1.34, 0.04, -1.14)],
		[Vector3(0.98, 0.86, -0.82), Vector3(1.34, 0.04, -1.14)],
		[Vector3(-0.98, 0.86, 0.82), Vector3(-1.34, 0.04, 1.14)],
		[Vector3(0.98, 0.86, 0.82), Vector3(1.34, 0.04, 1.14)],
	]
	for pair: Array in corners:
		var top_p: Vector3 = pair[0] as Vector3
		var bot_p: Vector3 = pair[1] as Vector3
		_strut(st, top_p, bot_p, 0.014, col_rope)
		_box(st, Vector3(bot_p.x, 0.08, bot_p.z), Vector3(0.05, 0.16, 0.05), col_stake)

	_strut(st, Vector3(0.0, 1.44, -0.10), Vector3(0.0, 1.28, -0.10), 0.015, col_pole)
	_box(st, Vector3(0.0, 1.25, -0.10), Vector3(0.14, 0.05, 0.14), col_pole)
	_box(st, Vector3(0.0, 1.16, -0.10), Vector3(0.12, 0.14, 0.12), col_lantern)

	_box(st, Vector3(-0.08, 0.12, 0.10), Vector3(1.10, 0.09, 1.76), col_bag)
	_box(st, Vector3(-0.08, 0.17, 0.34), Vector3(1.06, 0.06, 0.72), col_blanket)
	_box(st, Vector3(-0.08, 0.21, 0.76), Vector3(0.68, 0.11, 0.34), col_pillow)
	_box(st, Vector3(0.68, 0.24, 0.56), Vector3(0.32, 0.34, 0.42), col_pack)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"camp_vc", 0.88, false))
	_cache[&"tent_igloo"] = mesh
	return mesh


## Fogareiro / fogueira de acampamento (0.95 x 0.58 x 0.95 m, pivô y = 0, frente -Z).
static func get_camp_stove_mesh() -> ArrayMesh:
	if _cache.has(&"camp_stove"):
		return _cache[&"camp_stove"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stone := Color(0.46, 0.46, 0.45)
	var wood := Color(0.38, 0.24, 0.14)
	var ember := Color(0.96, 0.44, 0.12)
	var iron := Color(0.18, 0.19, 0.21)

	for i: int in 8:
		var ang: float = float(i) * (TAU / 8.0)
		var pos := Vector3(cos(ang) * 0.40, 0.09, sin(ang) * 0.40)
		_box(st, pos, Vector3(0.24, 0.18, 0.22), stone if i % 2 == 0 else stone.darkened(0.08))

	_box(st, Vector3(0.0, 0.11, 0.0), Vector3(0.56, 0.10, 0.12), wood)
	_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.12, 0.10, 0.56), wood.darkened(0.06))
	_box(st, Vector3(0.0, 0.20, 0.0), Vector3(0.22, 0.14, 0.22), ember)

	# Pés entram na face inferior da grelha (topo em 0.43 vs topo da grelha em 0.46) sem face coplanar
	_box(st, Vector3(-0.23, 0.215, 0.0), Vector3(0.05, 0.43, 0.05), iron)
	_box(st, Vector3(0.23, 0.215, 0.0), Vector3(0.05, 0.43, 0.05), iron)
	_box(st, Vector3(0.0, 0.44, 0.0), Vector3(0.54, 0.04, 0.34), iron)
	_box(st, Vector3(0.0, 0.522, 0.0), Vector3(0.32, 0.14, 0.32), iron.lightened(0.08))
	_box(st, Vector3(0.0, 0.545, -0.25), Vector3(0.06, 0.04, 0.22), wood)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(&"camp_vc", 0.88, false))
	_cache[&"camp_stove"] = mesh
	return mesh


static func clear_cache() -> void:
	_cache.clear()


static func _sloped_wall(
	st: SurfaceTool,
	side: float,
	length_z: float,
	half_w: float,
	peak_h: float,
	thick: float,
	col_out: Color,
	col_in: Color
) -> void:
	var hz: float = length_z * 0.5
	var bot_out := Vector3(side * half_w, 0.03, 0.0)
	var top_out := Vector3(side * 0.03, peak_h, 0.0)
	var slope_dir: Vector3 = (top_out - bot_out).normalized()
	var inward: Vector3 = Vector3(-side * slope_dir.y, -absf(slope_dir.x), 0.0).normalized() * thick
	var bot_in: Vector3 = bot_out + inward
	var top_in: Vector3 = top_out + inward

	var bo_f: Vector3 = bot_out + Vector3(0.0, 0.0, -hz)
	var bo_b: Vector3 = bot_out + Vector3(0.0, 0.0, hz)
	var to_f: Vector3 = top_out + Vector3(0.0, 0.0, -hz)
	var to_b: Vector3 = top_out + Vector3(0.0, 0.0, hz)

	var bi_f: Vector3 = bot_in + Vector3(0.0, 0.0, -hz)
	var bi_b: Vector3 = bot_in + Vector3(0.0, 0.0, hz)
	var ti_f: Vector3 = top_in + Vector3(0.0, 0.0, -hz)
	var ti_b: Vector3 = top_in + Vector3(0.0, 0.0, hz)

	if side < 0.0:
		_quad(st, bo_f, bo_b, to_b, to_f, col_out)
		_quad(st, bi_b, bi_f, ti_f, ti_b, col_in)
		_quad(st, bi_f, bo_f, to_f, ti_f, col_out.darkened(0.08))
		_quad(st, bo_b, bi_b, ti_b, to_b, col_out.darkened(0.08))
	else:
		_quad(st, bo_b, bo_f, to_f, to_b, col_out)
		_quad(st, bi_f, bi_b, ti_b, ti_f, col_in)
		_quad(st, bo_f, bi_f, ti_f, to_f, col_out.darkened(0.08))
		_quad(st, bi_b, bo_b, to_b, ti_b, col_out.darkened(0.08))


static func _back_gable(
	st: SurfaceTool, z_pos: float, half_w: float, peak_h: float, thick: float, col_out: Color, col_in: Color
) -> void:
	var zo: float = z_pos + thick * 0.5
	var zi: float = z_pos - thick * 0.5
	var lo := Vector3(-half_w, 0.03, zo)
	var ro := Vector3(half_w, 0.03, zo)
	var to := Vector3(0.0, peak_h, zo)
	var li := Vector3(-half_w, 0.03, zi)
	var ri := Vector3(half_w, 0.03, zi)
	var ti := Vector3(0.0, peak_h, zi)

	_tri(st, lo, ro, to, col_out)
	_tri(st, ri, li, ti, col_in)


static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.001:
		return
	var z_axis: Vector3 = dir / length
	var up_ref: Vector3 = Vector3.UP if absf(z_axis.y) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = up_ref.cross(z_axis).normalized() * radius
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized() * radius

	var a0: Vector3 = a - x_axis - y_axis
	var a1: Vector3 = a + x_axis - y_axis
	var a2: Vector3 = a + x_axis + y_axis
	var a3: Vector3 = a - x_axis + y_axis

	var b0: Vector3 = b - x_axis - y_axis
	var b1: Vector3 = b + x_axis - y_axis
	var b2: Vector3 = b + x_axis + y_axis
	var b3: Vector3 = b - x_axis + y_axis

	_quad(st, a0, a1, b1, b0, color)
	_quad(st, a1, a2, b2, b1, color.darkened(0.05))
	_quad(st, a2, a3, b3, b2, color.lightened(0.04))
	_quad(st, a3, a0, b0, b3, color.darkened(0.05))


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


static func _quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color
) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
