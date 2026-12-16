class_name GameHUD
extends CanvasLayer
## HUD enxuta e acolhedora exibindo necessidades, dinheiro, modo/câmera e prompt de interação.
## Contém apenas apresentação (nenhuma regra de gameplay aqui).

const TOAST_BASE_TOP: float = 18.0
const TOAST_BASE_BOTTOM: float = 54.0
const PROMPT_BASE_TOP: float = -98.0
const PROMPT_BASE_BOTTOM: float = -60.0

var _player: PlayerController = null
var _hunger_bar: ProgressBar = null
var _energy_bar: ProgressBar = null
var _comfort_bar: ProgressBar = null
var _money_label: Label = null
var _status_label: Label = null
var _fuel_label: Label = null
var _job_label: Label = null
var _buffs_label: Label = null
var _time_label: Label = null
var _signal_label: Label = null
var _plan_label: Label = null
var _morning_badge: PanelContainer = null
var _morning_badge_lbl: Label = null
var _morning_badge_visible: bool = false
var _morning_pulse_time: float = 0.0
var _prompt_panel: PanelContainer = null
var _prompt_label: Label = null
var _prompt_tween: Tween = null
var _prompt_shown: bool = false
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _toast_queue: Array[Dictionary] = []
var _toast_tween: Tween = null
var _toast_hiding: bool = false

var _forecast: WeatherForecast = null
var _day_number: int = 1
var _hour_value: float = 8.0
var _weather_name: String = "Limpo"
var _has_signal: bool = false
var _fuel_percent: float = -1.0
var _active_job_text: String = ""
var _active_buffs_text: String = ""
var _camp: CampManager = null


func _ready() -> void:
	_build_layout()
	Events.time_changed.connect(_on_time_changed)
	Events.weather_changed.connect(_on_weather_changed)


func _exit_tree() -> void:
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)
	if Events.weather_changed.is_connected(_on_weather_changed):
		Events.weather_changed.disconnect(_on_weather_changed)


func setup(player: PlayerController, forecast: WeatherForecast = null) -> void:
	_player = player
	_forecast = forecast
	_refresh_immediately()


func bind_camp_manager(camp: CampManager) -> void:
	_camp = camp


func set_forecast(forecast: WeatherForecast) -> void:
	_forecast = forecast


func set_signal_available(available: bool) -> void:
	_has_signal = available


func set_extra_status(fuel_percent: float, active_job_text: String) -> void:
	_fuel_percent = fuel_percent
	_active_job_text = active_job_text


func set_active_buffs(buff_labels: Array[String]) -> void:
	_active_buffs_text = " · ".join(buff_labels) if not buff_labels.is_empty() else ""


func set_morning_badge(visible_flag: bool, text: String = "★ Novo resumo! [Tab]") -> void:
	_morning_badge_visible = visible_flag
	if _morning_badge_lbl != null:
		_morning_badge_lbl.text = text
	if _morning_badge != null:
		_morning_badge.visible = visible_flag
	if visible_flag:
		_morning_pulse_time = 0.0


func is_toast_visible() -> bool:
	return _toast_panel != null and _toast_panel.visible and not _toast_hiding


func is_prompt_visible() -> bool:
	return _prompt_panel != null and _prompt_panel.visible and _prompt_shown


func show_toast(message: String, duration: float = 3.0) -> void:
	if _toast_label == null or _toast_panel == null or message.is_empty():
		return
	if _toast_timer > 0.0 and _toast_panel.visible and not _toast_hiding:
		if _toast_label.text == message:
			_toast_timer = maxf(_toast_timer, duration)
			return
		for item: Dictionary in _toast_queue:
			if String(item.get("msg", "")) == message:
				return
		if _toast_queue.size() < 4:
			_toast_queue.append({"msg": message, "dur": duration})
			_toast_timer = minf(_toast_timer, 1.8)
		return
	_show_toast_panel(message, duration)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			if not _toast_queue.is_empty():
				var nxt: Dictionary = _toast_queue.pop_front() as Dictionary
				_show_toast_panel(String(nxt.get("msg", "")), float(nxt.get("dur", 3.0)))
			else:
				_hide_toast_panel()
	if _morning_badge != null and _morning_badge_visible:
		_morning_pulse_time += delta
		var pulse: float = 0.72 + 0.28 * (0.5 + 0.5 * sin(_morning_pulse_time * 4.5))
		_morning_badge.modulate = Color(1.0, 0.94, 0.76, pulse)
	_refresh_immediately()


func _refresh_immediately() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var needs: NeedsSimulator = _player.needs
	if _hunger_bar != null:
		_hunger_bar.value = needs.hunger
	if _energy_bar != null:
		_energy_bar.value = needs.energy
	if _comfort_bar != null:
		_comfort_bar.value = needs.comfort
	if _money_label != null:
		_money_label.text = "$ %d" % needs.money
	if _status_label != null:
		var view_txt: String = "3ª pessoa" if _player.is_third_person else "1ª pessoa"
		_status_label.text = "%s · %s" % [_player.get_state_label(), view_txt]
	if _fuel_label != null:
		_fuel_label.visible = _fuel_percent >= 0.0
		if _fuel_label.visible:
			_fuel_label.text = "Combustível: %.0f%%" % _fuel_percent
			_fuel_label.modulate = Color(0.96, 0.78, 0.42) if _fuel_percent > 20.0 else Color(1.0, 0.42, 0.36)
	if _job_label != null:
		_job_label.visible = not _active_job_text.is_empty()
		if _job_label.visible:
			_job_label.text = "Bico: %s" % _active_job_text
	if _buffs_label != null:
		_buffs_label.visible = not _active_buffs_text.is_empty()
		if _buffs_label.visible:
			_buffs_label.text = _active_buffs_text
	if _time_label != null:
		var hh: int = int(floorf(_hour_value)) % 24
		var mm: int = int(floorf((_hour_value - floorf(_hour_value)) * 60.0)) % 60
		_time_label.text = "Dia %d · %02d:%02d · %s" % [_day_number, hh, mm, _weather_name]
	if _signal_label != null:
		_signal_label.text = "Sinal: Forte" if _has_signal else "Sinal: Sem rede"
		_signal_label.modulate = Color(0.58, 0.90, 0.62) if _has_signal else Color(0.76, 0.72, 0.68)
	if _plan_label != null:
		_plan_label.visible = _forecast != null
		if _forecast != null:
			var ev_id: StringName = CampingSchedule.get_event_for_day(_day_number)
			if not ev_id.is_empty():
				_plan_label.text = "Hoje: %s" % CampingSchedule.get_event_short_title(ev_id)
				_plan_label.modulate = Color(0.98, 0.86, 0.48)
			else:
				_plan_label.text = "Próx.: %s" % _forecast.get_next_block_label(_day_number, _hour_value)
				_plan_label.modulate = Color(0.82, 0.86, 0.90)

	var prompt_text: String = ""
	if _camp != null and _camp.is_tripod_recording():
		var t: CampTripod = _camp.active_tripod
		var m_txt: String = "⏱ TIME-LAPSE" if t.recording_mode == CampTripod.MODE_TIMELAPSE else "● VLOG NO TRIPÉ"
		prompt_text = "%s · %.1fs restantes · [Esc] Encerrar" % [m_txt, t.get_remaining_seconds()]
	elif _player.current_state == PlayerController.PlayerState.RIDING_BIKE:
		prompt_text = "[E] Desmontar · [Espaço] Saltinho · [H] Campainha · [L] Farol"
	elif _player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE:
		prompt_text = "[E] Sair do veículo"
	elif _player.current_state == PlayerController.PlayerState.SITTING_RELAX:
		prompt_text = "[R] Relaxar 1 hora · [E / Espaço / WASD] Levantar · [V] Câmera · [Tab] VibeTube"
	elif _player.current_state == PlayerController.PlayerState.FISHING:
		prompt_text = ""
	elif _player.current_state == PlayerController.PlayerState.ON_FOOT and _player.interaction != null and not _player.has_open_ui_menu():
		prompt_text = _player.interaction.current_prompt

	if _prompt_panel != null and _prompt_label != null:
		var want_prompt: bool = not prompt_text.is_empty()
		if want_prompt:
			_prompt_label.text = prompt_text
		if want_prompt != _prompt_shown:
			_set_prompt_visible_smooth(want_prompt)


func _show_toast_panel(message: String, duration: float) -> void:
	_toast_label.text = message
	_toast_timer = duration
	_toast_hiding = false
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_panel.visible = true
	if DisplayServer.get_name() == "headless":
		_toast_panel.modulate.a = 1.0
		_set_toast_y_offset(0.0)
		return
	_toast_panel.modulate.a = 0.0
	_set_toast_y_offset(-10.0)
	_toast_tween = create_tween().set_parallel(true)
	_toast_tween.tween_property(_toast_panel, ^"modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_method(_set_toast_y_offset, -10.0, 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _hide_toast_panel() -> void:
	if _toast_panel == null or not _toast_panel.visible:
		return
	if DisplayServer.get_name() == "headless":
		_toast_hiding = false
		_toast_panel.visible = false
		_toast_panel.modulate.a = 1.0
		_set_toast_y_offset(0.0)
		return
	if _toast_hiding:
		return
	_toast_hiding = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween().set_parallel(true)
	_toast_tween.tween_property(_toast_panel, ^"modulate:a", 0.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_toast_tween.tween_method(_set_toast_y_offset, _toast_panel.offset_top - TOAST_BASE_TOP, -8.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_toast_tween.chain().tween_callback(func() -> void:
		if _toast_panel != null and _toast_hiding:
			_toast_panel.visible = false
			_toast_hiding = false
	)


func _set_prompt_visible_smooth(want_visible: bool) -> void:
	_prompt_shown = want_visible
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	if DisplayServer.get_name() == "headless":
		_prompt_panel.visible = want_visible
		_prompt_panel.modulate.a = 1.0
		_set_prompt_y_offset(0.0)
		return
	if want_visible:
		if not _prompt_panel.visible:
			_prompt_panel.modulate.a = 0.0
			_set_prompt_y_offset(10.0)
		_prompt_panel.visible = true
		_prompt_tween = create_tween().set_parallel(true)
		_prompt_tween.tween_property(_prompt_panel, ^"modulate:a", 1.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_prompt_tween.tween_method(_set_prompt_y_offset, _prompt_panel.offset_top - PROMPT_BASE_TOP, 0.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_prompt_tween = create_tween().set_parallel(true)
		_prompt_tween.tween_property(_prompt_panel, ^"modulate:a", 0.0, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_prompt_tween.tween_method(_set_prompt_y_offset, _prompt_panel.offset_top - PROMPT_BASE_TOP, 8.0, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_prompt_tween.chain().tween_callback(func() -> void:
			if _prompt_panel != null and not _prompt_shown:
				_prompt_panel.visible = false
		)


func _set_toast_y_offset(dy: float) -> void:
	if _toast_panel != null:
		_toast_panel.offset_top = TOAST_BASE_TOP + dy
		_toast_panel.offset_bottom = TOAST_BASE_BOTTOM + dy


func _set_prompt_y_offset(dy: float) -> void:
	if _prompt_panel != null:
		_prompt_panel.offset_top = PROMPT_BASE_TOP + dy
		_prompt_panel.offset_bottom = PROMPT_BASE_BOTTOM + dy


func _on_time_changed(day: int, hour: float) -> void:
	_day_number = day
	_hour_value = hour


func _on_weather_changed(weather_id: StringName) -> void:
	match weather_id:
		&"cloudy":
			_weather_name = "Neblina"
		&"rain":
			_weather_name = "Chuva"
		_:
			_weather_name = "Limpo"


func _build_layout() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Painel superior esquerdo: Necessidades + Dinheiro
	var needs_panel := PanelContainer.new()
	needs_panel.position = Vector2(18.0, 18.0)
	needs_panel.custom_minimum_size = Vector2(236.0, 0.0)
	needs_panel.add_theme_stylebox_override("panel", _make_panel_style())
	needs_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(needs_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	needs_panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	vbox.add_child(header_row)

	var title := Label.new()
	title.text = "COZY NOMAD"
	title.add_theme_font_size_override("font_size", 13)
	title.modulate = Color(0.96, 0.86, 0.68)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_money_label = Label.new()
	_money_label.text = "$ 60"
	_money_label.add_theme_font_size_override("font_size", 15)
	_money_label.modulate = Color(0.66, 0.94, 0.62)
	header_row.add_child(_money_label)

	_hunger_bar = _add_stat_bar(vbox, "Fome", Color(0.90, 0.56, 0.28))
	_energy_bar = _add_stat_bar(vbox, "Energia", Color(0.42, 0.76, 0.92))
	_comfort_bar = _add_stat_bar(vbox, "Conforto", Color(0.56, 0.84, 0.52))

	_status_label = Label.new()
	_status_label.text = "A pé · 1ª pessoa"
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = Color(0.84, 0.82, 0.78)
	vbox.add_child(_status_label)

	_fuel_label = Label.new()
	_fuel_label.visible = false
	_fuel_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_fuel_label)

	_job_label = Label.new()
	_job_label.visible = false
	_job_label.add_theme_font_size_override("font_size", 11)
	_job_label.modulate = Color(0.98, 0.88, 0.56)
	_job_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_job_label)

	_buffs_label = Label.new()
	_buffs_label.visible = false
	_buffs_label.add_theme_font_size_override("font_size", 11)
	_buffs_label.modulate = Color(0.66, 0.96, 0.72)
	_buffs_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_buffs_label)

	# Painel superior direito: Relógio, Clima e Sinal VibeTube
	var top_right := PanelContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -268.0
	top_right.offset_right = -18.0
	top_right.offset_top = 18.0
	top_right.add_theme_stylebox_override("panel", _make_panel_style())
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_right)

	var tr_box := VBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 3)
	top_right.add_child(tr_box)

	_time_label = Label.new()
	_time_label.text = "Dia 1 · 08:00 · Limpo"
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label.add_theme_font_size_override("font_size", 14)
	_time_label.modulate = Color(0.96, 0.94, 0.88)
	tr_box.add_child(_time_label)

	_signal_label = Label.new()
	_signal_label.text = "Sinal: Sem rede"
	_signal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_signal_label.add_theme_font_size_override("font_size", 12)
	tr_box.add_child(_signal_label)

	_plan_label = Label.new()
	_plan_label.visible = false
	_plan_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_plan_label.add_theme_font_size_override("font_size", 11)
	tr_box.add_child(_plan_label)

	_morning_badge = PanelContainer.new()
	_morning_badge.visible = false
	_morning_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mb_style := StyleBoxFlat.new()
	mb_style.bg_color = Color(0.24, 0.16, 0.10, 0.92)
	mb_style.border_color = Color(1.0, 0.78, 0.38, 0.85)
	mb_style.set_border_width_all(1)
	mb_style.set_corner_radius_all(8)
	mb_style.content_margin_left = 8.0
	mb_style.content_margin_right = 8.0
	mb_style.content_margin_top = 3.0
	mb_style.content_margin_bottom = 3.0
	_morning_badge.add_theme_stylebox_override("panel", mb_style)
	tr_box.add_child(_morning_badge)

	_morning_badge_lbl = Label.new()
	_morning_badge_lbl.text = "★ Novo resumo! [Tab]"
	_morning_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_morning_badge_lbl.add_theme_font_size_override("font_size", 11)
	_morning_badge_lbl.modulate = Color(1.0, 0.90, 0.56)
	_morning_badge.add_child(_morning_badge_lbl)

	# Ponto discreto central (retícula)
	var dot := ColorRect.new()
	dot.color = Color(1.0, 0.98, 0.92, 0.72)
	dot.custom_minimum_size = Vector2(4.0, 4.0)
	dot.anchor_left = 0.5
	dot.anchor_right = 0.5
	dot.anchor_top = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = -2.0
	dot.offset_right = 2.0
	dot.offset_top = -2.0
	dot.offset_bottom = 2.0
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dot)

	# Prompt de interação inferior central
	_prompt_panel = PanelContainer.new()
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -335.0
	_prompt_panel.offset_right = 335.0
	_prompt_panel.offset_top = -98.0
	_prompt_panel.offset_bottom = -60.0
	_prompt_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_prompt_panel)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 15)
	_prompt_label.modulate = Color(1.0, 0.95, 0.82)
	_prompt_panel.add_child(_prompt_label)

	# Mensagem toast superior central (com painel escuro para alto contraste sob céu claro ou noite)
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = -230.0
	_toast_panel.offset_right = 230.0
	_toast_panel.offset_top = 18.0
	_toast_panel.offset_bottom = 54.0
	_toast_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.modulate = Color(1.0, 0.94, 0.72)
	_toast_panel.add_child(_toast_label)

	# Dicas discretas de controles no rodapé
	var hints := Label.new()
	hints.text = "WASD Mover · V Câmera · E Interagir · B Acampar · Tab VibeTube · Esc Pausa"
	hints.anchor_left = 0.5
	hints.anchor_right = 0.5
	hints.anchor_top = 1.0
	hints.anchor_bottom = 1.0
	hints.offset_left = -350.0
	hints.offset_right = 350.0
	hints.offset_top = -34.0
	hints.offset_bottom = -12.0
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints.add_theme_font_size_override("font_size", 12)
	hints.modulate = Color(0.92, 0.90, 0.85, 0.80)
	root.add_child(hints)


func _add_stat_bar(parent: VBoxContainer, label_text: String, fill_color: Color) -> ProgressBar:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(64.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = Color(0.92, 0.90, 0.86)
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(138.0, 12.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.18, 0.17, 0.16, 0.9)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	row.add_child(bar)
	return bar


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.09, 0.08, 0.78)
	style.border_color = Color(0.82, 0.74, 0.60, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style
