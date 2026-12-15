class_name AmbientWildlife
extends Node3D
## Fauna ambiental estilizada (borboletas em flores, pássaros de trilha que fogem < 8 m e peixes no Poço/Riacho).
## Utiliza MultiMeshInstance3D sem sombras e culling por distância (<= 75 m) para impacto mínimo no --bench.

const BUTTERFLY_COUNT: int = 14
const BIRD_COUNT: int = 8
const FISH_COUNT: int = 12
const RIPPLE_POOL_COUNT: int = 8
const ACTIVE_RADIUS_SQ: float = 75.0 * 75.0
const BIRD_FLEE_RADIUS: float = 8.0

var butterflies_mmi: MultiMeshInstance3D = null
var birds_mmi: MultiMeshInstance3D = null
var fish_mmi: MultiMeshInstance3D = null
var ripples_mmi: MultiMeshInstance3D = null

var _terrain: TerrainGenerator = null
var _layout: ValleyLayout = null
var _player: Node3D = null
var _bird_sfx: AudioStreamPlayer3D = null

var _hour: float = 12.0
var _is_raining: bool = false
var _elapsed: float = 0.0
var _bird_sfx_cooldown: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _butterflies: Array[Dictionary] = []
var _birds: Array[Dictionary] = []
var _perch_candidates: Array[Vector3] = []
var _fishes: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []


func _ready() -> void:
	_rng.seed = 202613
	if not Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.connect(_on_time_changed)
	if not Events.weather_changed.is_connected(_on_weather_changed):
		Events.weather_changed.connect(_on_weather_changed)


func _exit_tree() -> void:
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)
	if Events.weather_changed.is_connected(_on_weather_changed):
		Events.weather_changed.disconnect(_on_weather_changed)


func setup(terrain: TerrainGenerator, layout: ValleyLayout, prop_scatter: PropScatter = null) -> void:
	_terrain = terrain
	_layout = layout
	if _terrain == null or _layout == null:
		return

	_build_bird_audio()
	_build_butterflies(prop_scatter)
	_build_birds()
	_build_fish_and_ripples()
	step_wildlife(0.016, _resolve_viewer_position())


func bind_player(player: Node3D) -> void:
	_player = player


func is_daytime_active() -> bool:
	return _hour >= 6.0 and _hour <= 18.6


func get_active_butterfly_count() -> int:
	return _butterflies.size() if (butterflies_mmi != null and butterflies_mmi.visible) else 0


func get_fleeing_bird_count() -> int:
	var c: int = 0
	for b: Dictionary in _birds:
		if int(b["state"]) == 1:
			c += 1
	return c


func get_bird_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b: Dictionary in _birds:
		if int(b["state"]) == 0:
			out.append(b["pos"] as Vector3)
	return out


func get_fish_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for f: Dictionary in _fishes:
		out.append(f["pos"] as Vector3)
	return out


func _process(delta: float) -> void:
	if _terrain == null or _layout == null:
		return
	step_wildlife(delta, _resolve_viewer_position())


## Atualiza fauna ambiental para uma posição de observador (também invocável diretamente em testes).
func step_wildlife(delta: float, viewer_pos: Vector3) -> void:
	_elapsed += delta
	_bird_sfx_cooldown = maxf(0.0, _bird_sfx_cooldown - delta)
	var day_ok: bool = is_daytime_active() and not _is_raining

	_step_butterflies(delta, viewer_pos, day_ok)
	_step_birds(delta, viewer_pos, day_ok)
	_step_fish_and_ripples(delta, viewer_pos)


func _step_butterflies(delta: float, viewer_pos: Vector3, day_ok: bool) -> void:
	if butterflies_mmi == null or butterflies_mmi.multimesh == null:
		return
	butterflies_mmi.visible = day_ok
	if not day_ok:
		return

	var mm: MultiMesh = butterflies_mmi.multimesh
	for i: int in _butterflies.size():
		var bf: Dictionary = _butterflies[i]
		var anchor: Vector3 = bf["anchor"]
		if Vector2(anchor.x - viewer_pos.x, anchor.z - viewer_pos.z).length_squared() > ACTIVE_RADIUS_SQ:
			continue
		var phase: float = float(bf["phase"]) + _elapsed * float(bf["speed"])
		var r: float = float(bf["radius"])
		var pos := Vector3(
			anchor.x + sin(phase) * r,
			anchor.y + 0.55 + sin(phase * 2.3) * 0.28,
			anchor.z + cos(phase * 0.85) * r
		)
		var prev_pos: Vector3 = bf["pos"]
		var vel: Vector3 = (pos - prev_pos) / maxf(delta, 0.001)
		bf["pos"] = pos
		var yaw: float = atan2(-vel.x, -vel.z) if vel.length_squared() > 0.001 else phase
		var sc: float = float(bf["scale"])
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), pos))


func _step_birds(delta: float, viewer_pos: Vector3, day_ok: bool) -> void:
	if birds_mmi == null or birds_mmi.multimesh == null:
		return
	birds_mmi.visible = day_ok
	if not day_ok:
		return

	var mm: MultiMesh = birds_mmi.multimesh
	for i: int in _birds.size():
		var b: Dictionary = _birds[i]
		var st: int = int(b["state"])
		var pos: Vector3 = b["pos"]

		if st == 0:
			var dist_xz: float = Vector2(pos.x - viewer_pos.x, pos.z - viewer_pos.z).length()
			if dist_xz <= BIRD_FLEE_RADIUS:
				_trigger_bird_flee(b, viewer_pos)
			elif Vector2(pos.x - viewer_pos.x, pos.z - viewer_pos.z).length_squared() <= ACTIVE_RADIUS_SQ:
				var hop: float = maxf(0.0, sin(_elapsed * 2.2 + float(i) * 1.9)) * 0.02
				var yaw: float = float(b["yaw"]) + sin(_elapsed * 0.7 + float(i)) * 0.35
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, hop, 0.0)))
				mm.set_instance_custom_data(i, Color(float(b["phase"]), 0.0, 0.0, 0.0))
		elif st == 1:
			var t: float = float(b["flight_t"]) + delta / 2.1
			b["flight_t"] = t
			if t >= 1.0:
				b["state"] = 2
				b["cooldown"] = _rng.randf_range(11.0, 17.0)
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), pos))
			else:
				var start_p: Vector3 = b["flight_start"]
				var end_p: Vector3 = b["flight_end"]
				var next_p: Vector3 = start_p.lerp(end_p, t) + Vector3(0.0, sin(t * PI) * 7.2, 0.0)
				var dir: Vector3 = (next_p - pos)
				b["pos"] = next_p
				var yaw: float = atan2(-dir.x, -dir.z) if dir.length_squared() > 0.0001 else float(b["yaw"])
				var pitch: float = clampf(dir.y * 1.2, -0.45, 0.55)
				var sc: float = clampf(1.0 - smoothstep(0.75, 1.0, t), 0.05, 1.0)
				var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
				mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3(sc, sc, sc)), next_p))
				mm.set_instance_custom_data(i, Color(float(b["phase"]), 1.0, 0.0, 0.0))
		else:
			var cd: float = float(b["cooldown"]) - delta
			b["cooldown"] = cd
			if cd <= 0.0:
				var new_perch: Vector3 = _pick_far_perch(viewer_pos)
				b["state"] = 0
				b["pos"] = new_perch
				b["yaw"] = _rng.randf_range(0.0, TAU)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(b["yaw"])), new_perch))
				mm.set_instance_custom_data(i, Color(float(b["phase"]), 0.0, 0.0, 0.0))


func _trigger_bird_flee(b: Dictionary, viewer_pos: Vector3) -> void:
	var pos: Vector3 = b["pos"]
	var away := Vector2(pos.x - viewer_pos.x, pos.z - viewer_pos.z)
	if away.length_squared() < 0.01:
		away = Vector2(1.0, 0.4)
	away = away.normalized().rotated(_rng.randf_range(-0.65, 0.65))
	var end_xz := Vector2(pos.x, pos.z) + away * _rng.randf_range(16.0, 22.0)
	var end_y: float = _terrain.height_at(end_xz.x, end_xz.y) + _rng.randf_range(5.5, 8.5)
	b["state"] = 1
	b["flight_t"] = 0.0
	b["flight_start"] = pos
	b["flight_end"] = Vector3(end_xz.x, end_y, end_xz.y)

	if _bird_sfx != null and _bird_sfx_cooldown <= 0.0 and DisplayServer.get_name() != "headless":
		_bird_sfx_cooldown = 0.75
		_bird_sfx.global_position = pos + Vector3(0.0, 0.8, 0.0)
		_bird_sfx.play()


func _step_fish_and_ripples(delta: float, viewer_pos: Vector3) -> void:
	if fish_mmi == null or fish_mmi.multimesh == null:
		return
	var mm: MultiMesh = fish_mmi.multimesh
	var any_fish_near: bool = false

	for i: int in _fishes.size():
		var f: Dictionary = _fishes[i]
		var center: Vector2 = f["center"]
		if Vector2(center.x - viewer_pos.x, center.y - viewer_pos.z).length_squared() > ACTIVE_RADIUS_SQ:
			continue
		any_fish_near = true

		var phase: float = float(f["phase"]) + delta * float(f["speed"])
		f["phase"] = phase
		var rx: float = float(f["rx"])
		var rz: float = float(f["rz"])
		var wx: float = center.x + cos(phase) * rx
		var wz: float = center.y + sin(phase * (1.0 if bool(f["circle"]) else 2.0)) * rz
		# Garante estritamente water_distance < -1.2 mesmo durante manobras
		if _layout.water_distance(wx, wz) >= -1.2:
			wx = lerpf(wx, center.x, 0.35)
			wz = lerpf(wz, center.y, 0.35)

		var prev_pos: Vector3 = f["pos"]
		var bob_y: float = ValleyLayout.WATER_Y - 0.35 + sin(phase * 1.8) * 0.045
		var next_pos := Vector3(wx, bob_y, wz)
		var vel: Vector3 = next_pos - prev_pos
		f["pos"] = next_pos
		var yaw: float = atan2(-vel.x, -vel.z) if vel.length_squared() > 0.00001 else phase
		var sc: float = float(f["scale"])
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), next_pos))

		var r_cd: float = float(f["ripple_cd"]) - delta
		if r_cd <= 0.0:
			f["ripple_cd"] = _rng.randf_range(4.5, 9.5)
			_spawn_water_ripple(Vector3(wx, ValleyLayout.WATER_Y + 0.02, wz))
		else:
			f["ripple_cd"] = r_cd

	if ripples_mmi == null or ripples_mmi.multimesh == null:
		return
	var rmm: MultiMesh = ripples_mmi.multimesh
	var any_ripple: bool = false
	for r_i: int in _ripples.size():
		var rp: Dictionary = _ripples[r_i]
		var life: float = float(rp["life"])
		if life <= 0.0:
			rmm.set_instance_transform(r_i, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
			continue
		life -= delta
		rp["life"] = life
		if life <= 0.0:
			rmm.set_instance_transform(r_i, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
			continue
		any_ripple = true
		var age_t: float = 1.0 - clampf(life / 1.35, 0.0, 1.0)
		var ring_scale: float = lerpf(0.18, 0.92, age_t)
		var rpos: Vector3 = rp["pos"]
		rmm.set_instance_transform(r_i, Transform3D(Basis().scaled(Vector3(ring_scale, 1.0, ring_scale)), rpos))
		rmm.set_instance_color(r_i, Color(0.90, 0.96, 1.0, (1.0 - age_t) * 0.42))

	ripples_mmi.visible = any_fish_near and any_ripple


func _spawn_water_ripple(pos: Vector3) -> void:
	for rp: Dictionary in _ripples:
		if float(rp["life"]) <= 0.0:
			rp["pos"] = pos
			rp["life"] = 1.35
			return


func _build_butterflies(prop_scatter: PropScatter) -> void:
	var anchors: Array[Vector3] = []
	if prop_scatter != null and prop_scatter.flower_multimesh != null and prop_scatter.flower_multimesh.multimesh != null:
		var fmm: MultiMesh = prop_scatter.flower_multimesh.multimesh
		var total_f: int = fmm.instance_count
		if total_f > 0:
			var step_f: int = maxi(1, total_f / BUTTERFLY_COUNT)
			var idx: int = 0
			while idx < total_f and anchors.size() < BUTTERFLY_COUNT - 2:
				var o: Vector3 = fmm.get_instance_transform(idx).origin
				if _layout.is_inside_fence(o.x, o.z, 2.0):
					anchors.append(o)
				idx += step_f

	# Garante borboletas também perto da Prainha do Riacho e dos canteiros do camping
	var extra_spots: Array[Vector2] = [Vector2(44.5, 45.5), Vector2(46.0, 48.0), Vector2(-39.0, 26.0), Vector2(-31.0, 34.0)]
	for ep: Vector2 in extra_spots:
		if anchors.size() >= BUTTERFLY_COUNT:
			break
		anchors.append(Vector3(ep.x, _terrain.height_at(ep.x, ep.y), ep.y))

	while anchors.size() < BUTTERFLY_COUNT:
		var rx: float = _rng.randf_range(-48.0, 48.0)
		var rz: float = _rng.randf_range(-42.0, 42.0)
		if _layout.water_distance(rx, rz) > 2.0:
			anchors.append(Vector3(rx, _terrain.height_at(rx, rz), rz))

	var palette: Array[Color] = [
		Color(0.98, 0.84, 0.28),
		Color(0.96, 0.62, 0.30),
		Color(0.62, 0.82, 0.98),
		Color(0.95, 0.88, 0.96),
	]

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = WildlifeMeshes.make_butterfly_mesh()
	mm.instance_count = BUTTERFLY_COUNT

	for i: int in BUTTERFLY_COUNT:
		var anc: Vector3 = anchors[i]
		var ph: float = _rng.randf_range(0.0, TAU)
		_butterflies.append({
			"anchor": anc,
			"pos": anc + Vector3(0.0, 0.6, 0.0),
			"phase": ph,
			"speed": _rng.randf_range(1.1, 1.8),
			"radius": _rng.randf_range(0.65, 1.35),
			"scale": _rng.randf_range(0.85, 1.25),
		})
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, anc + Vector3(0.0, 0.6, 0.0)))
		mm.set_instance_color(i, palette[i % palette.size()])
		mm.set_instance_custom_data(i, Color(float(i) * 0.37, 1.0, 0.0, 0.0))

	butterflies_mmi = MultiMeshInstance3D.new()
	butterflies_mmi.name = "ButterfliesMMI"
	butterflies_mmi.multimesh = mm
	butterflies_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	butterflies_mmi.visibility_range_end = 70.0
	butterflies_mmi.visibility_range_end_margin = 10.0
	butterflies_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(butterflies_mmi)


func _build_birds() -> void:
	_perch_candidates.clear()
	var mask: SurfaceMask = _terrain.surface_mask
	var road_sources: Array[PackedVector2Array] = [_layout.main_road_points]
	for dr: PackedVector2Array in _layout.dirt_roads:
		road_sources.append(dr)

	for pts: PackedVector2Array in road_sources:
		for idx: int in range(2, pts.size() - 1, 3):
			var p: Vector2 = pts[idx]
			var nxt: Vector2 = pts[mini(idx + 1, pts.size() - 1)]
			var dir: Vector2 = (nxt - p).normalized()
			var perp := Vector2(-dir.y, dir.x) * (1.0 if (idx % 2 == 0) else -1.0)
			var cand2: Vector2 = p + perp * _rng.randf_range(2.6, 4.2)
			if not _layout.is_inside_fence(cand2.x, cand2.y, 4.0):
				continue
			if _layout.water_distance(cand2.x, cand2.y) < 3.0:
				continue
			var surf: int = mask.get_surface_at(cand2.x, cand2.y)
			if surf == SurfaceMask.SurfaceType.WATER or surf == SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING:
				continue
			_perch_candidates.append(Vector3(cand2.x, _terrain.height_at(cand2.x, cand2.y) + 0.02, cand2.y))

	if _perch_candidates.is_empty():
		_perch_candidates.append(Vector3(-8.0, _terrain.height_at(-8.0, 32.0), 32.0))

	var colors: Array[Color] = [
		Color(0.58, 0.44, 0.34),
		Color(0.42, 0.56, 0.78),
		Color(0.76, 0.46, 0.32),
		Color(0.66, 0.60, 0.44),
	]

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = WildlifeMeshes.make_bird_mesh()
	mm.instance_count = BIRD_COUNT

	var step_p: int = maxi(1, _perch_candidates.size() / BIRD_COUNT)
	for i: int in BIRD_COUNT:
		var perch: Vector3 = _perch_candidates[(i * step_p) % _perch_candidates.size()]
		var yaw: float = _rng.randf_range(0.0, TAU)
		var ph: float = _rng.randf_range(0.0, 1.0)
		_birds.append({
			"state": 0,
			"pos": perch,
			"yaw": yaw,
			"phase": ph,
			"flight_t": 0.0,
			"flight_start": perch,
			"flight_end": perch,
			"cooldown": 0.0,
		})
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), perch))
		mm.set_instance_color(i, colors[i % colors.size()])
		mm.set_instance_custom_data(i, Color(ph, 0.0, 0.0, 0.0))

	birds_mmi = MultiMeshInstance3D.new()
	birds_mmi.name = "TrailBirdsMMI"
	birds_mmi.multimesh = mm
	birds_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	birds_mmi.visibility_range_end = 70.0
	birds_mmi.visibility_range_end_margin = 10.0
	birds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(birds_mmi)


func _build_fish_and_ripples() -> void:
	var centers: Array[Dictionary] = []
	for i: int in 6:
		var ang: float = float(i) * (TAU / 6.0)
		var rad: float = _rng.randf_range(3.2, 7.8)
		var c := ValleyLayout.LAKE_CENTER + Vector2(cos(ang), sin(ang)) * (rad * 0.45)
		centers.append({"center": c, "rx": _rng.randf_range(1.6, 3.2), "rz": _rng.randf_range(1.4, 2.8), "circle": true})

	var river_zs: Array[float] = [-16.0, -4.0, 14.0, 26.0, 38.0, 47.0]
	for rz: float in river_zs:
		var rcx: float = _layout.river_center_x(rz)
		centers.append({"center": Vector2(rcx, rz), "rx": 1.4, "rz": 2.6, "circle": false})

	var fish_cols: Array[Color] = [
		Color(0.46, 0.56, 0.42),
		Color(0.76, 0.52, 0.30),
		Color(0.56, 0.62, 0.66),
	]

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = WildlifeMeshes.make_fish_mesh()
	mm.instance_count = FISH_COUNT

	for i: int in FISH_COUNT:
		var spec: Dictionary = centers[i % centers.size()]
		var c2: Vector2 = spec["center"]
		var pos := Vector3(c2.x, ValleyLayout.WATER_Y - 0.35, c2.y)
		_fishes.append({
			"center": c2,
			"rx": float(spec["rx"]),
			"rz": float(spec["rz"]),
			"circle": bool(spec["circle"]),
			"phase": _rng.randf_range(0.0, TAU),
			"speed": _rng.randf_range(0.55, 0.95),
			"scale": _rng.randf_range(0.85, 1.25),
			"pos": pos,
			"ripple_cd": _rng.randf_range(1.5, 6.5),
		})
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		mm.set_instance_color(i, fish_cols[i % fish_cols.size()])
		mm.set_instance_custom_data(i, Color(float(i) * 0.29, 0.0, 0.0, 0.0))

	fish_mmi = MultiMeshInstance3D.new()
	fish_mmi.name = "FishMMI"
	fish_mmi.multimesh = mm
	fish_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fish_mmi.visibility_range_end = 68.0
	fish_mmi.visibility_range_end_margin = 10.0
	fish_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fish_mmi)

	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	rmm.use_colors = true
	rmm.mesh = WildlifeMeshes.make_ripple_ring_mesh()
	rmm.instance_count = RIPPLE_POOL_COUNT
	for r_i: int in RIPPLE_POOL_COUNT:
		_ripples.append({"pos": Vector3.ZERO, "life": 0.0})
		rmm.set_instance_transform(r_i, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
		rmm.set_instance_color(r_i, Color(0.9, 0.96, 1.0, 0.0))

	ripples_mmi = MultiMeshInstance3D.new()
	ripples_mmi.name = "FishRipplesMMI"
	ripples_mmi.multimesh = rmm
	ripples_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ripples_mmi.visibility_range_end = 55.0
	ripples_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ripples_mmi.visible = false
	add_child(ripples_mmi)


func _pick_far_perch(viewer_pos: Vector3) -> Vector3:
	var best: Vector3 = _perch_candidates[_rng.randi_range(0, _perch_candidates.size() - 1)]
	for _t: int in 8:
		var cand: Vector3 = _perch_candidates[_rng.randi_range(0, _perch_candidates.size() - 1)]
		if cand.distance_to(viewer_pos) >= 18.0:
			return cand
	return best


func _resolve_viewer_position() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and is_instance_valid(cam):
			return cam.global_position
	return Vector3.ZERO


func _build_bird_audio() -> void:
	_bird_sfx = AudioStreamPlayer3D.new()
	_bird_sfx.name = "BirdTakeoffSFX"
	_bird_sfx.bus = &"SFX"
	_bird_sfx.stream = ProceduralAudioBank.get_bird_takeoff_randomizer()
	_bird_sfx.volume_db = -9.0
	_bird_sfx.unit_size = 7.0
	_bird_sfx.max_distance = 32.0
	add_child(_bird_sfx)


func _on_time_changed(_day: int, hour: float) -> void:
	_hour = hour


func _on_weather_changed(weather_id: StringName) -> void:
	_is_raining = weather_id == &"rain"
