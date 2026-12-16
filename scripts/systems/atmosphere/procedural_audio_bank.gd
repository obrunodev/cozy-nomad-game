class_name ProceduralAudioBank
extends RefCounted
## Sintetiza em RAM os stems de ambiente em loop, eventos noturnos raros, passos/pneus por superfície e SFX da bike.
## Permite áudio real imediato e testável no AudioServer, substituível por .ogg/.wav finais depois.

const MIX_RATE: int = 22050

static var _footstep_cache: Dictionary[StringName, AudioStreamRandomizer] = {}
static var _tire_cache: Dictionary[StringName, AudioStreamWAV] = {}
static var _bike_bell_cache: AudioStreamWAV = null
static var _hop_land_cache: AudioStreamWAV = null
static var _journal_chime_cache: AudioStreamWAV = null
static var _camera_rec_beep_cache: AudioStreamWAV = null
static var _camera_shutter_cache: AudioStreamWAV = null
static var _bird_takeoff_cache: AudioStreamRandomizer = null
static var _puddle_splash_cache: AudioStreamRandomizer = null
static var _forage_pickup_cache: AudioStreamRandomizer = null
static var _lantern_ignite_cache: AudioStreamWAV = null


## Resolve categoria sonora da superfície sob o jogador/bicicleta (&"wood", &"grass", &"forest", &"gravel").
## Usa raycast rápido na camada TERRAIN (ponte/decks) + SurfaceMask em RAM (zero GPU->CPU readback).
static func resolve_surface_sound_key(
	world_3d: World3D, world_pos: Vector3, surface_mask: SurfaceMask
) -> StringName:
	if world_3d != null:
		var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
		var q := PhysicsRayQueryParameters3D.create(
			world_pos + Vector3(0.0, 0.45, 0.0),
			world_pos + Vector3(0.0, -0.75, 0.0),
			PhysicsLayers.TERRAIN
		)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var col_obj: Variant = hit.get("collider", null)
			if col_obj is Node:
				var node: Node = col_obj as Node
				var cname: String = node.name.to_lower()
				var pname: String = node.get_parent().name.to_lower() if node.get_parent() != null else ""
				if cname.contains("deck") or cname.contains("bridge") or pname.contains("deck") or pname.contains("bridge"):
					return &"wood"

	if surface_mask == null:
		return &"grass"
	var surf: int = surface_mask.get_surface_at(world_pos.x, world_pos.z)
	if surf == SurfaceMask.SurfaceType.WATER and world_pos.y >= ValleyLayout.WATER_Y + 1.5:
		return &"wood"
	match surf:
		SurfaceMask.SurfaceType.NATURAL_GRASS:
			return &"grass"
		SurfaceMask.SurfaceType.FOREST_FLOOR:
			return &"forest"
		_:
			return &"gravel"


static func get_footstep_randomizer(surface_key: StringName) -> AudioStreamRandomizer:
	if _footstep_cache.has(surface_key):
		return _footstep_cache[surface_key]
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.09
	rand_stream.random_volume_offset_db = 1.8
	for variant_idx: int in 4:
		rand_stream.add_stream(-1, _make_footstep_variant(surface_key, variant_idx), 1.0)
	_footstep_cache[surface_key] = rand_stream
	return rand_stream


static func get_bike_tire_loop(surface_key: StringName) -> AudioStreamWAV:
	if _tire_cache.has(surface_key):
		return _tire_cache[surface_key]
	var wav: AudioStreamWAV = null
	match surface_key:
		&"wood":
			wav = _build_wood_roll_loop()
		&"grass":
			wav = _build_filtered_noise_loop(1.8, 0.14, 0.18, 3101, false)
		&"forest":
			wav = _build_filtered_noise_loop(1.8, 0.22, 0.22, 3102, false)
		_:
			# gravel / dirt
			wav = _build_gravel_roll_loop()
	_tire_cache[surface_key] = wav
	return wav


## Campainha clássica de bicicleta (trim-trim metálico alegre em RAM).
static func get_bike_bell_stream() -> AudioStreamWAV:
	if _bike_bell_cache != null:
		return _bike_bell_cache
	var duration: float = 0.58
	var samples: int = int(duration * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(samples)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		# Dois toques rápidos de sino (0.00 s e 0.16 s)
		var ring1: float = exp(-t * 11.5)
		var ring2: float = exp(-maxf(t - 0.15, 0.0) * 9.5) if t >= 0.15 else 0.0
		var env: float = clampf(ring1 * 0.78 + ring2 * 0.92, 0.0, 1.0)
		var tone: float = (
			sin(t * TAU * 1568.0) * 0.55
			+ sin(t * TAU * 3136.0) * 0.28
			+ sin(t * TAU * 4720.0) * 0.12
		)
		vals[i] = tone * env * 0.42
	_bike_bell_cache = _pack_16bit_wav(vals, false)
	return _bike_bell_cache


## Som curto e macio de pouso (pulo a pé ou aterrissagem do bunny hop na bike).
static func get_hop_land_stream() -> AudioStreamWAV:
	if _hop_land_cache != null:
		return _hop_land_cache
	var duration: float = 0.16
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4207
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env: float = exp(-t * 28.0)
		var thud: float = sin(t * TAU * lerpf(155.0, 68.0, clampf(t / duration, 0.0, 1.0))) * 0.52
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		vals[i] = clampf((thud + lp * 0.38) * env * 0.55, -0.85, 0.85)
	_hop_land_cache = _pack_16bit_wav(vals, false)
	return _hop_land_cache


## Carrilhão suave e acolhedor para desbloqueio de selos no Diário do Nômade (barramento UI).
static func get_journal_chime_stream() -> AudioStreamWAV:
	if _journal_chime_cache != null:
		return _journal_chime_cache
	var duration: float = 0.55
	var samples: int = int(duration * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(samples)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env1: float = sin(minf(t / 0.015, 1.0) * PI * 0.5) * exp(-t * 8.5)
		var t2: float = maxf(t - 0.11, 0.0)
		var env2: float = (sin(minf(t2 / 0.015, 1.0) * PI * 0.5) * exp(-t2 * 7.2)) if t >= 0.11 else 0.0
		var note1: float = (sin(t * TAU * 784.0) * 0.72 + sin(t * TAU * 1568.0) * 0.22) * env1
		var note2: float = (sin(t2 * TAU * 1174.66) * 0.74 + sin(t2 * TAU * 2349.32) * 0.20) * env2
		vals[i] = clampf((note1 + note2) * 0.24, -0.75, 0.75)
	_journal_chime_cache = _pack_16bit_wav(vals, false)
	return _journal_chime_cache


## Bip suave de início de gravação no viewfinder (barramento UI).
static func get_camera_rec_beep_stream() -> AudioStreamWAV:
	if _camera_rec_beep_cache != null:
		return _camera_rec_beep_cache
	var duration: float = 0.09
	var samples: int = int(duration * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(samples)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(clampf(t / duration, 0.0, 1.0) * PI)
		vals[i] = sin(t * TAU * 880.0) * env * 0.18
	_camera_rec_beep_cache = _pack_16bit_wav(vals, false)
	return _camera_rec_beep_cache


## Clique + chime curto de captura concluída no viewfinder (barramento UI).
static func get_camera_shutter_stream() -> AudioStreamWAV:
	if _camera_shutter_cache != null:
		return _camera_shutter_cache
	var duration: float = 0.22
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6612
	var vals := PackedFloat32Array()
	vals.resize(samples)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var click_env: float = exp(-t * 65.0)
		var click_sig: float = rng.randf_range(-1.0, 1.0) * 0.25 * click_env
		var t_chime: float = maxf(t - 0.04, 0.0)
		var chime_env: float = exp(-t_chime * 18.0) if t >= 0.04 else 0.0
		var chime_sig: float = (sin(t_chime * TAU * 1046.5) * 0.6 + sin(t_chime * TAU * 1568.0) * 0.3) * chime_env * 0.24
		vals[i] = clampf(click_sig + chime_sig, -0.75, 0.75)
	_camera_shutter_cache = _pack_16bit_wav(vals, false)
	return _camera_shutter_cache


## Pio breve + bater de asas suave para pássaros de trilha levantando voo (barramento SFX, pico <= -6 dB).
static func get_bird_takeoff_randomizer() -> AudioStreamRandomizer:
	if _bird_takeoff_cache != null:
		return _bird_takeoff_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.12
	rand_stream.random_volume_offset_db = 1.5
	for variant_idx: int in 3:
		rand_stream.add_stream(-1, _make_bird_takeoff_variant(variant_idx), 1.0)
	_bird_takeoff_cache = rand_stream
	return _bird_takeoff_cache


## Respingo leve de poça d'água / margem rasa para pés e pneus na chuva (barramento SFX, pico <= -6 dB).
static func get_puddle_splash_randomizer() -> AudioStreamRandomizer:
	if _puddle_splash_cache != null:
		return _puddle_splash_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.10
	rand_stream.random_volume_offset_db = 1.6
	for variant_idx: int in 3:
		rand_stream.add_stream(-1, _make_puddle_splash_variant(variant_idx), 1.0)
	_puddle_splash_cache = rand_stream
	return _puddle_splash_cache


## Som tátil suave de coleta na mata (folhas/galho curto em RAM, pico <= -6 dB).
static func get_forage_pickup_stream() -> AudioStreamRandomizer:
	if _forage_pickup_cache != null:
		return _forage_pickup_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.12
	rand_stream.random_volume_offset_db = 1.4
	for variant_idx: int in 3:
		rand_stream.add_stream(-1, _make_forage_pickup_variant(variant_idx), 1.0)
	_forage_pickup_cache = rand_stream
	return _forage_pickup_cache


## Estalo quente + brilho curto ao acender lampião da ponte (pico <= -6 dB).
static func get_lantern_ignite_stream() -> AudioStreamWAV:
	if _lantern_ignite_cache != null:
		return _lantern_ignite_cache
	var duration: float = 0.28
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9411
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var spark_env: float = exp(-t * 42.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var spark: float = lp * spark_env * 0.28
		var t_warm: float = maxf(t - 0.03, 0.0)
		var warm_env: float = sin(minf(t_warm / 0.04, 1.0) * PI * 0.5) * exp(-t_warm * 12.0) if t >= 0.03 else 0.0
		var chime: float = (sin(t_warm * TAU * 587.33) * 0.65 + sin(t_warm * TAU * 880.0) * 0.30) * warm_env * 0.22
		vals[i] = clampf(spark + chime, -0.45, 0.45)
	_lantern_ignite_cache = _pack_16bit_wav(vals, false)
	return _lantern_ignite_cache


static func get_fishing_cast_stream() -> AudioStreamWAV:
	return FishingAudioBank.get_cast_whoosh_stream()


static func get_fishing_plop_randomizer() -> AudioStreamRandomizer:
	return FishingAudioBank.get_plop_randomizer()


static func get_fishing_bite_randomizer() -> AudioStreamRandomizer:
	return FishingAudioBank.get_bite_splash_randomizer()


static func get_fishing_reel_randomizer() -> AudioStreamRandomizer:
	return FishingAudioBank.get_reel_click_randomizer()


static func get_radio_station_stream(station_idx: int) -> AudioStreamWAV:
	return RadioAudioBank.get_station_stream(station_idx)


static func get_wind_loop() -> AudioStreamWAV:
	return _build_filtered_noise_loop(3.0, 0.06, 0.35, 1001, true)


static func get_river_loop() -> AudioStreamWAV:
	return _build_filtered_noise_loop(3.0, 0.16, 0.42, 1002, true)


static func get_rain_open_loop() -> AudioStreamWAV:
	return _build_filtered_noise_loop(3.0, 0.28, 0.38, 1003, false)


static func get_rain_shelter_loop() -> AudioStreamWAV:
	var samples: int = int(3.0 * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1004
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.09)
		var tap: float = 0.0
		if rng.randf() < 0.0018:
			tap = rng.randf_range(0.18, 0.34)
		vals[i] = clampf(lp * 0.42 + tap, -0.85, 0.85)
	_apply_loop_crossfade(vals, 1024)
	return _pack_16bit_wav(vals, true)


static func get_crickets_loop() -> AudioStreamWAV:
	var samples: int = int(3.0 * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(samples)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var pulse: float = maxf(0.0, sin(t * TAU * 2.5))
		var chirp: float = maxf(0.0, sin(t * TAU * 18.0))
		var tone: float = sin(t * TAU * 3950.0) * 0.5 + sin(t * TAU * 4120.0) * 0.5
		vals[i] = tone * pulse * chirp * 0.14
	_apply_loop_crossfade(vals, 1024)
	return _pack_16bit_wav(vals, true)


static func build_rare_event_randomizer(event_id: StringName) -> AudioStreamRandomizer:
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.08
	rand_stream.random_volume_offset_db = 2.0

	for variant_idx: int in 3:
		var clip: AudioStreamWAV = _make_rare_variant(event_id, variant_idx)
		rand_stream.add_stream(-1, clip, 1.0)
	return rand_stream


static func _make_footstep_variant(surface_key: StringName, variant_idx: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5000 + variant_idx * 131 + surface_key.hash()
	var duration: float = 0.13
	var samples: int = int(duration * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0

	match surface_key:
		&"wood":
			var f0: float = 175.0 + float(variant_idx) * 14.0
			for i: int in samples:
				var t: float = float(i) / float(MIX_RATE)
				var env: float = exp(-t * 32.0)
				var knock: float = sin(t * TAU * f0) * 0.58 + sin(t * TAU * (f0 * 2.35)) * 0.25
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
				vals[i] = clampf((knock + lp * 0.20) * env * 0.45, -0.85, 0.85)
		&"gravel":
			for i: int in samples:
				var t: float = float(i) / float(MIX_RATE)
				var env: float = sin(clampf(t / duration, 0.0, 1.0) * PI) * exp(-t * 14.0)
				var grit: float = rng.randf_range(-1.0, 1.0)
				lp = lerpf(lp, grit, 0.45)
				var crunch: float = grit * 0.42 if rng.randf() < 0.04 else 0.0
				vals[i] = clampf((lp * 0.55 + crunch) * env * 0.44, -0.85, 0.85)
		&"forest":
			for i: int in samples:
				var t: float = float(i) / float(MIX_RATE)
				var env: float = sin(clampf(t / duration, 0.0, 1.0) * PI) * exp(-t * 16.0)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.28)
				var twig: float = rng.randf_range(-0.35, 0.35) if rng.randf() < 0.015 else 0.0
				vals[i] = clampf((lp * 0.50 + twig) * env * 0.40, -0.85, 0.85)
		_:
			# grass (suave e macio)
			for i: int in samples:
				var t: float = float(i) / float(MIX_RATE)
				var env: float = sin(clampf(t / duration, 0.0, 1.0) * PI) * exp(-t * 18.0)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.15)
				vals[i] = clampf(lp * env * 0.38, -0.85, 0.85)

	return _pack_16bit_wav(vals, false)


static func _build_gravel_roll_loop() -> AudioStreamWAV:
	var samples: int = int(1.8 * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3103
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.34)
		var pebble: float = rng.randf_range(-0.35, 0.35) if rng.randf() < 0.008 else 0.0
		vals[i] = clampf((lp * 0.22 + pebble * 0.35), -0.85, 0.85)
	_apply_loop_crossfade(vals, 512)
	return _pack_16bit_wav(vals, true)


static func _build_wood_roll_loop() -> AudioStreamWAV:
	var samples: int = int(1.5 * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3104
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.12)
		# Ritmo suave de pranchas de madeira sob o pneu
		var plank_pulse: float = pow(maxf(0.0, sin(t * TAU * 8.0)), 6.0)
		var hollow: float = sin(t * TAU * 145.0) * plank_pulse * 0.24
		vals[i] = clampf(lp * 0.14 + hollow, -0.85, 0.85)
	_apply_loop_crossfade(vals, 512)
	return _pack_16bit_wav(vals, true)


static func _make_rare_variant(event_id: StringName, variant_idx: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + variant_idx * 97 + event_id.hash()
	var vals := PackedFloat32Array()

	match event_id:
		&"owl_call":
			var samples: int = int(1.1 * MIX_RATE)
			vals.resize(samples)
			var base_f: float = 470.0 + float(variant_idx) * 28.0
			for i: int in samples:
				var t: float = float(i) / float(MIX_RATE)
				var env: float = sin(clampf(t / 1.1, 0.0, 1.0) * PI)
				var freq: float = lerpf(base_f, base_f * 0.84, t / 1.1)
				vals[i] = sin(t * TAU * freq) * env * 0.34
		&"branch_snap":
			var samples: int = int(0.32 * MIX_RATE)
			vals.resize(samples)
			for i: int in samples:
				var t: float = float(i) / float(samples)
				var env: float = exp(-t * 14.0)
				vals[i] = rng.randf_range(-1.0, 1.0) * env * 0.55
		&"subtle_footsteps":
			var samples: int = int(1.8 * MIX_RATE)
			vals.resize(samples)
			var lp: float = 0.0
			for i: int in samples:
				var t: float = float(i) / float(MIX_RATE)
				var step_env: float = 0.0
				for st_t: float in [0.15, 0.72, 1.28]:
					var dt: float = t - st_t
					if dt >= 0.0 and dt < 0.14:
						step_env += sin((dt / 0.14) * PI)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.14)
				vals[i] = lp * step_env * 0.36
		_:
			var samples: int = int(0.85 * MIX_RATE)
			vals.resize(samples)
			var lp: float = 0.0
			for i: int in samples:
				var t: float = float(i) / float(samples)
				var env: float = sin(t * PI)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.10)
				vals[i] = lp * env * 0.30

	return _pack_16bit_wav(vals, false)


static func _make_bird_takeoff_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.42
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8100 + variant_idx * 47
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	var f0: float = 2250.0 + float(variant_idx) * 240.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		# 4 batidas curtas de asa + 2 pios rápidos
		var flutter_env: float = pow(maxf(0.0, sin(t * TAU * 11.5)), 2.0) * exp(-t * 4.5)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
		var chirp1: float = sin(clampf((t - 0.03) / 0.09, 0.0, 1.0) * PI) if (t >= 0.03 and t <= 0.12) else 0.0
		var chirp2: float = sin(clampf((t - 0.16) / 0.08, 0.0, 1.0) * PI) if (t >= 0.16 and t <= 0.24) else 0.0
		var freq: float = lerpf(f0, f0 * 1.24, fmod(t * 9.0, 1.0))
		var chirp_sig: float = sin(t * TAU * freq) * (chirp1 * 0.26 + chirp2 * 0.20)
		vals[i] = clampf(lp * flutter_env * 0.32 + chirp_sig, -0.38, 0.38)
	return _pack_16bit_wav(vals, false)


static func _make_puddle_splash_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.18
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8300 + variant_idx * 59
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(clampf(t / 0.025, 0.0, 1.0) * PI * 0.5) * exp(-t * 17.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.36)
		var droplet: float = sin(t * TAU * lerpf(620.0, 1180.0, clampf(t / duration, 0.0, 1.0))) * 0.12
		vals[i] = clampf((lp * 0.34 + droplet) * env, -0.38, 0.38)
	return _pack_16bit_wav(vals, false)


static func _make_forage_pickup_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.16
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + variant_idx * 73
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	var f0: float = 520.0 + float(variant_idx) * 65.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(clampf(t / 0.02, 0.0, 1.0) * PI * 0.5) * exp(-t * 20.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.30)
		var pluck: float = sin(t * TAU * lerpf(f0, f0 * 1.45, clampf(t / duration, 0.0, 1.0))) * 0.18
		vals[i] = clampf((lp * 0.24 + pluck) * env, -0.38, 0.38)
	return _pack_16bit_wav(vals, false)


static func _build_filtered_noise_loop(
	seconds: float, alpha: float, gain: float, seed_val: int, slow_swell: bool
) -> AudioStreamWAV:
	var samples: int = int(seconds * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, alpha)
		var mod: float = 1.0
		if slow_swell:
			var t: float = float(i) / float(samples)
			mod = 0.75 + 0.25 * sin(t * TAU)
		vals[i] = clampf(lp * gain * mod, -0.85, 0.85)
	_apply_loop_crossfade(vals, 1024)
	return _pack_16bit_wav(vals, true)


static func _apply_loop_crossfade(vals: PackedFloat32Array, fade_len: int) -> void:
	var n: int = vals.size()
	var fl: int = mini(fade_len, n / 4)
	for i: int in fl:
		var t: float = float(i) / float(fl)
		vals[i] = lerpf(vals[n - fl + i], vals[i], t)


static func _pack_16bit_wav(vals: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(vals.size() * 2)
	for i: int in vals.size():
		var s: int = clampi(int(vals[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = s & 0xFF
		bytes[i * 2 + 1] = (s >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	wav.loop_begin = 0
	wav.loop_end = vals.size()
	wav.data = bytes
	return wav
