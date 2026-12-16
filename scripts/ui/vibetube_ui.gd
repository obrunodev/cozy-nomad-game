class_name VibeTubeUI
extends CanvasLayer
## Coordenador fino do Viewfinder em 1ª pessoa e do Celular VibeTube 2.0 (4 abas + Resumo Matinal).

var _capture: ClipCapture = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _lighting: WorldLighting = null
var _journal: NomadJournal = null
var _forecast: WeatherForecast = null
var _camp: CampManager = null

var _viewfinder: VibeTubeViewfinder = null
var _studio_panel: PanelContainer = null
var _tab_buttons: Dictionary[StringName, Button] = {}
var _tab_scrolls: Dictionary[StringName, ScrollContainer] = {}
var _studio_panel_view: VibeTubeStudioPanel = null
var _videos_panel_view: VibeTubeVideosPanel = null
var _milestones_panel_view: VibeTubeMilestonesPanel = null
var _journal_panel: JournalPanel = null
var _morning_modal: VibeTubeMorningModal = null

var _active_tab: StringName = &"studio"
var _prev_state_before_camera: PlayerController.PlayerState = PlayerController.PlayerState.ON_FOOT
var _prev_view_before_camera: bool = false


func _ready() -> void:
	_build_ui()


func setup(
	capture: ClipCapture,
	player: PlayerController,
	hud: GameHUD,
	lighting: WorldLighting,
	journal: NomadJournal = null,
	forecast: WeatherForecast = null,
	camp_manager: CampManager = null
) -> void:
	_capture = capture
	_player = player
	_hud = hud
	_lighting = lighting
	_journal = journal
	_forecast = forecast
	_camp = camp_manager


func bind_camp_manager(camp_manager: CampManager) -> void:
	_camp = camp_manager


func _process(delta: float) -> void:
	if _viewfinder != null and _viewfinder.visible and _capture != null:
		_viewfinder.step(delta, _capture)


func _input(event: InputEvent) -> void:
	if _studio_panel != null and _studio_panel.visible and is_title_focused():
		if event.is_action_pressed(&"toggle_phone"):
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"cancel"):
			_studio_panel_view.release_title_focus()
			get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _capture == null:
		return

	if _studio_panel != null and _studio_panel.visible and is_title_focused():
		if (
			event.is_action_pressed(&"toggle_phone")
			or event.is_action_pressed(&"camp_menu")
			or event.is_action_pressed(&"toggle_camera")
			or event.is_action_pressed(&"interact")
		):
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"cancel"):
			_studio_panel_view.release_title_focus()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(&"toggle_phone"):
		if _studio_panel.visible:
			close_all()
			get_viewport().set_input_as_handled()
		elif _camp != null and not _camp.placing_kind.is_empty():
			get_viewport().set_input_as_handled()
		elif _viewfinder.visible:
			open_studio()
			get_viewport().set_input_as_handled()
		elif not _player.has_open_ui_menu():
			open_studio()
			get_viewport().set_input_as_handled()
		return

	if _viewfinder.visible:
		if event.is_action(&"jump") or event.is_action(&"interact"):
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"cancel"):
			close_all()
			get_viewport().set_input_as_handled()
	elif _studio_panel.visible and event.is_action_pressed(&"cancel"):
		if _morning_modal != null and _morning_modal.visible:
			_on_morning_modal_dismissed()
		else:
			close_all()
		get_viewport().set_input_as_handled()


func is_viewfinder_open() -> bool:
	return _viewfinder != null and _viewfinder.visible


func is_studio_open() -> bool:
	return _studio_panel != null and _studio_panel.visible


func is_morning_modal_visible() -> bool:
	return _morning_modal != null and _morning_modal.visible


func is_title_focused() -> bool:
	return _studio_panel_view != null and _studio_panel_view.has_title_focus()


func get_active_tab() -> StringName:
	return _active_tab


func get_rec_progress() -> float:
	return _viewfinder.get_rec_progress() if _viewfinder != null else 0.0


func open_viewfinder() -> void:
	if _player == null:
		return
	_studio_panel.visible = false
	_viewfinder.reset_hold()
	_player.set_ui_menu_open(&"vibetube", false)
	if _player.current_state == PlayerController.PlayerState.SITTING_RELAX or _player.current_state == PlayerController.PlayerState.FISHING:
		_prev_state_before_camera = _player.current_state
		_prev_view_before_camera = _player.is_third_person
		_player.set_view_mode(false, true)
	elif _player.current_state != PlayerController.PlayerState.CAMERA_MODE:
		_prev_state_before_camera = _player.current_state
		if _prev_state_before_camera == PlayerController.PlayerState.ON_FOOT:
			_player.enter_state(PlayerController.PlayerState.CAMERA_MODE)
	_player.set_camera_overlay_active(true)
	_viewfinder.visible = true


func open_studio(tab_id: StringName = &"studio") -> void:
	if _player == null or _capture == null:
		return
	var was_open: bool = is_studio_open()
	if _camp != null and not _camp.placing_kind.is_empty():
		_camp.cancel_placing()
	_viewfinder.visible = false
	_viewfinder.reset_hold()
	_player.set_camera_overlay_active(false)
	if _player.current_state == PlayerController.PlayerState.CAMERA_MODE:
		_player.enter_state(_prev_state_before_camera)
	elif (
		(_prev_state_before_camera == PlayerController.PlayerState.SITTING_RELAX or _prev_state_before_camera == PlayerController.PlayerState.FISHING)
		and _player.current_state == _prev_state_before_camera
	):
		_player.set_view_mode(_prev_view_before_camera, true)
		_prev_state_before_camera = PlayerController.PlayerState.ON_FOOT
	_studio_panel.visible = true
	if not was_open:
		UIAudioBank.play_ui(self, UIAudioBank.get_menu_open_stream(), -8.0)
	_player.set_ui_menu_open(&"vibetube", true)
	select_phone_tab(tab_id, false)

	if tab_id == &"studio" and _capture.simulator.has_unseen_morning_summary():
		open_morning_summary()
	elif _morning_modal != null:
		_morning_modal.visible = false


func open_journal() -> void:
	open_studio(&"journal")


func open_morning_summary() -> void:
	if _capture == null or _morning_modal == null:
		return
	var sim: VibeTubeSimulator = _capture.simulator
	var summary: Dictionary = sim.pending_morning_summary
	if summary.is_empty():
		var day_num: int = _lighting.day_count if _lighting != null else 1
		summary = {
			"day": day_num,
			"views_gained": 0,
			"subs_gained": 0,
			"revenue_gained": 0,
			"highlight_video_title": sim.published_videos[sim.published_videos.size() - 1].title if not sim.published_videos.is_empty() else "",
			"highlight_went_viral": false,
			"highlight_comment_author": "",
			"highlight_comment_text": "",
		}
	_morning_modal.populate(summary, sim.get_recent_daily_history(7))
	_morning_modal.visible = true
	if _tab_scrolls.has(_active_tab):
		_tab_scrolls[_active_tab].visible = false


func select_phone_tab(tab_id: StringName, play_sfx: bool = false) -> void:
	if play_sfx and tab_id != _active_tab:
		UIAudioBank.play_ui(self, UIAudioBank.get_tab_switch_stream(), -8.0)
	_active_tab = tab_id
	if _morning_modal != null and tab_id != &"studio":
		_morning_modal.visible = false
	for key: StringName in _tab_scrolls.keys():
		_tab_scrolls[key].visible = (key == tab_id) and not (_morning_modal != null and _morning_modal.visible)
	for key: StringName in _tab_buttons.keys():
		var btn: Button = _tab_buttons[key]
		btn.modulate = Color(1.0, 0.92, 0.70) if key == tab_id else Color(0.76, 0.74, 0.70)
	_refresh_active_tab()


func close_all() -> void:
	var was_open: bool = is_studio_open() or is_viewfinder_open()
	if _studio_panel_view != null:
		_studio_panel_view.release_title_focus()
	if _viewfinder != null:
		_viewfinder.reset_hold()
		_viewfinder.visible = false
	if _morning_modal != null:
		_morning_modal.visible = false
	if _studio_panel != null:
		_studio_panel.visible = false
	if was_open:
		UIAudioBank.play_ui(self, UIAudioBank.get_menu_close_stream(), -8.0)
	if _player != null:
		_player.set_camera_overlay_active(false)
		_player.set_ui_menu_open(&"vibetube", false)
		if _player.current_state == PlayerController.PlayerState.CAMERA_MODE:
			_player.enter_state(_prev_state_before_camera)
		elif (
			(_prev_state_before_camera == PlayerController.PlayerState.SITTING_RELAX or _prev_state_before_camera == PlayerController.PlayerState.FISHING)
			and _player.current_state == _prev_state_before_camera
		):
			_player.set_view_mode(_prev_view_before_camera, true)
			_prev_state_before_camera = PlayerController.PlayerState.ON_FOOT


func _refresh_active_tab() -> void:
	if _capture == null or _player == null:
		return
	var day_num: int = _lighting.day_count if _lighting != null else 1
	var hour_val: float = _lighting.hour if _lighting != null else 8.0
	var sim: VibeTubeSimulator = _capture.simulator
	match _active_tab:
		&"studio":
			if _studio_panel_view != null:
				_studio_panel_view.refresh(sim, _player, day_num)
		&"videos":
			if _videos_panel_view != null:
				_videos_panel_view.refresh(sim)
		&"trends":
			if _milestones_panel_view != null:
				_milestones_panel_view.refresh(sim, day_num)
		&"journal":
			if _journal_panel != null:
				_journal_panel.refresh(_journal, _forecast, day_num, hour_val)


func _on_clip_recorded(clip: ClipData) -> void:
	if _hud != null and clip != null:
		_hud.show_toast("Clipe gravado: %s (+%.0f pts)" % [clip.label, clip.base_points], 2.5)


func _on_publish_requested(title: String, clip_ids: Array[StringName], style: StringName) -> void:
	if _capture == null or _player == null:
		return
	var chosen: Array[ClipData] = []
	for c: ClipData in _capture.simulator.get_unused_clips():
		if clip_ids.has(c.clip_id):
			chosen.append(c)

	var day_num: int = _lighting.day_count if _lighting != null else 1
	var has_net: bool = SignalCoverage.has_signal_at(_player.global_position)
	var trend_tag: StringName = _capture.simulator.trends.get_trend_tag(day_num)
	var final_title: String = title.strip_edges()
	if final_title.is_empty():
		final_title = VibeTubeTrends.suggest_video_title(chosen, style, trend_tag)
	var comfort_r: float = clampf(_player.needs.comfort / NeedsSimulator.MAX_VALUE, 0.0, 1.0)

	var video: VideoData = _capture.simulator.publish_video(
		final_title, chosen, day_num, has_net, _player.needs, style, trend_tag, comfort_r
	)
	if video != null:
		_studio_panel_view.clear_after_publish()
		if _hud != null:
			var req_txt: String = " · 📌 Pedido atendido!" if video.fulfilled_request else ""
			_hud.show_toast(
				"Publicado no VibeTube: %s (Score %.0f)%s" % [video.title, video.video_score, req_txt],
				3.8
			)
	_refresh_active_tab()


func _on_morning_modal_dismissed() -> void:
	if _capture != null:
		_capture.simulator.mark_morning_summary_seen()
	if _morning_modal != null:
		_morning_modal.visible = false
	if _tab_scrolls.has(_active_tab):
		_tab_scrolls[_active_tab].visible = true
	if _hud != null:
		_hud.set_morning_badge(false)
	_refresh_active_tab()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_viewfinder = VibeTubeViewfinder.new()
	_viewfinder.clip_recorded.connect(_on_clip_recorded)
	root.add_child(_viewfinder)

	_studio_panel = PanelContainer.new()
	_studio_panel.anchor_left = 0.5
	_studio_panel.anchor_right = 0.5
	_studio_panel.anchor_top = 0.5
	_studio_panel.anchor_bottom = 0.5
	_studio_panel.offset_left = -370.0
	_studio_panel.offset_right = 370.0
	_studio_panel.offset_top = -285.0
	_studio_panel.offset_bottom = 285.0
	_studio_panel.visible = false
	_studio_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_studio_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 8)
	_studio_panel.add_child(outer_vbox)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 6)
	outer_vbox.add_child(tabs_row)

	var header := Label.new()
	header.text = "CELULAR NÔMADE"
	header.add_theme_font_size_override("font_size", 15)
	header.modulate = Color(1.0, 0.48, 0.38)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_row.add_child(header)

	_add_phone_tab_button(tabs_row, &"studio", "▶ Estúdio")
	_add_phone_tab_button(tabs_row, &"videos", "🎬 Vídeos")
	_add_phone_tab_button(tabs_row, &"trends", "🔥 Marcos")
	_add_phone_tab_button(tabs_row, &"journal", "📓 Diário")

	outer_vbox.add_child(HSeparator.new())

	var content_holder := Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_child(content_holder)

	_studio_panel_view = VibeTubeStudioPanel.new()
	_studio_panel_view.open_camera_requested.connect(open_viewfinder)
	_studio_panel_view.open_morning_summary_requested.connect(open_morning_summary)
	_studio_panel_view.publish_requested.connect(_on_publish_requested)
	_add_tab_scroll(content_holder, &"studio", _studio_panel_view, true)

	_videos_panel_view = VibeTubeVideosPanel.new()
	_add_tab_scroll(content_holder, &"videos", _videos_panel_view, false)

	_milestones_panel_view = VibeTubeMilestonesPanel.new()
	_add_tab_scroll(content_holder, &"trends", _milestones_panel_view, false)

	_journal_panel = JournalPanel.new()
	_add_tab_scroll(content_holder, &"journal", _journal_panel, false)

	_morning_modal = VibeTubeMorningModal.new()
	_morning_modal.visible = false
	_morning_modal.dismissed.connect(_on_morning_modal_dismissed)
	content_holder.add_child(_morning_modal)

	var close_btn := Button.new()
	close_btn.text = "Fechar Celular [Tab / Esc]"
	close_btn.pressed.connect(close_all)
	outer_vbox.add_child(close_btn)


func _add_tab_scroll(parent: Control, tab_id: StringName, child_view: Control, start_visible: bool) -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.visible = start_visible
	parent.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 12)
	scroll.add_child(margin)
	margin.add_child(child_view)
	_tab_scrolls[tab_id] = scroll


func _add_phone_tab_button(parent: HBoxContainer, tab_id: StringName, label: String) -> void:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(106.0, 28.0)
	btn.pressed.connect(func() -> void: select_phone_tab(tab_id, true))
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
