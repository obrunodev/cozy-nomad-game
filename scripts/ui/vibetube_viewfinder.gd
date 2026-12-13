class_name VibeTubeViewfinder
extends Control
## Overlay modular do viewfinder em 1ª pessoa: exibe enquadramento real, tags, barra ● REC (2,0 s) e áudio tátil.

signal clip_recorded(clip: ClipData)

const HOLD_RECORD_DURATION: float = 2.0

var _vf_rec_badge: Label = null
var _vf_rec_bar: ProgressBar = null
var _vf_framing_label: Label = null
var _vf_tags_label: Label = null
var _vf_score_label: Label = null

var _rec_hold_time: float = 0.0
var _rec_cooldown_until_release: bool = false
var _rec_flash_timer: float = 0.0
var _rec_beep_sfx: AudioStreamPlayer = null
var _shutter_sfx: AudioStreamPlayer = null


func _init() -> void:
	name = "VibeTubeViewfinder"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_layout()
	_build_sfx()


func reset_hold() -> void:
	_rec_hold_time = 0.0
	_rec_cooldown_until_release = false
	_rec_flash_timer = 0.0
	if _vf_rec_bar != null:
		_vf_rec_bar.value = 0.0
	if _vf_rec_badge != null:
		_vf_rec_badge.text = "● REC 00:00  ·  Segure [Espaço / E / Clique] 2s  ·  [Tab] Estúdio  ·  [Esc] Sair"
		_vf_rec_badge.modulate = Color(1.0, 0.44, 0.38)


func get_rec_progress() -> float:
	return clampf(_rec_hold_time / HOLD_RECORD_DURATION, 0.0, 1.0)


func step(delta: float, capture: ClipCapture) -> void:
	if not visible or capture == null:
		return
	_update_frame_info(capture.inspect_current_frame())
	_step_hold_recording(delta, capture)


func _update_frame_info(info: Dictionary) -> void:
	var labels: Array = info["labels"] as Array
	var txt_parts: PackedStringArray = PackedStringArray()
	for lbl: Variant in labels:
		txt_parts.append("[%s]" % String(lbl))
	_vf_tags_label.text = " ".join(txt_parts)
	_vf_score_label.text = "Potencial do clipe: %.0f pts" % float(info["points"])

	if bool(info.get("framing_perfect", false)):
		_vf_framing_label.text = "✦ ENQUADRAMENTO PERFEITO! (+25%)"
		_vf_framing_label.modulate = Color(0.56, 0.98, 0.62)
	elif bool(info.get("framing_blocked", false)):
		_vf_framing_label.text = "⚠ Visão obstruída por obstáculo"
		_vf_framing_label.modulate = Color(1.0, 0.64, 0.40)
	else:
		_vf_framing_label.text = "Centralize o alvo no quadro para bônus (+25%)"
		_vf_framing_label.modulate = Color(0.84, 0.86, 0.84)


func _step_hold_recording(delta: float, capture: ClipCapture) -> void:
	if _rec_flash_timer > 0.0:
		_rec_flash_timer = maxf(0.0, _rec_flash_timer - delta)

	var holding_rec: bool = (
		Input.is_action_pressed(&"jump")
		or Input.is_action_pressed(&"interact")
		or (DisplayServer.get_name() != "headless" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	)

	if not holding_rec:
		_rec_hold_time = 0.0
		_rec_cooldown_until_release = false
	elif not _rec_cooldown_until_release:
		if _rec_hold_time <= 0.001 and _rec_beep_sfx != null and DisplayServer.get_name() != "headless":
			_rec_beep_sfx.play()
		_rec_hold_time += delta
		if _rec_hold_time >= HOLD_RECORD_DURATION:
			_rec_hold_time = 0.0
			_rec_cooldown_until_release = true
			_rec_flash_timer = 0.9
			var clip: ClipData = capture.capture_clip()
			if _shutter_sfx != null and DisplayServer.get_name() != "headless":
				_shutter_sfx.play()
			clip_recorded.emit(clip)

	var prog: float = get_rec_progress()
	_vf_rec_bar.value = prog * 100.0
	if _rec_flash_timer > 0.0:
		_vf_rec_badge.text = "✔ CLIPE GRAVADO!  ·  [Tab] Estúdio  ·  [Esc] Sair"
		_vf_rec_badge.modulate = Color(0.56, 0.98, 0.64)
	elif prog > 0.01:
		var sec_int: int = mini(2, int(ceilf(_rec_hold_time)))
		_vf_rec_badge.text = "● REC 00:%02d / 00:02  ·  Mantenha segurado..." % sec_int
		var pulse: float = 0.72 + 0.28 * sin(_rec_hold_time * 12.0)
		_vf_rec_badge.modulate = Color(1.0, 0.36 * pulse, 0.32 * pulse)
	else:
		_vf_rec_badge.text = "● REC 00:00  ·  Segure [Espaço / E / Clique] 2s  ·  [Tab] Estúdio  ·  [Esc] Sair"
		_vf_rec_badge.modulate = Color(1.0, 0.44, 0.38)


func _build_sfx() -> void:
	_rec_beep_sfx = AudioStreamPlayer.new()
	_rec_beep_sfx.name = "CameraRecBeepSFX"
	_rec_beep_sfx.bus = &"UI"
	_rec_beep_sfx.stream = ProceduralAudioBank.get_camera_rec_beep_stream()
	_rec_beep_sfx.volume_db = -6.0
	add_child(_rec_beep_sfx)

	_shutter_sfx = AudioStreamPlayer.new()
	_shutter_sfx.name = "CameraShutterSFX"
	_shutter_sfx.bus = &"UI"
	_shutter_sfx.stream = ProceduralAudioBank.get_camera_shutter_stream()
	_shutter_sfx.volume_db = -4.0
	add_child(_shutter_sfx)


func _build_layout() -> void:
	var frame_box := PanelContainer.new()
	frame_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame_box.offset_left = 48.0
	frame_box.offset_right = -48.0
	frame_box.offset_top = 48.0
	frame_box.offset_bottom = -48.0
	var vf_style := StyleBoxFlat.new()
	vf_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	vf_style.border_color = Color(1.0, 0.98, 0.92, 0.72)
	vf_style.set_border_width_all(2)
	vf_style.set_corner_radius_all(8)
	frame_box.add_theme_stylebox_override("panel", vf_style)
	frame_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame_box)

	var rec_panel := PanelContainer.new()
	rec_panel.anchor_left = 0.5
	rec_panel.anchor_right = 0.5
	rec_panel.offset_left = -330.0
	rec_panel.offset_right = 330.0
	rec_panel.offset_top = 56.0
	rec_panel.offset_bottom = 108.0
	rec_panel.add_theme_stylebox_override("panel", _panel_style())
	rec_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rec_panel)

	var rec_vbox := VBoxContainer.new()
	rec_vbox.add_theme_constant_override("separation", 4)
	rec_panel.add_child(rec_vbox)

	_vf_rec_badge = Label.new()
	_vf_rec_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vf_rec_badge.add_theme_font_size_override("font_size", 12)
	rec_vbox.add_child(_vf_rec_badge)

	_vf_rec_bar = ProgressBar.new()
	_vf_rec_bar.min_value = 0.0
	_vf_rec_bar.max_value = 100.0
	_vf_rec_bar.show_percentage = false
	_vf_rec_bar.custom_minimum_size = Vector2(0.0, 8.0)
	var r_bg := StyleBoxFlat.new()
	r_bg.bg_color = Color(0.20, 0.18, 0.18, 0.90)
	r_bg.set_corner_radius_all(3)
	var r_fg := StyleBoxFlat.new()
	r_fg.bg_color = Color(1.0, 0.36, 0.32, 1.0)
	r_fg.set_corner_radius_all(3)
	_vf_rec_bar.add_theme_stylebox_override("background", r_bg)
	_vf_rec_bar.add_theme_stylebox_override("fill", r_fg)
	rec_vbox.add_child(_vf_rec_bar)

	var vf_bottom := PanelContainer.new()
	vf_bottom.anchor_left = 0.5
	vf_bottom.anchor_right = 0.5
	vf_bottom.anchor_top = 1.0
	vf_bottom.anchor_bottom = 1.0
	vf_bottom.offset_left = -315.0
	vf_bottom.offset_right = 315.0
	vf_bottom.offset_top = -138.0
	vf_bottom.offset_bottom = -64.0
	vf_bottom.add_theme_stylebox_override("panel", _panel_style())
	vf_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vf_bottom)

	var vf_vbox := VBoxContainer.new()
	vf_vbox.add_theme_constant_override("separation", 2)
	vf_bottom.add_child(vf_vbox)

	_vf_framing_label = Label.new()
	_vf_framing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vf_framing_label.add_theme_font_size_override("font_size", 12)
	vf_vbox.add_child(_vf_framing_label)

	_vf_tags_label = Label.new()
	_vf_tags_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vf_tags_label.add_theme_font_size_override("font_size", 13)
	_vf_tags_label.modulate = Color(0.98, 0.90, 0.62)
	vf_vbox.add_child(_vf_tags_label)

	_vf_score_label = Label.new()
	_vf_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vf_score_label.add_theme_font_size_override("font_size", 12)
	_vf_score_label.modulate = Color(0.86, 0.92, 0.88)
	vf_vbox.add_child(_vf_score_label)


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.09, 0.09, 0.90)
	s.border_color = Color(0.96, 0.46, 0.36, 0.55)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s
