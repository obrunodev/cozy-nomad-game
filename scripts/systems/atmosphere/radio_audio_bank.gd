class_name RadioAudioBank
extends RefCounted
## Sintetiza 2 estações suaves em loop contínuo para o Rádio Portátil do acampamento (pico <= -6 dB, zero clipping).

const MIX_RATE: int = 16000
const LOOP_DURATION_SEC: float = 8.0
const TARGET_PEAK_DB: float = -9.0

static var _station_cache: Dictionary[int, AudioStreamWAV] = {}


static func get_station_name(station_idx: int) -> String:
	return "Acústico da Serra" if station_idx == 1 else "Violão Lo-Fi"


static func get_station_stream(station_idx: int) -> AudioStreamWAV:
	var idx: int = 1 if station_idx == 1 else 0
	if _station_cache.has(idx):
		return _station_cache[idx]
	var wav: AudioStreamWAV = _build_serra_acoustic() if idx == 1 else _build_lofi_guitar()
	_station_cache[idx] = wav
	return wav


## Estação 0: Violão Lo-Fi (progressão quente Cmaj7 - Am7 - Fmaj7 - G6 com abafamento aconchegante).
static func _build_lofi_guitar() -> AudioStreamWAV:
	var chords: Array[Array] = [
		[130.81, 261.63, 329.63, 392.00, 493.88], # Cmaj7
		[110.00, 220.00, 261.63, 329.63, 392.00], # Am7
		[87.31, 174.61, 261.63, 329.63, 440.00],  # Fmaj7
		[98.00, 196.00, 293.66, 329.63, 493.88],  # G6
	]
	return _synthesize_loop_from_chords(chords, 0.24, true, 1701)


## Estação 1: Acústico da Serra (progressão folk G - D - Em7 - Cadd9 com dedilhado limpo).
static func _build_serra_acoustic() -> AudioStreamWAV:
	var chords: Array[Array] = [
		[98.00, 196.00, 246.94, 293.66, 392.00],  # G
		[146.83, 220.00, 293.66, 369.99, 440.00], # D
		[82.41, 164.81, 246.94, 293.66, 392.00],  # Em7
		[130.81, 196.00, 261.63, 293.66, 392.00], # Cadd9
	]
	return _synthesize_loop_from_chords(chords, 0.34, false, 1702)


static func _synthesize_loop_from_chords(
	chords: Array[Array], lp_alpha: float, lofi_warmth: bool, seed_val: int
) -> AudioStreamWAV:
	var total: int = int(LOOP_DURATION_SEC * float(MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(total)
	buf.fill(0.0)

	var bar_sec: float = LOOP_DURATION_SEC / float(chords.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	for c_idx: int in chords.size():
		var chord: Array = chords[c_idx]
		var bar_start: int = int(float(c_idx) * bar_sec * float(MIX_RATE))
		var bar_len: int = int(bar_sec * float(MIX_RATE))
		for n_idx: int in chord.size():
			var freq: float = float(chord[n_idx])
			var offset_sec: float = float(n_idx) * (0.28 if lofi_warmth else 0.30)
			var start_i: int = bar_start + int(offset_sec * float(MIX_RATE))
			var note_dur: float = maxf(0.65, bar_sec - offset_sec + 0.35)
			var note_samples: int = int(note_dur * float(MIX_RATE))
			var amp: float = 0.32 if n_idx == 0 else 0.20
			for s: int in note_samples:
				var dst: int = (start_i + s) % total
				var t: float = float(s) / float(MIX_RATE)
				var attack: float = minf(t / 0.028, 1.0)
				var decay: float = exp(-t * (1.85 if lofi_warmth else 2.25))
				var tail: float = 1.0 if s < note_samples - 800 else float(note_samples - s) / 800.0
				var tone: float = sin(t * TAU * freq) * 0.78 + sin(t * TAU * freq * 2.0) * 0.18
				if not lofi_warmth:
					tone += sin(t * TAU * freq * 3.0) * 0.06
				buf[dst] += tone * amp * attack * decay * tail

	# Filtro passa-baixa suave (calor analógico) + leve textura opcional lo-fi
	var lp: float = 0.0
	var peak: float = 0.0001
	for i: int in total:
		var sig: float = buf[i]
		if lofi_warmth:
			sig += rng.randf_range(-0.012, 0.012)
		lp = lerpf(lp, sig, lp_alpha)
		buf[i] = lp
		peak = maxf(peak, absf(lp))

	# Crossfade suave no ponto de loop para emenda inaudível
	var fade_n: int = 800
	for i: int in fade_n:
		var w: float = float(i) / float(fade_n)
		buf[i] = lerpf(buf[total - fade_n + i], buf[i], w)

	var target_lin: float = db_to_linear(TARGET_PEAK_DB)
	var scale_f: float = target_lin / peak
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for i: int in total:
		var sample_f: float = clampf(buf[i] * scale_f, -0.45, 0.45)
		var s16: int = clampi(int(sample_f * 32767.0), -32768, 32767)
		bytes[i * 2] = s16 & 0xFF
		bytes[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	wav.data = bytes
	return wav
