extends TestRunner
## Benchmark determinístico pelo vale (--bench): mede FPS médio, 1% piores quadros, draw calls e física.

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")

var _world: ValleyWorld = null
var _juice: AtmosphereJuice = null
var _cam: Camera3D = null


func run() -> void:
	_world = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	main.add_child(_world)

	var lighting := WorldLighting.new()
	lighting.paused = true
	main.add_child(lighting)
	lighting.setup(_world.world_environment, _world.sun_light)
	lighting.set_time(1, 12.0)

	_juice = AtmosphereJuice.new()
	main.add_child(_juice)
	_juice.setup(_world, null, null, lighting, null)

	_cam = Camera3D.new()
	_cam.far = 1400.0
	_cam.fov = 64.0
	main.add_child(_cam)
	_cam.current = true

	var waypoints: Array[Vector3] = [
		Vector3(-22.0, 14.0, 68.0),
		Vector3(-42.0, 13.0, 28.0),
		Vector3(-48.0, 15.0, -32.0),
		Vector3(6.0, 12.0, 8.0),
		Vector3(44.0, 15.0, -18.0),
		Vector3(56.0, 19.0, -44.0),
	]

	# Warmup de shaders e física
	_cam.position = waypoints[0]
	_cam.look_at(waypoints[1], Vector3.UP)
	await wait_frames(12)

	var frame_times_ms: Array[float] = []
	var max_draw_calls: int = 0
	var max_physics_ms: float = 0.0
	var sample_frames: int = 90

	var last_us: int = Time.get_ticks_usec()
	for i: int in sample_frames:
		var t_total: float = float(i) / float(sample_frames - 1)
		var seg_f: float = t_total * float(waypoints.size() - 2)
		var seg_idx: int = mini(int(floorf(seg_f)), waypoints.size() - 2)
		var local_t: float = seg_f - float(seg_idx)
		var pos: Vector3 = waypoints[seg_idx].lerp(waypoints[seg_idx + 1], local_t)
		var look_p: Vector3 = waypoints[mini(seg_idx + 1, waypoints.size() - 1)]
		_cam.position = pos
		if pos.distance_to(look_p) > 0.5:
			_cam.look_at(look_p, Vector3.UP)
		_cam.reset_physics_interpolation()

		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		var dt_ms: float = float(now_us - last_us) / 1000.0
		last_us = now_us
		frame_times_ms.append(dt_ms)

		var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var phys_ms: float = float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
		max_draw_calls = maxi(max_draw_calls, dc)
		max_physics_ms = maxf(max_physics_ms, phys_ms)

	frame_times_ms.sort()
	var sum_ms: float = 0.0
	for ms: float in frame_times_ms:
		sum_ms += ms
	var avg_ms: float = sum_ms / maxf(float(frame_times_ms.size()), 1.0)
	var avg_fps: float = 1000.0 / maxf(avg_ms, 0.001)
	var p99_idx: int = clampi(int(floorf(float(frame_times_ms.size()) * 0.99)), 0, frame_times_ms.size() - 1)
	var p99_ms: float = frame_times_ms[p99_idx]

	print(
		"[bench] FPS médio: %.1f | avg: %.2f ms | 1%% piores: %.2f ms | max draw calls: %d | max física: %.2f ms" % [
			avg_fps, avg_ms, p99_ms, max_draw_calls, max_physics_ms
		]
	)

	check(avg_fps >= 15.0, "Benchmark mantém FPS médio saudável (obtido %.1f)" % avg_fps)
	check(max_draw_calls <= 900, "Draw calls sob controle com MultiMesh (max=%d)" % max_draw_calls)
	check(max_physics_ms <= 30.0, "Tempo de física dentro do orçamento (max=%.2f ms)" % max_physics_ms)
	finish()
