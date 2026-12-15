class_name FishingAudioBank
extends RefCounted
## Sintetiza em RAM os efeitos sonoros táteis de pesca (arremesso, ploft na água, mordida e molinete).
## Todos os streams respeitam pico <= -6 dB para evitar clipping no AudioServer.

const MIX_RATE: int = 22050

static var _cast_cache: AudioStreamWAV = null
static var _plop_cache: AudioStreamRandomizer = null
static var _bite_cache: AudioStreamRandomizer = null
static var _reel_cache: AudioStreamRandomizer = null


## Assobio leve da vara cortando o ar ao arremessar (pico <= -6 dB).
static func get_cast_whoosh_stream() -> AudioStreamWAV:
	if _cast_cache != null:
		return _cast_cache
	var duration: float = 0.24
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 15101
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var norm: float = clampf(t / duration, 0.0, 1.0)
		var env: float = sin(norm * PI) * (1.0 - norm * 0.25)
		var alpha: float = lerpf(0.14, 0.42, sin(norm * PI))
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), alpha)
		var swish: float = sin(t * TAU * lerpf(320.0, 680.0, norm)) * 0.08
		vals[i] = clampf((lp * 0.34 + swish) * env, -0.45, 0.45)
	_cast_cache = _pack_16bit_wav(vals)
	return _cast_cache


## Ploft acolhedor da boia tocando a superfície da água (pico <= -6 dB).
static func get_plop_randomizer() -> AudioStreamRandomizer:
	if _plop_cache != null:
		return _plop_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.08
	rand_stream.random_volume_offset_db = 1.2
	for v: int in 3:
		rand_stream.add_stream(-1, _make_plop_variant(v), 1.0)
	_plop_cache = rand_stream
	return _plop_cache


## Splash nítido de mordida indicando que um peixe fisgou (pico <= -6 dB).
static func get_bite_splash_randomizer() -> AudioStreamRandomizer:
	if _bite_cache != null:
		return _bite_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.06
	rand_stream.random_volume_offset_db = 1.0
	for v: int in 3:
		rand_stream.add_stream(-1, _make_bite_variant(v), 1.0)
	_bite_cache = rand_stream
	return _bite_cache


## Clique curto e suave do molinete durante a puxada (pico <= -8 dB).
static func get_reel_click_randomizer() -> AudioStreamRandomizer:
	if _reel_cache != null:
		return _reel_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.09
	rand_stream.random_volume_offset_db = 1.2
	for v: int in 3:
		rand_stream.add_stream(-1, _make_reel_click_variant(v), 1.0)
	_reel_cache = rand_stream
	return _reel_cache


static func _make_plop_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.24
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 15200 + variant_idx * 41
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	var f0: float = 280.0 + float(variant_idx) * 22.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var norm: float = clampf(t / duration, 0.0, 1.0)
		var bubble_env: float = sin(minf(t / 0.015, 1.0) * PI * 0.5) * exp(-t * 18.0)
		var freq: float = lerpf(f0, f0 * 1.95, pow(norm, 0.55))
		var bubble: float = sin(t * TAU * freq) * bubble_env * 0.34
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.25)
		var splash: float = lp * exp(-t * 24.0) * 0.16
		vals[i] = clampf(bubble + splash, -0.44, 0.44)
	return _pack_16bit_wav(vals)


static func _make_bite_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.34
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 15300 + variant_idx * 67
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var lp: float = 0.0
	var base_f: float = 540.0 + float(variant_idx) * 35.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env1: float = sin(minf(t / 0.014, 1.0) * PI * 0.5) * exp(-t * 11.5)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.38)
		var water: float = lp * env1 * 0.34
		var t2: float = maxf(t - 0.03, 0.0)
		var ping_env: float = exp(-t2 * 14.0) if t >= 0.03 else 0.0
		var ping: float = (sin(t2 * TAU * base_f) * 0.65 + sin(t2 * TAU * base_f * 1.5) * 0.30) * ping_env * 0.20
		vals[i] = clampf(water + ping, -0.45, 0.45)
	return _pack_16bit_wav(vals)


static func _make_reel_click_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.055
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 15400 + variant_idx * 31
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var f0: float = 920.0 + float(variant_idx) * 85.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env: float = exp(-t * 78.0)
		var tick: float = sin(t * TAU * f0) * 0.55 + rng.randf_range(-1.0, 1.0) * 0.28
		vals[i] = clampf(tick * env * 0.32, -0.36, 0.36)
	return _pack_16bit_wav(vals)


static func _pack_16bit_wav(vals: PackedFloat32Array) -> AudioStreamWAV:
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
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = bytes
	return wav
