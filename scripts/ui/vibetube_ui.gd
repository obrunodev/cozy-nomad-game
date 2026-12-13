class_name VibeTubeUI
extends CanvasLayer
## Viewfinder da câmera em 1ª pessoa e interface do celular VibeTube Studio (somente apresentação).

var _capture: ClipCapture = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _lighting: WorldLighting = null
var _journal: NomadJournal = null
var _forecast: WeatherForecast = null

var _viewfinder_root: Control = null
var _vf_tags_label: Label = null
var _vf_score_label: Label = null
var _studio_panel: PanelContainer = null
var _tab_buttons: Dictionary[StringName, Button] = {}
var _studio_scroll: ScrollContainer = null
var _journal_scroll: ScrollContainer = null
var _journal_panel: JournalPanel = null
var _active_tab: StringName = &"studio"
var _stats_label: Label = null
var _signal_banner: Label = null
var _clips_box: VBoxContainer = null
var _videos_box: VBoxContainer = null
var _publish_btn: Button = null

var _selected_clip_ids: Array[StringName] = []
var _prev_state_before_camera: PlayerController.PlayerState = PlayerController.PlayerState.ON_FOOT


func _ready() -> void:
	_build_ui()


func setup(
	capture: ClipCapture,
	player: PlayerController,
	hud: GameHUD,
	lighting: WorldLighting,
	journal: NomadJournal = null,
	forecast: WeatherForecast = null
) -> void:
	_capture = capture
	_player = player
	_hud = hud
	_lighting = lighting
	_journal = journal
	_forecast = forecast


func _process(_delta: float) -> void:
	if _viewfinder_root != null and _viewfinder_root.visible and _capture != null:
		var info: Dictionary = _capture.inspect_current_frame()
		var labels: Array = info["labels"] as Array
		var txt_parts: PackedStringArray = PackedStringArray()
		for lbl: Variant in labels:
			txt_parts.append("[%s]" % String(lbl))
		_vf_tags_label.text = " ".join(txt_parts)
		_vf_score_label.text = "Potencial do clipe: %.0f pts" % float(info["points"])


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _capture == null:
		return
	if event.is_action_pressed(&"toggle_phone"):
		if _studio_panel.visible:
			close_all()
			get_viewport().set_input_as_handled()
		elif _viewfinder_root.visible:
			open_studio()
			get_viewport().set_input_as_handled()
		elif not _player.has_open_ui_menu():
			open_studio()
			get_viewport().set_input_as_handled()
		return

	if _viewfinder_root.visible:
		if event.is_action_pressed(&"jump") or event.is_action_pressed(&"interact"):
			var clip: ClipData = _capture.capture_clip()
			if _hud != null:
				_hud.show_toast("Clipe gravado: %s (+%.0f pts)" % [clip.label, clip.base_points], 2.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"cancel"):
			close_all()
			get_viewport().set_input_as_handled()
	elif _studio_panel.visible and event.is_action_pressed(&"cancel"):
		close_all()
		get_viewport().set_input_as_handled()


func is_viewfinder_open() -> bool:
	return _viewfinder_root != null and _viewfinder_root.visible


func open_viewfinder() -> void:
	if _player == null:
		return
	_studio_panel.visible = false
	_player.set_ui_menu_open(&"vibetube", false)
	if _player.current_state != PlayerController.PlayerState.CAMERA_MODE:
		_prev_state_before_camera = _player.current_state
		if _prev_state_before_camera == PlayerController.PlayerState.ON_FOOT:
			_player.enter_state(PlayerController.PlayerState.CAMERA_MODE)
	_viewfinder_root.visible = true


func open_studio(tab_id: StringName = &"studio") -> void:
	if _player == null or _capture == null:
		return
	_viewfinder_root.visible = false
	if _player.current_state == PlayerController.PlayerState.CAMERA_MODE:
		_player.enter_state(_prev_state_before_camera)
	_refresh_studio()
	select_phone_tab(tab_id)
	_studio_panel.visible = true
	_player.set_ui_menu_open(&"vibetube", true)


func open_journal() -> void:
	open_studio(&"journal")


func select_phone_tab(tab_id: StringName) -> void:
	_active_tab = tab_id
	if _studio_scroll != null:
		_studio_scroll.visible = (tab_id == &"studio")
	if _journal_scroll != null:
		_journal_scroll.visible = (tab_id == &"journal")
	for key: StringName in _tab_buttons.keys():
		var btn: Button = _tab_buttons[key]
		btn.modulate = Color(1.0, 0.92, 0.70) if key == tab_id else Color(0.76, 0.74, 0.70)
	if tab_id == &"journal" and _journal_panel != null:
		var day_num: int = _lighting.day_count if _lighting != null else 1
		var hour_val: float = _lighting.hour if _lighting != null else 8.0
		_journal_panel.refresh(_journal, _forecast, day_num, hour_val)


func close_all() -> void:
	if _viewfinder_root != null:
		_viewfinder_root.visible = false
	if _studio_panel != null:
		_studio_panel.visible = false
	if _player != null:
		_player.set_ui_menu_open(&"vibetube", false)
		if _player.current_state == PlayerController.PlayerState.CAMERA_MODE:
			_player.enter_state(_prev_state_before_camera)


func _refresh_studio() -> void:
	var sim: VibeTubeSimulator = _capture.simulator
	_stats_label.text = "Inscritos: %d  ·  Views totais: %d  ·  Receita canal: $ %d" % [
		sim.subscribers, sim.total_views, sim.total_revenue_earned
	]

	var has_net: bool = SignalCoverage.has_signal_at(_player.global_position)
	var zone_name: String = SignalCoverage.signal_zone_name(_player.global_position)
	_signal_banner.text = "Rede: %s · Energia para editar: %.0f/%.0f" % [
		zone_name, _player.needs.energy, VibeTubeSimulator.EDIT_ENERGY_COST
	]
	_signal_banner.modulate = Color(0.58, 0.92, 0.64) if has_net else Color(1.0, 0.56, 0.50)

	for ch: Node in _clips_box.get_children():
		ch.queue_free()
	var unused: Array[ClipData] = sim.get_unused_clips()
	if unused.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhum clipe novo. Abra a câmera para gravar momentos da viagem!"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.modulate = Color(0.76, 0.74, 0.70)
		_clips_box.add_child(empty_lbl)
	else:
		for c: ClipData in unused:
			var cb := CheckBox.new()
			cb.text = "%s (%.0f pts)%s" % [c.label, c.base_points, " ★ RARO" if c.has_rare_night_event else ""]
			cb.button_pressed = _selected_clip_ids.has(c.clip_id)
			var cid: StringName = c.clip_id
			cb.toggled.connect(func(pressed: bool) -> void:
				_toggle_clip_selection(cid, pressed)
			)
			_clips_box.add_child(cb)

	for ch: Node in _videos_box.get_children():
		ch.queue_free()
	if sim.published_videos.is_empty():
		var no_v := Label.new()
		no_v.text = "Nenhum vídeo publicado ainda."
		no_v.add_theme_font_size_override("font_size", 12)
		no_v.modulate = Color(0.76, 0.74, 0.70)
		_videos_box.add_child(no_v)
	else:
		var start_idx: int = maxi(0, sim.published_videos.size() - 5)
		for i: int in range(sim.published_videos.size() - 1, start_idx - 1, -1):
			var v: VideoData = sim.published_videos[i]
			var row := Label.new()
			var viral_tag: String = " [VIRAL!]" if v.went_viral else ""
			row.text = "%s%s — %d views · +%d inscritos (%.2f%%) · $ %d" % [
				v.title,
				viral_tag,
				v.current_views,
				v.current_subscribers,
				v.conversion_rate * 100.0,
				v.total_revenue_paid,
			]
			row.add_theme_font_size_override("font_size", 12)
			row.modulate = Color(1.0, 0.88, 0.48) if v.went_viral else Color(0.90, 0.90, 0.88)
			_videos_box.add_child(row)

	var sel_count: int = _selected_clip_ids.size()
	var can_pub: bool = (
		has_net
		and _player.needs.can_edit_video()
		and sel_count >= VibeTubeSimulator.MIN_CLIPS_PER_VIDEO
		and sel_count <= VibeTubeSimulator.MAX_CLIPS_PER_VIDEO
	)
	_publish_btn.disabled = not can_pub
	_publish_btn.text = "Editar e Publicar Vídeo (%d/2–4 clipes · -15 energia)" % sel_count


func _toggle_clip_selection(clip_id: StringName, pressed: bool) -> void:
	if pressed and not _selected_clip_ids.has(clip_id):
		if _selected_clip_ids.size() < VibeTubeSimulator.MAX_CLIPS_PER_VIDEO:
			_selected_clip_ids.append(clip_id)
	elif not pressed:
		_selected_clip_ids.erase(clip_id)
	_refresh_studio()


func _on_publish_pressed() -> void:
	var chosen: Array[ClipData] = []
	for c: ClipData in _capture.simulator.get_unused_clips():
		if _selected_clip_ids.has(c.clip_id):
			chosen.append(c)
	var day_num: int = _lighting.day_count if _lighting != null else 1
	var has_net: bool = SignalCoverage.has_signal_at(_player.global_position)
	var title: String = "Vlog Dia %d — %s" % [day_num, chosen[0].label if not chosen.is_empty() else "Estrada"]
	var video: VideoData = _capture.simulator.publish_video(title, chosen, day_num, has_net, _player.needs)
	if video != null:
		_selected_clip_ids.clear()
		if _hud != null:
			_hud.show_toast("Publicado no VibeTube: %s (Score %.0f)" % [video.title, video.video_score], 3.5)
	_refresh_studio()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1) Viewfinder limpo em 1ª pessoa
	_viewfinder_root = Control.new()
	_viewfinder_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewfinder_root.visible = false
	_viewfinder_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_viewfinder_root)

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
	_viewfinder_root.add_child(frame_box)

	var rec_panel := PanelContainer.new()
	rec_panel.anchor_left = 0.5
	rec_panel.anchor_right = 0.5
	rec_panel.offset_left = -310.0
	rec_panel.offset_right = 310.0
	rec_panel.offset_top = 56.0
	rec_panel.offset_bottom = 94.0
	rec_panel.add_theme_stylebox_override("panel", _panel_style())
	rec_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewfinder_root.add_child(rec_panel)

	var rec_badge := Label.new()
	rec_badge.text = "● REC  VIBETUBE CAM  ·  [Espaço / E] Gravar Clipe  ·  [Tab] Estúdio  ·  [Esc] Sair"
	rec_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rec_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rec_badge.add_theme_font_size_override("font_size", 13)
	rec_badge.modulate = Color(1.0, 0.44, 0.38)
	rec_panel.add_child(rec_badge)

	var vf_bottom := PanelContainer.new()
	vf_bottom.anchor_left = 0.5
	vf_bottom.anchor_right = 0.5
	vf_bottom.anchor_top = 1.0
	vf_bottom.anchor_bottom = 1.0
	vf_bottom.offset_left = -300.0
	vf_bottom.offset_right = 300.0
	vf_bottom.offset_top = -120.0
	vf_bottom.offset_bottom = -64.0
	vf_bottom.add_theme_stylebox_override("panel", _panel_style())
	_viewfinder_root.add_child(vf_bottom)

	var vf_vbox := VBoxContainer.new()
	vf_bottom.add_child(vf_vbox)

	_vf_tags_label = Label.new()
	_vf_tags_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vf_tags_label.add_theme_font_size_override("font_size", 14)
	_vf_tags_label.modulate = Color(0.98, 0.90, 0.62)
	vf_vbox.add_child(_vf_tags_label)

	_vf_score_label = Label.new()
	_vf_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vf_score_label.add_theme_font_size_override("font_size", 12)
	_vf_score_label.modulate = Color(0.86, 0.92, 0.88)
	vf_vbox.add_child(_vf_score_label)

	# 2) Painel do Celular / VibeTube Studio & Diário do Nômade
	_studio_panel = PanelContainer.new()
	_studio_panel.anchor_left = 0.5
	_studio_panel.anchor_right = 0.5
	_studio_panel.anchor_top = 0.5
	_studio_panel.anchor_bottom = 0.5
	_studio_panel.offset_left = -340.0
	_studio_panel.offset_right = 340.0
	_studio_panel.offset_top = -245.0
	_studio_panel.offset_bottom = 245.0
	_studio_panel.visible = false
	_studio_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_studio_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 8)
	_studio_panel.add_child(outer_vbox)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	outer_vbox.add_child(tabs_row)

	var header := Label.new()
	header.text = "CELULAR NÔMADE"
	header.add_theme_font_size_override("font_size", 16)
	header.modulate = Color(1.0, 0.48, 0.38)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_row.add_child(header)

	_add_phone_tab_button(tabs_row, &"studio", "▶ VibeTube")
	_add_phone_tab_button(tabs_row, &"journal", "📓 Diário")

	var tab_sep := HSeparator.new()
	outer_vbox.add_child(tab_sep)

	var content_holder := Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_child(content_holder)

	_studio_scroll = ScrollContainer.new()
	_studio_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_studio_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content_holder.add_child(_studio_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	_studio_scroll.add_child(vbox)

	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 14)
	_stats_label.modulate = Color(0.96, 0.94, 0.88)
	vbox.add_child(_stats_label)

	_signal_banner = Label.new()
	_signal_banner.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_signal_banner)

	var cam_btn := Button.new()
	cam_btn.text = "Abrir Câmera (Gravar Clipe em 1ª pessoa)"
	cam_btn.pressed.connect(open_viewfinder)
	vbox.add_child(cam_btn)

	var clip_hdr := Label.new()
	clip_hdr.text = "Clipes disponíveis (selecione 2 a 4 para montar um vídeo):"
	clip_hdr.add_theme_font_size_override("font_size", 13)
	clip_hdr.modulate = Color(0.95, 0.86, 0.66)
	vbox.add_child(clip_hdr)

	_clips_box = VBoxContainer.new()
	_clips_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_clips_box)

	_publish_btn = Button.new()
	_publish_btn.text = "Editar e Publicar Vídeo"
	_publish_btn.pressed.connect(_on_publish_pressed)
	vbox.add_child(_publish_btn)

	var vid_hdr := Label.new()
	vid_hdr.text = "Vídeos publicados:"
	vid_hdr.add_theme_font_size_override("font_size", 13)
	vid_hdr.modulate = Color(0.95, 0.86, 0.66)
	vbox.add_child(vid_hdr)

	_videos_box = VBoxContainer.new()
	_videos_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_videos_box)

	_journal_scroll = ScrollContainer.new()
	_journal_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_journal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_journal_scroll.visible = false
	content_holder.add_child(_journal_scroll)

	var journal_margin := MarginContainer.new()
	journal_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_margin.add_theme_constant_override("margin_right", 12)
	_journal_scroll.add_child(journal_margin)

	_journal_panel = JournalPanel.new()
	journal_margin.add_child(_journal_panel)

	var close_btn := Button.new()
	close_btn.text = "Fechar Celular [Tab / Esc]"
	close_btn.pressed.connect(close_all)
	outer_vbox.add_child(close_btn)


func _add_phone_tab_button(parent: HBoxContainer, tab_id: StringName, label: String) -> void:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(126.0, 30.0)
	btn.pressed.connect(func() -> void: select_phone_tab(tab_id))
	parent.add_child(btn)
	_tab_buttons[tab_id] = btn


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.09, 0.09, 0.90)
	s.border_color = Color(0.96, 0.46, 0.36, 0.55)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.content_margin_left = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 12.0
	return s
