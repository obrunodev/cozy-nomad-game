class_name PauseMenuUI
extends CanvasLayer
## Menu de pausa acionado pelo Esc: continuar, salvar/carregar, limitador de FPS (30/60/120/Ilimitado)
## e configurações gráficas, de câmera e de áudio (somente apresentação ligada ao GameSettings).

const FPS_OPTIONS: Array[Dictionary] = [
	{"label": "30 FPS", "value": 30},
	{"label": "60 FPS", "value": 60},
	{"label": "120 FPS", "value": 120},
	{"label": "Ilimitado", "value": 0},
]

const RENDER_SCALE_OPTIONS: Array[Dictionary] = [
	{"label": "75% (Desempenho)", "value": 0.75},
	{"label": "85% (Equilibrado)", "value": 0.85},
	{"label": "100% (Nativo)", "value": 1.0},
]

const MSAA_OPTIONS: Array[String] = ["Desligado", "2x (Suave)", "4x (Alto)"]
const SHADOW_OPTIONS: Array[String] = ["Baixa", "Média", "Alta"]

var _player: PlayerController = null
var _camp: CampManager = null
var _vibetube_ui: VibeTubeUI = null
var _hud: GameHUD = null
var _save_cb: Callable = Callable()
var _load_cb: Callable = Callable()

var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _tab_buttons: Dictionary[StringName, Button] = {}
var _tab_pages: Dictionary[StringName, Control] = {}
var _active_tab: StringName = &"pause"
var _is_open: bool = false
var _syncing: bool = false

# Controles de Vídeo & Câmera
var _fps_option: OptionButton = null
var _fullscreen_check: CheckButton = null
var _vsync_check: CheckButton = null
var _scale_option: OptionButton = null
var _msaa_option: OptionButton = null
var _shadow_option: OptionButton = null
var _fov_slider: HSlider = null
var _fov_value_lbl: Label = null
var _headbob_check: CheckButton = null
var _sens_slider: HSlider = null
var _sens_value_lbl: Label = null

# Controles de Áudio
var _audio_sliders: Dictionary[StringName, HSlider] = {}
var _audio_labels: Dictionary[StringName, Label] = {}


func _ready() -> void:
	_build_ui()


func setup(
	player: PlayerController,
	camp: CampManager,
	vibetube_ui: VibeTubeUI,
	hud: GameHUD,
	save_cb: Callable = Callable(),
	load_cb: Callable = Callable()
) -> void:
	_player = player
	_camp = camp
	_vibetube_ui = vibetube_ui
	_hud = hud
	_save_cb = save_cb
	_load_cb = load_cb


func is_pause_open() -> bool:
	return _is_open


func open_pause_menu(tab: StringName = &"pause") -> void:
	if _panel == null or _backdrop == null:
		return
	_backdrop.visible = true
	_panel.visible = true
	_sync_controls_from_settings()
	_select_tab(tab)
	_is_open = true
	UIAudioBank.play_ui(self, UIAudioBank.get_menu_open_stream(), -8.0)
	if _player != null:
		_player.set_ui_menu_open(&"pause", true)


func close_pause_menu() -> void:
	if not _is_open:
		return
	_is_open = false
	UIAudioBank.play_ui(self, UIAudioBank.get_menu_close_stream(), -8.0)
	if _backdrop != null:
		_backdrop.visible = false
	if _panel != null:
		_panel.visible = false
	if _player != null:
		_player.set_ui_menu_open(&"pause", false)


func _unhandled_input(event: InputEvent) -> void:
	if _player == null:
		return
	if event.is_action_pressed(&"cancel"):
		if _is_open:
			close_pause_menu()
			get_viewport().set_input_as_handled()
			return
		var placing: bool = _camp != null and not _camp.placing_kind.is_empty()
		var tripod_rec: bool = _camp != null and _camp.is_tripod_recording()
		var vf_open: bool = _vibetube_ui != null and _vibetube_ui.is_viewfinder_open()
		var fishing: bool = _player.current_state == PlayerController.PlayerState.FISHING
		if not placing and not tripod_rec and not vf_open and not fishing and not _player.has_open_ui_menu():
			open_pause_menu(&"pause")
			get_viewport().set_input_as_handled()


func _select_tab(tab_id: StringName) -> void:
	if _is_open and tab_id != _active_tab:
		UIAudioBank.play_ui(self, UIAudioBank.get_tab_switch_stream(), -8.0)
	_active_tab = tab_id
	for key: StringName in _tab_pages.keys():
		_tab_pages[key].visible = (key == tab_id)
	for key: StringName in _tab_buttons.keys():
		var btn: Button = _tab_buttons[key]
		btn.modulate = Color(1.0, 0.92, 0.70) if key == tab_id else Color(0.76, 0.74, 0.70)


func _sync_controls_from_settings() -> void:
	_syncing = true

	if _fps_option != null:
		var fps_idx: int = 3
		for i: int in FPS_OPTIONS.size():
			if int(FPS_OPTIONS[i]["value"]) == GameSettings.max_fps:
				fps_idx = i
				break
		_fps_option.select(fps_idx)

	if _fullscreen_check != null:
		_fullscreen_check.button_pressed = GameSettings.fullscreen
	if _vsync_check != null:
		_vsync_check.button_pressed = GameSettings.vsync

	if _scale_option != null:
		var sc_idx: int = 2
		var best_diff: float = 999.0
		for i: int in RENDER_SCALE_OPTIONS.size():
			var d: float = absf(float(RENDER_SCALE_OPTIONS[i]["value"]) - GameSettings.render_scale)
			if d < best_diff:
				best_diff = d
				sc_idx = i
		_scale_option.select(sc_idx)

	if _msaa_option != null:
		_msaa_option.select(clampi(GameSettings.msaa_level, 0, 2))
	if _shadow_option != null:
		_shadow_option.select(clampi(GameSettings.shadow_quality, 0, 2))

	if _fov_slider != null:
		_fov_slider.value = GameSettings.fov
		_fov_value_lbl.text = "%.0f°" % GameSettings.fov
	if _headbob_check != null:
		_headbob_check.button_pressed = GameSettings.head_bob_enabled
	if _sens_slider != null:
		var pct: float = clampf((GameSettings.mouse_sensitivity / 0.0025) * 100.0, 20.0, 300.0)
		_sens_slider.value = pct
		_sens_value_lbl.text = "%.0f%%" % pct

	_set_audio_slider(&"master", GameSettings.master_volume)
	_set_audio_slider(&"sfx", GameSettings.sfx_volume)
	_set_audio_slider(&"ambience", GameSettings.ambience_volume)
	_set_audio_slider(&"music", GameSettings.music_volume)
	_set_audio_slider(&"ui", GameSettings.ui_volume)

	_syncing = false


func _set_audio_slider(key: StringName, linear: float) -> void:
	if _audio_sliders.has(key):
		var pct: float = roundf(clampf(linear, 0.0, 1.0) * 100.0)
		_audio_sliders[key].value = pct
		_audio_labels[key].text = "%d%%" % int(pct)


func _on_fps_selected(idx: int) -> void:
	if _syncing or idx < 0 or idx >= FPS_OPTIONS.size():
		return
	GameSettings.set_fps_limit(int(FPS_OPTIONS[idx]["value"]))
	GameSettings.save_if_interactive()


func _on_fullscreen_toggled(pressed: bool) -> void:
	if _syncing:
		return
	GameSettings.fullscreen = pressed
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_vsync_toggled(pressed: bool) -> void:
	if _syncing:
		return
	GameSettings.vsync = pressed
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_scale_selected(idx: int) -> void:
	if _syncing or idx < 0 or idx >= RENDER_SCALE_OPTIONS.size():
		return
	GameSettings.render_scale = float(RENDER_SCALE_OPTIONS[idx]["value"])
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_msaa_selected(idx: int) -> void:
	if _syncing:
		return
	GameSettings.msaa_level = clampi(idx, 0, 2)
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_shadow_selected(idx: int) -> void:
	if _syncing:
		return
	GameSettings.shadow_quality = clampi(idx, 0, 2)
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_fov_changed(val: float) -> void:
	if _fov_value_lbl != null:
		_fov_value_lbl.text = "%.0f°" % val
	if _syncing:
		return
	GameSettings.fov = clampf(val, 58.0, 92.0)
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_headbob_toggled(pressed: bool) -> void:
	if _syncing:
		return
	GameSettings.head_bob_enabled = pressed
	GameSettings.apply_display()
	GameSettings.save_if_interactive()


func _on_sens_changed(val: float) -> void:
	if _sens_value_lbl != null:
		_sens_value_lbl.text = "%.0f%%" % val
	if _syncing:
		return
	GameSettings.mouse_sensitivity = clampf((val / 100.0) * 0.0025, 0.0005, 0.015)
	GameSettings.save_if_interactive()


func _on_audio_slider_changed(val: float, key: StringName) -> void:
	if _audio_labels.has(key):
		_audio_labels[key].text = "%d%%" % int(roundf(val))
	if _syncing:
		return
	var lin: float = clampf(val / 100.0, 0.0, 1.0)
	match key:
		&"master":
			GameSettings.master_volume = lin
		&"sfx":
			GameSettings.sfx_volume = lin
		&"ambience":
			GameSettings.ambience_volume = lin
		&"music":
			GameSettings.music_volume = lin
		&"ui":
			GameSettings.ui_volume = lin
	GameSettings.apply_audio()
	GameSettings.save_if_interactive()


func _on_save_pressed() -> void:
	if _save_cb.is_valid():
		_save_cb.call()
	if _hud != null:
		_hud.show_toast("Jogo salvo!", 2.5)


func _on_load_pressed() -> void:
	if _load_cb.is_valid():
		_load_cb.call()
	close_pause_menu()


func _on_quit_pressed() -> void:
	GameSettings.save_if_interactive()
	get_tree().quit(0)


func _build_ui() -> void:
	var root := Control.new()
	root.name = "PauseRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.04, 0.04, 0.05, 0.56)
	_backdrop.visible = false
	root.add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -265.0
	_panel.offset_right = 265.0
	_panel.offset_top = -235.0
	_panel.offset_bottom = 235.0
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_panel)

	var main_box := VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 10)
	_panel.add_child(main_box)

	var title := Label.new()
	title.text = "COZY NOMAD · PAUSA & OPÇÕES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.modulate = Color(0.98, 0.90, 0.72)
	main_box.add_child(title)

	# Barra de abas
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	main_box.add_child(tabs_row)
	_add_tab_button(tabs_row, &"pause", "Pausa")
	_add_tab_button(tabs_row, &"video", "Vídeo & Câmera")
	_add_tab_button(tabs_row, &"audio", "Áudio")

	var sep := HSeparator.new()
	main_box.add_child(sep)

	var content_holder := Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_box.add_child(content_holder)

	_build_pause_tab(content_holder)
	_build_video_tab(content_holder)
	_build_audio_tab(content_holder)

	var footer_btn := Button.new()
	footer_btn.text = "Voltar ao Jogo [Esc]"
	footer_btn.custom_minimum_size = Vector2(0.0, 36.0)
	footer_btn.pressed.connect(close_pause_menu)
	main_box.add_child(footer_btn)


func _add_tab_button(parent: HBoxContainer, tab_id: StringName, label: String) -> void:
	var btn := Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 32.0)
	btn.pressed.connect(func() -> void: _select_tab(tab_id))
	parent.add_child(btn)
	_tab_buttons[tab_id] = btn


func _build_pause_tab(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 8)
	parent.add_child(box)
	_tab_pages[&"pause"] = box

	var resume_btn := Button.new()
	resume_btn.text = "Continuar"
	resume_btn.custom_minimum_size = Vector2(0.0, 36.0)
	resume_btn.pressed.connect(close_pause_menu)
	box.add_child(resume_btn)

	var save_btn := Button.new()
	save_btn.text = "Salvar Jogo (F5)"
	save_btn.custom_minimum_size = Vector2(0.0, 34.0)
	save_btn.pressed.connect(_on_save_pressed)
	box.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "Carregar Último Save (F9)"
	load_btn.custom_minimum_size = Vector2(0.0, 34.0)
	load_btn.pressed.connect(_on_load_pressed)
	box.add_child(load_btn)

	var hints_title := Label.new()
	hints_title.text = "Atalhos rápidos:"
	hints_title.add_theme_font_size_override("font_size", 13)
	hints_title.modulate = Color(0.95, 0.86, 0.66)
	box.add_child(hints_title)

	var hints := Label.new()
	hints.text = (
		"• WASD: Mover / Pedalar (S freia na bike) · Shift: Correr\n"
		+ "• Espaço: Pular a pé / Saltinho (Bunny Hop) na bicicleta\n"
		+ "• H ou Botão Direito na bike: Campainha · L / F: Farol\n"
		+ "• B: Acampar · Scroll ou Q / R: Girar prévia · E: Confirmar / Interagir\n"
		+ "• V: Alternar 1ª ↔ 3ª pessoa · Tab: Celular / VibeTube"
	)
	hints.add_theme_font_size_override("font_size", 12)
	hints.modulate = Color(0.84, 0.82, 0.78)
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hints)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)

	var quit_btn := Button.new()
	quit_btn.text = "Sair do Jogo"
	quit_btn.custom_minimum_size = Vector2(0.0, 34.0)
	quit_btn.modulate = Color(1.0, 0.76, 0.72)
	quit_btn.pressed.connect(_on_quit_pressed)
	box.add_child(quit_btn)


func _build_video_tab(parent: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.visible = false
	parent.add_child(scroll)
	_tab_pages[&"video"] = scroll

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 7)
	scroll.add_child(box)

	_fps_option = _add_option_row(box, "Limite de FPS")
	for opt: Dictionary in FPS_OPTIONS:
		_fps_option.add_item(String(opt["label"]))
	_fps_option.item_selected.connect(_on_fps_selected)

	_fullscreen_check = _add_check_row(box, "Tela Cheia")
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)

	_vsync_check = _add_check_row(box, "V-Sync")
	_vsync_check.toggled.connect(_on_vsync_toggled)

	_scale_option = _add_option_row(box, "Escala de Resolução 3D")
	for opt: Dictionary in RENDER_SCALE_OPTIONS:
		_scale_option.add_item(String(opt["label"]))
	_scale_option.item_selected.connect(_on_scale_selected)

	_msaa_option = _add_option_row(box, "Anti-aliasing (MSAA)")
	for lbl: String in MSAA_OPTIONS:
		_msaa_option.add_item(lbl)
	_msaa_option.item_selected.connect(_on_msaa_selected)

	_shadow_option = _add_option_row(box, "Qualidade das Sombras")
	for lbl: String in SHADOW_OPTIONS:
		_shadow_option.add_item(lbl)
	_shadow_option.item_selected.connect(_on_shadow_selected)

	var fov_pair: Array = _add_slider_row(box, "Campo de Visão (FOV)", 60.0, 90.0, 1.0)
	_fov_slider = fov_pair[0] as HSlider
	_fov_value_lbl = fov_pair[1] as Label
	_fov_slider.value_changed.connect(_on_fov_changed)

	_headbob_check = _add_check_row(box, "Balanço em 1ª Pessoa")
	_headbob_check.toggled.connect(_on_headbob_toggled)

	var sens_pair: Array = _add_slider_row(box, "Sensibilidade do Mouse", 20.0, 300.0, 5.0)
	_sens_slider = sens_pair[0] as HSlider
	_sens_value_lbl = sens_pair[1] as Label
	_sens_slider.value_changed.connect(_on_sens_changed)


func _build_audio_tab(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 10)
	box.visible = false
	parent.add_child(box)
	_tab_pages[&"audio"] = box

	var rows: Array[Array] = [
		[&"master", "Volume Geral"],
		[&"sfx", "Efeitos (Passos, Bike, Cozinha)"],
		[&"ambience", "Ambiente (Vento, Rio, Chuva)"],
		[&"music", "Música"],
		[&"ui", "Interface"],
	]
	for entry: Array in rows:
		var key: StringName = entry[0] as StringName
		var lbl_txt: String = String(entry[1])
		var pair: Array = _add_slider_row(box, lbl_txt, 0.0, 100.0, 1.0)
		var slider: HSlider = pair[0] as HSlider
		var val_lbl: Label = pair[1] as Label
		_audio_sliders[key] = slider
		_audio_labels[key] = val_lbl
		slider.value_changed.connect(func(v: float) -> void: _on_audio_slider_changed(v, key))


func _add_option_row(parent: VBoxContainer, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.92, 0.90, 0.86)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(185.0, 28.0)
	row.add_child(opt)
	return opt


func _add_check_row(parent: VBoxContainer, label_text: String) -> CheckButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.92, 0.90, 0.86)
	row.add_child(lbl)

	var chk := CheckButton.new()
	row.add_child(chk)
	return chk


func _add_slider_row(
	parent: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float
) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(215.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.92, 0.90, 0.86)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.26, 0.24, 0.22, 0.95)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.92, 0.74, 0.44, 1.0)
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(48.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.modulate = Color(0.96, 0.88, 0.66)
	row.add_child(val_lbl)
	return [slider, val_lbl]


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.09, 0.08, 0.94)
	s.border_color = Color(0.86, 0.74, 0.52, 0.50)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.content_margin_left = 18.0
	s.content_margin_right = 18.0
	s.content_margin_top = 14.0
	s.content_margin_bottom = 14.0
	return s
