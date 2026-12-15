class_name SocialAudioBank
extends RefCounted
## Sintetiza em RAM o latido fofo do mascote Pipoca e o chime acolhedor social (pico <= -6 dB).

const MIX_RATE: int = 22050

static var _pet_bark_cache: AudioStreamRandomizer = null
static var _greeting_chime_cache: AudioStreamWAV = null


## Latido curto, suave e simpático de cachorrinho feliz (barramento SFX, pico <= -6 dB).
static func get_pet_bark_randomizer() -> AudioStreamRandomizer:
	if _pet_bark_cache != null:
		return _pet_bark_cache
	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.08
	rand_stream.random_volume_offset_db = 1.2
	for v: int in 3:
		rand_stream.add_stream(-1, _make_bark_variant(v), 1.0)
	_pet_bark_cache = rand_stream
	return _pet_bark_cache


## Chime suave ao entregar mini-pedido ou saudar campistas (barramento UI/SFX, pico <= -6 dB).
static func get_social_reward_chime() -> AudioStreamWAV:
	if _greeting_chime_cache != null:
		return _greeting_chime_cache
	var duration: float = 0.42
	var samples: int = int(duration * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(samples)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var env1: float = sin(minf(t / 0.015, 1.0) * PI * 0.5) * exp(-t * 9.0)
		var t2: float = maxf(t - 0.09, 0.0)
		var env2: float = (sin(minf(t2 / 0.015, 1.0) * PI * 0.5) * exp(-t2 * 8.0)) if t >= 0.09 else 0.0
		var s1: float = (sin(t * TAU * 659.25) * 0.68 + sin(t * TAU * 1318.5) * 0.22) * env1
		var s2: float = (sin(t2 * TAU * 987.77) * 0.72 + sin(t2 * TAU * 1975.5) * 0.20) * env2
		vals[i] = clampf((s1 + s2) * 0.24, -0.44, 0.44)
	_greeting_chime_cache = _pack_16bit_wav(vals)
	return _greeting_chime_cache


static func _make_bark_variant(variant_idx: int) -> AudioStreamWAV:
	var duration: float = 0.24
	var samples: int = int(duration * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 16100 + variant_idx * 43
	var vals := PackedFloat32Array()
	vals.resize(samples)
	var f0: float = 340.0 + float(variant_idx) * 28.0
	var lp: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		# Dois mini-latidos curtinhos ("au!" ou "au-au!") nos primeiros 0.22 s
		var e1: float = sin(minf(t / 0.016, 1.0) * PI * 0.5) * exp(-t * 22.0)
		var t2: float = maxf(t - 0.11, 0.0)
		var e2: float = (sin(minf(t2 / 0.014, 1.0) * PI * 0.5) * exp(-t2 * 24.0)) if (t >= 0.11 and variant_idx != 1) else 0.0
		var env: float = clampf(e1 + e2 * 0.85, 0.0, 1.0)
		var pitch_sweep: float = lerpf(f0, f0 * 1.48, sin(clampf(t / 0.08, 0.0, 1.0) * PI))
		var voice: float = sin(t * TAU * pitch_sweep) * 0.62 + sin(t * TAU * pitch_sweep * 2.0) * 0.24
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.28)
		vals[i] = clampf((voice + lp * 0.18) * env * 0.34, -0.44, 0.44)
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
