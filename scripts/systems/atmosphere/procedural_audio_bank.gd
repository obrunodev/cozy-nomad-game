class_name ProceduralAudioBank
extends RefCounted
## Sintetiza em RAM os stems de ambiente em loop e os one-shots dos eventos noturnos raros.
## Permite áudio real imediato e testável no AudioServer, substituível por .ogg/.wav finais depois.

const MIX_RATE: int = 22050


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
		# Pequenos toques abafados de gotas batendo na lona/teto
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
			# distant_animal
			var samples: int = int(0.85 * MIX_RATE)
			vals.resize(samples)
			var lp: float = 0.0
			for i: int in samples:
				var t: float = float(i) / float(samples)
				var env: float = sin(t * PI)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.10)
				vals[i] = lp * env * 0.30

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
