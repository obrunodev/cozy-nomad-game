class_name UIAudioBank
extends RefCounted
## Sintetiza em RAM os SFX táteis de UI, economia, cozinha e acampamento (pico <= -6 dB).
## Oferece reprodução segura nos barramentos UI/SFX com guarda automática para modo headless.

const MIX_RATE: int = 22050
const SAFE_PEAK: float = 0.44 # ~ -7.1 dB (sem clipping no AudioServer)

static var _cache: Dictionary[StringName, AudioStreamWAV] = {}


static func play_ui(host: Node, stream: AudioStream, volume_db: float = -6.0) -> void:
	_play_on_bus(host, stream, &"UI", volume_db)


static func play_sfx(host: Node, stream: AudioStream, volume_db: float = -5.0) -> void:
	_play_on_bus(host, stream, &"SFX", volume_db)


static func _play_on_bus(
	host: Node, stream: AudioStream, bus_name: StringName, volume_db: float
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if host == null or not is_instance_valid(host) or not host.is_inside_tree() or stream == null:
		return
	var node_name: String = "__UIAudio_%s" % String(bus_name)
	var player: AudioStreamPlayer = host.get_node_or_null(node_name) as AudioStreamPlayer
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = node_name
		player.bus = bus_name
		player.max_polyphony = 4
		host.add_child(player)
	player.stream = stream
	player.volume_db = volume_db
	player.play()


## Lona esticando + batida firme de estaca ao montar barraca.
static func get_tent_pitch_stream() -> AudioStreamWAV:
	return _get_cached(&"tent_pitch", func() -> AudioStreamWAV:
		var dur: float = 0.24
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20101)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var snap_env: float = sin(minf(t / 0.02, 1.0) * PI * 0.5) * exp(-t * 15.0)
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.28)
			var fabric: float = lp * snap_env * 0.34
			var t2: float = maxf(t - 0.07, 0.0)
			var stake_env: float = exp(-t2 * 34.0) if t >= 0.07 else 0.0
			var stake: float = sin(t2 * TAU * lerpf(195.0, 82.0, minf(t2 / 0.09, 1.0))) * stake_env * 0.34
			vals[i] = clampf(fabric + stake, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Clack firme de madeira/metal ao apoiar prop no acampamento.
static func get_prop_place_stream() -> AudioStreamWAV:
	return _get_cached(&"prop_place", func() -> AudioStreamWAV:
		var dur: float = 0.16
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20102)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var env: float = exp(-t * 28.0)
			var body: float = sin(t * TAU * lerpf(240.0, 110.0, minf(t / 0.08, 1.0))) * 0.34
			var click: float = sin(t * TAU * 760.0) * exp(-t * 65.0) * 0.18
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
			vals[i] = clampf((body + lp * 0.18) * env + click, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Apoio metálico + ignição breve e quente ao montar o fogareiro.
static func get_stove_place_stream() -> AudioStreamWAV:
	return _get_cached(&"stove_place", func() -> AudioStreamWAV:
		var dur: float = 0.26
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20103)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var clack: float = (sin(t * TAU * 310.0) * 0.30 + sin(t * TAU * 620.0) * 0.14) * exp(-t * 36.0)
			var t2: float = maxf(t - 0.055, 0.0)
			var flame_env: float = (sin(minf(t2 / 0.03, 1.0) * PI * 0.5) * exp(-t2 * 13.0)) if t >= 0.055 else 0.0
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.20)
			var flame: float = lp * flame_env * 0.34
			vals[i] = clampf(clack + flame, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Som curto e suave de dobra/zíper ao recolher equipamento para a mochila.
static func get_pack_zip_stream() -> AudioStreamWAV:
	return _get_cached(&"pack_zip", func() -> AudioStreamWAV:
		var dur: float = 0.18
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20104)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var norm: float = t / dur
			var env: float = sin(norm * PI) * (1.0 - norm * 0.2)
			var zip_teeth: float = 0.55 + 0.45 * sin(t * TAU * lerpf(62.0, 38.0, norm))
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.34)
			var tone: float = sin(t * TAU * lerpf(640.0, 320.0, norm)) * 0.14
			vals[i] = clampf((lp * zip_teeth * 0.32 + tone) * env, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Estalo seco de lenha + sopro de fagulhas ao alimentar a Fogueira Coletiva.
static func get_firewood_stoke_stream() -> AudioStreamWAV:
	return _get_cached(&"firewood_stoke", func() -> AudioStreamWAV:
		var dur: float = 0.28
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20105)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var snap1: float = exp(-t * 48.0)
			var t2: float = maxf(t - 0.06, 0.0)
			var snap2: float = exp(-t2 * 38.0) if t >= 0.06 else 0.0
			var whoosh: float = sin(clampf((t - 0.04) / 0.22, 0.0, 1.0) * PI) * 0.22
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.28)
			var wood: float = sin(t * TAU * 185.0) * snap1 * 0.22 + rng.randf_range(-1.0, 1.0) * (snap1 * 0.20 + snap2 * 0.22)
			vals[i] = clampf(wood + lp * whoosh, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Tick discreto ao girar a prévia de posicionamento (Q / R / Scroll).
static func get_placement_tick_stream() -> AudioStreamWAV:
	return _get_cached(&"placement_tick", func() -> AudioStreamWAV:
		var dur: float = 0.045
		var n: int = int(dur * MIX_RATE)
		var vals := PackedFloat32Array()
		vals.resize(n)
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var env: float = exp(-t * 90.0)
			vals[i] = clampf(sin(t * TAU * 880.0) * env * 0.28, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Toque acolhedor de compra na Cantina.
static func get_shop_buy_stream() -> AudioStreamWAV:
	return _get_cached(&"shop_buy", func() -> AudioStreamWAV:
		return _make_two_note_chime(659.25, 880.0, 0.065, 0.22, 0.24)
	)


## Tilintar duplo ascendente ao vender coleta na Cantina.
static func get_shop_sell_stream() -> AudioStreamWAV:
	return _get_cached(&"shop_sell", func() -> AudioStreamWAV:
		return _make_two_note_chime(783.99, 1046.50, 0.075, 0.24, 0.24)
	)


## Fanfarra calorosa e suave ao comprar o 1º Carro Velho.
static func get_car_fanfare_stream() -> AudioStreamWAV:
	return _get_cached(&"car_fanfare", func() -> AudioStreamWAV:
		return _make_arpeggio([523.25, 659.25, 783.99, 1046.50], 0.085, 0.56, 0.24)
	)


## Som leve e simpático ao comer um lanche no acampamento.
static func get_eat_snack_stream() -> AudioStreamWAV:
	return _get_cached(&"eat_snack", func() -> AudioStreamWAV:
		var dur: float = 0.19
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20106)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var c1: float = sin(minf(t / 0.015, 1.0) * PI * 0.5) * exp(-t * 32.0)
			var t2: float = maxf(t - 0.075, 0.0)
			var c2: float = (sin(minf(t2 / 0.015, 1.0) * PI * 0.5) * exp(-t2 * 30.0)) if t >= 0.075 else 0.0
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.34)
			var bite: float = (lp * 0.26 + sin(t * TAU * 340.0) * 0.14) * (c1 + c2 * 0.9)
			vals[i] = clampf(bite, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Farfalhar macio de tecido ao vestir/comprar cosmético no Guarda-Roupa.
static func get_wardrobe_equip_stream() -> AudioStreamWAV:
	return _get_cached(&"wardrobe_equip", func() -> AudioStreamWAV:
		var dur: float = 0.17
		var n: int = int(dur * MIX_RATE)
		var rng := _rng(20107)
		var vals := PackedFloat32Array()
		vals.resize(n)
		var lp: float = 0.0
		for i: int in n:
			var t: float = float(i) / float(MIX_RATE)
			var norm: float = t / dur
			var env: float = sin(norm * PI) * (1.0 - norm * 0.25)
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
			var chime: float = sin(t * TAU * 620.0) * exp(-t * 24.0) * 0.14
			vals[i] = clampf(lp * env * 0.30 + chime, -SAFE_PEAK, SAFE_PEAK)
		return _pack_16bit_wav(vals)
	)


## Toque positivo dedicado ao concluir prato normal na cozinha.
static func get_cooking_done_stream() -> AudioStreamWAV:
	return _get_cached(&"cooking_done", func() -> AudioStreamWAV:
		return _make_two_note_chime(587.33, 880.0, 0.09, 0.30, 0.24)
	)


## Arpejo dourado distinto ao acertar prato Caprichado ★ na cozinha.
static func get_cooking_perfect_stream() -> AudioStreamWAV:
	return _get_cached(&"cooking_perfect", func() -> AudioStreamWAV:
		return _make_arpeggio([659.25, 830.61, 987.77, 1318.51], 0.075, 0.50, 0.24)
	)


## Clique suave ascendente ao abrir um menu.
static func get_menu_open_stream() -> AudioStreamWAV:
	return _get_cached(&"menu_open", func() -> AudioStreamWAV:
		return _make_soft_blip(480.0, 660.0, 0.075, 0.22)
	)


## Clique suave descendente ao fechar um menu.
static func get_menu_close_stream() -> AudioStreamWAV:
	return _get_cached(&"menu_close", func() -> AudioStreamWAV:
		return _make_soft_blip(580.0, 410.0, 0.070, 0.20)
	)


## Toque sutil ao trocar de aba em menus.
static func get_tab_switch_stream() -> AudioStreamWAV:
	return _get_cached(&"tab_switch", func() -> AudioStreamWAV:
		return _make_soft_blip(700.0, 790.0, 0.055, 0.18)
	)


static func get_all_streams() -> Dictionary[StringName, AudioStreamWAV]:
	return {
		&"tent_pitch": get_tent_pitch_stream(),
		&"prop_place": get_prop_place_stream(),
		&"stove_place": get_stove_place_stream(),
		&"pack_zip": get_pack_zip_stream(),
		&"firewood_stoke": get_firewood_stoke_stream(),
		&"placement_tick": get_placement_tick_stream(),
		&"shop_buy": get_shop_buy_stream(),
		&"shop_sell": get_shop_sell_stream(),
		&"car_fanfare": get_car_fanfare_stream(),
		&"eat_snack": get_eat_snack_stream(),
		&"wardrobe_equip": get_wardrobe_equip_stream(),
		&"cooking_done": get_cooking_done_stream(),
		&"cooking_perfect": get_cooking_perfect_stream(),
		&"menu_open": get_menu_open_stream(),
		&"menu_close": get_menu_close_stream(),
		&"tab_switch": get_tab_switch_stream(),
	}


static func _get_cached(key: StringName, builder: Callable) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var wav: AudioStreamWAV = builder.call() as AudioStreamWAV
	_cache[key] = wav
	return wav


static func _rng(seed_val: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	return r


static func _make_soft_blip(f_start: float, f_end: float, dur: float, gain: float) -> AudioStreamWAV:
	var n: int = int(dur * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(n)
	for i: int in n:
		var t: float = float(i) / float(MIX_RATE)
		var norm: float = t / dur
		var env: float = sin(minf(t / 0.008, 1.0) * PI * 0.5) * exp(-t * 36.0)
		var f: float = lerpf(f_start, f_end, norm)
		vals[i] = clampf(sin(t * TAU * f) * env * gain, -SAFE_PEAK, SAFE_PEAK)
	return _pack_16bit_wav(vals)


static func _make_two_note_chime(
	f1: float, f2: float, delay2: float, dur: float, gain: float
) -> AudioStreamWAV:
	return _make_arpeggio([f1, f2], delay2, dur, gain)


static func _make_arpeggio(
	freqs: Array[float], step_delay: float, dur: float, gain: float
) -> AudioStreamWAV:
	var n: int = int(dur * MIX_RATE)
	var vals := PackedFloat32Array()
	vals.resize(n)
	for i: int in n:
		var t: float = float(i) / float(MIX_RATE)
		var acc: float = 0.0
		for idx: int in freqs.size():
			var onset: float = float(idx) * step_delay
			if t < onset:
				continue
			var dt: float = t - onset
			var env: float = sin(minf(dt / 0.012, 1.0) * PI * 0.5) * exp(-dt * 11.0)
			var f: float = freqs[idx]
			acc += (sin(dt * TAU * f) * 0.74 + sin(dt * TAU * f * 2.0) * 0.20) * env
		vals[i] = clampf(acc * gain, -SAFE_PEAK, SAFE_PEAK)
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
