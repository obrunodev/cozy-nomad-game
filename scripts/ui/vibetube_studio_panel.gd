class_name VibeTubeStudioPanel
extends VBoxContainer
## Painel modular da aba Estúdio: stats, tendência/pedido, seleção de clipes com miniaturas, título e estilo.

signal open_camera_requested
signal open_morning_summary_requested
signal publish_requested(title: String, clip_ids: Array[StringName], style: StringName)
signal selection_changed

const STYLE_HINTS: Dictionary[StringName, String] = {
	&"balanced": "Vlog Raiz: equilíbrio clássico entre alcance e novos inscritos.",
	&"asmr": "ASMR: menos views totais, mas conversão muito maior em inscritos!",
	&"adventure": "Aventura: +chance de viralizar e mais views (ótimo para gerar RPM/$).",
}

var _stats_label: Label = null
var _summary_btn: Button = null
var _signal_banner: Label = null
var _trend_banner_lbl: Label = null
var _request_banner_lbl: Label = null
var _clips_box: VBoxContainer = null
var _title_edit: LineEdit = null
var _style_buttons: Dictionary[StringName, Button] = {}
var _style_hint_lbl: Label = null
var _publish_btn: Button = null

var _selected_clip_ids: Array[StringName] = []
var _selected_style: StringName = VibeTubeSimulator.STYLE_BALANCED
var _title_manually_edited: bool = false
var _last_clips_cache: Array[ClipData] = []
var _last_clip_cards: Dictionary[StringName, PanelContainer] = {}
var _last_trend_tag: StringName = &""
var _last_has_net: bool = false
var _last_can_edit: bool = false


func _init() -> void:
	name = "VibeTubeStudioPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)
	_build_layout()


func has_title_focus() -> bool:
	return _title_edit != null and _title_edit.has_focus()


func release_title_focus() -> void:
	if _title_edit != null and _title_edit.has_focus():
		_title_edit.release_focus()


func get_selected_clip_ids() -> Array[StringName]:
	return _selected_clip_ids.duplicate()


func get_selected_style() -> StringName:
	return _selected_style


func clear_after_publish() -> void:
	_selected_clip_ids.clear()
	_title_manually_edited = false
	if _title_edit != null:
		_title_edit.text = ""


func refresh(
	sim: VibeTubeSimulator,
	player: PlayerController,
	current_day: int
) -> void:
	if sim == null or player == null:
		return

	_stats_label.text = "Inscritos: %d  ·  Views: %d  ·  Receita: $ %d" % [
		sim.subscribers, sim.total_views, sim.total_revenue_earned
	]
	_summary_btn.text = "📊 Resumo!" if sim.has_unseen_morning_summary() else "📊 Resumo"
	_summary_btn.modulate = Color(1.0, 0.90, 0.44) if sim.has_unseen_morning_summary() else Color(0.88, 0.86, 0.82)

	var has_net: bool = SignalCoverage.has_signal_at(player.global_position)
	var zone_name: String = SignalCoverage.signal_zone_name(player.global_position)
	_signal_banner.text = "Rede: %s · Energia para editar: %.0f/%.0f" % [
		zone_name, player.needs.energy, VibeTubeSimulator.EDIT_ENERGY_COST
	]
	_signal_banner.modulate = Color(0.58, 0.92, 0.64) if has_net else Color(1.0, 0.56, 0.50)

	var day_num: int = maxi(1, current_day)
	var trend: Dictionary = sim.trends.get_daily_trend(day_num)
	_last_trend_tag = trend.get("tag", &"") as StringName
	_trend_banner_lbl.text = "🔥 EM ALTA hoje: %s (+30%% chance viral)" % String(trend.get("title", ""))

	var req: Dictionary = sim.trends.get_daily_request(day_num)
	var req_done: bool = sim.is_request_fulfilled_on_day(day_num)
	if req_done:
		_request_banner_lbl.text = "✔ Pedido atendido hoje (%s): +%d inscritos garantidos!" % [
			String(req.get("author", "")), int(req.get("bonus_subs", 20))
		]
		_request_banner_lbl.modulate = Color(0.62, 0.94, 0.66)
	else:
		_request_banner_lbl.text = "📌 Pedido (%s): \"%s\"" % [
			String(req.get("author", "")), String(req.get("text", ""))
		]
		_request_banner_lbl.modulate = Color(0.96, 0.90, 0.72)

	_rebuild_clips_list(sim)

	var chosen_clips: Array[ClipData] = _resolve_selected_clips()
	if not _title_manually_edited:
		if chosen_clips.is_empty():
			_title_edit.text = ""
		else:
			_title_edit.text = VibeTubeTrends.suggest_video_title(chosen_clips, _selected_style, _last_trend_tag)

	_update_style_buttons()

	_last_has_net = has_net
	_last_can_edit = player.needs.can_edit_video()
	_update_publish_button(chosen_clips.size())


func _rebuild_clips_list(sim: VibeTubeSimulator) -> void:
	for ch: Node in _clips_box.get_children():
		_clips_box.remove_child(ch)
		ch.queue_free()
	_last_clip_cards.clear()

	var unused: Array[ClipData] = sim.get_unused_clips()
	_last_clips_cache = unused
	var valid_ids: Array[StringName] = []
	for uc: ClipData in unused:
		valid_ids.append(uc.clip_id)
	for idx: int in range(_selected_clip_ids.size() - 1, -1, -1):
		if not valid_ids.has(_selected_clip_ids[idx]):
			_selected_clip_ids.remove_at(idx)

	if unused.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhum clipe novo. Abra a câmera para gravar momentos da viagem!"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.modulate = Color(0.76, 0.74, 0.70)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_clips_box.add_child(empty_lbl)
		return

	for c: ClipData in unused:
		var card := PanelContainer.new()
		var is_sel: bool = _selected_clip_ids.has(c.clip_id)
		card.add_theme_stylebox_override("panel", _clip_card_style(is_sel))
		_clips_box.add_child(card)
		_last_clip_cards[c.clip_id] = card

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var cb := CheckBox.new()
		cb.button_pressed = is_sel
		var cid: StringName = c.clip_id
		cb.toggled.connect(func(pressed: bool) -> void:
			_toggle_clip_selection(cid, pressed, sim)
		)
		row.add_child(cb)

		var thumb_box := _build_thumb_preview(c.thumbnail_path)
		row.add_child(thumb_box)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 2)
		row.add_child(info_col)

		var title_lbl := Label.new()
		title_lbl.text = "%s (%.0f pts)" % [c.label, c.base_points]
		title_lbl.add_theme_font_size_override("font_size", 12)
		title_lbl.modulate = Color(0.96, 0.94, 0.88)
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_col.add_child(title_lbl)

		var badges: PackedStringArray = PackedStringArray()
		if c.framing_bonus > 1.05:
			badges.append("✦ Enquadramento +25%")
		if c.has_rare_night_event:
			badges.append("★ SOM RARO")
		if VibeTubeTrends.tags_match_trend(c.tags, _last_trend_tag):
			badges.append("🔥 EM ALTA")
		if not badges.is_empty():
			var badge_lbl := Label.new()
			badge_lbl.text = " · ".join(badges)
			badge_lbl.add_theme_font_size_override("font_size", 11)
			badge_lbl.modulate = Color(1.0, 0.86, 0.44)
			info_col.add_child(badge_lbl)


func _build_thumb_preview(thumb_path: String) -> Control:
	var holder := PanelContainer.new()
	holder.custom_minimum_size = Vector2(64.0, 36.0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.18, 0.17, 0.16, 0.95)
	st.border_color = Color(0.62, 0.56, 0.48, 0.35)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	holder.add_theme_stylebox_override("panel", st)

	var tex: ImageTexture = ThumbnailCache.get_texture(thumb_path)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(62.0, 34.0)
		holder.add_child(tr)
	else:
		var ph := Label.new()
		ph.text = "CAM"
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.add_theme_font_size_override("font_size", 10)
		ph.modulate = Color(0.72, 0.70, 0.66)
		holder.add_child(ph)
	return holder


func _toggle_clip_selection(clip_id: StringName, pressed: bool, _sim: VibeTubeSimulator) -> void:
	if pressed and not _selected_clip_ids.has(clip_id):
		if _selected_clip_ids.size() < VibeTubeSimulator.MAX_CLIPS_PER_VIDEO:
			_selected_clip_ids.append(clip_id)
	elif not pressed:
		_selected_clip_ids.erase(clip_id)
	if _last_clip_cards.has(clip_id):
		var card: PanelContainer = _last_clip_cards[clip_id]
		card.add_theme_stylebox_override("panel", _clip_card_style(_selected_clip_ids.has(clip_id)))
	var chosen: Array[ClipData] = _resolve_selected_clips()
	if not _title_manually_edited:
		_title_edit.text = (
			""
			if chosen.is_empty()
			else VibeTubeTrends.suggest_video_title(chosen, _selected_style, _last_trend_tag)
		)
	_update_publish_button(chosen.size())
	selection_changed.emit()


func _update_publish_button(sel_count: int) -> void:
	var can_pub: bool = (
		_last_has_net
		and _last_can_edit
		and sel_count >= VibeTubeSimulator.MIN_CLIPS_PER_VIDEO
		and sel_count <= VibeTubeSimulator.MAX_CLIPS_PER_VIDEO
	)
	_publish_btn.disabled = not can_pub
	_publish_btn.text = "Editar e Publicar Vídeo (%d/2–4 clipes · -15 energia)" % sel_count


func _resolve_selected_clips() -> Array[ClipData]:
	var out: Array[ClipData] = []
	for c: ClipData in _last_clips_cache:
		if _selected_clip_ids.has(c.clip_id):
			out.append(c)
	return out


func _select_style(style_id: StringName) -> void:
	_selected_style = style_id
	_update_style_buttons()
	var chosen: Array[ClipData] = _resolve_selected_clips()
	if not _title_manually_edited and not chosen.is_empty():
		_title_edit.text = VibeTubeTrends.suggest_video_title(chosen, _selected_style, _last_trend_tag)


func _update_style_buttons() -> void:
	for key: StringName in _style_buttons.keys():
		var btn: Button = _style_buttons[key]
		btn.modulate = Color(1.0, 0.90, 0.56) if key == _selected_style else Color(0.76, 0.74, 0.70)
	_style_hint_lbl.text = String(STYLE_HINTS.get(_selected_style, ""))


func _on_suggest_title_pressed() -> void:
	_title_manually_edited = false
	var chosen: Array[ClipData] = _resolve_selected_clips()
	if chosen.is_empty() and not _last_clips_cache.is_empty():
		chosen = [_last_clips_cache[0]]
	_title_edit.text = VibeTubeTrends.suggest_video_title(chosen, _selected_style, _last_trend_tag)


func _on_publish_clicked() -> void:
	var title_str: String = _title_edit.text.strip_edges()
	publish_requested.emit(title_str, _selected_clip_ids.duplicate(), _selected_style)


func _build_layout() -> void:
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	add_child(top_row)

	_stats_label = Label.new()
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.add_theme_font_size_override("font_size", 13)
	_stats_label.modulate = Color(0.96, 0.94, 0.88)
	top_row.add_child(_stats_label)

	_summary_btn = Button.new()
	_summary_btn.text = "📊 Resumo"
	_summary_btn.custom_minimum_size = Vector2(96.0, 28.0)
	_summary_btn.pressed.connect(func() -> void: open_morning_summary_requested.emit())
	top_row.add_child(_summary_btn)

	_signal_banner = Label.new()
	_signal_banner.add_theme_font_size_override("font_size", 12)
	add_child(_signal_banner)

	var trend_card := PanelContainer.new()
	trend_card.add_theme_stylebox_override("panel", _clip_card_style(false))
	add_child(trend_card)

	var trend_vbox := VBoxContainer.new()
	trend_vbox.add_theme_constant_override("separation", 3)
	trend_card.add_child(trend_vbox)

	_trend_banner_lbl = Label.new()
	_trend_banner_lbl.add_theme_font_size_override("font_size", 12)
	_trend_banner_lbl.modulate = Color(1.0, 0.80, 0.44)
	_trend_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trend_vbox.add_child(_trend_banner_lbl)

	_request_banner_lbl = Label.new()
	_request_banner_lbl.add_theme_font_size_override("font_size", 12)
	_request_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trend_vbox.add_child(_request_banner_lbl)

	var cam_btn := Button.new()
	cam_btn.text = "Abrir Câmera (Gravar Clipe em 1ª pessoa)"
	cam_btn.pressed.connect(func() -> void: open_camera_requested.emit())
	add_child(cam_btn)

	var clip_hdr := Label.new()
	clip_hdr.text = "Clipes disponíveis (selecione 2 a 4 para montar um vídeo):"
	clip_hdr.add_theme_font_size_override("font_size", 12)
	clip_hdr.modulate = Color(0.95, 0.86, 0.66)
	add_child(clip_hdr)

	var clips_scroll := ScrollContainer.new()
	clips_scroll.custom_minimum_size = Vector2(0.0, 148.0)
	clips_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(clips_scroll)

	_clips_box = VBoxContainer.new()
	_clips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clips_box.add_theme_constant_override("separation", 4)
	clips_scroll.add_child(_clips_box)

	var edit_card := PanelContainer.new()
	edit_card.add_theme_stylebox_override("panel", _clip_card_style(false))
	add_child(edit_card)

	var edit_vbox := VBoxContainer.new()
	edit_vbox.add_theme_constant_override("separation", 4)
	edit_card.add_child(edit_vbox)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	edit_vbox.add_child(title_row)

	var t_lbl := Label.new()
	t_lbl.text = "Título:"
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.modulate = Color(0.92, 0.88, 0.80)
	title_row.add_child(t_lbl)

	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Título automático ao selecionar clipes..."
	_title_edit.max_length = 72
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.custom_minimum_size = Vector2(0.0, 28.0)
	_title_edit.text_changed.connect(func(new_text: String) -> void:
		_title_manually_edited = not new_text.strip_edges().is_empty()
	)
	_title_edit.text_submitted.connect(func(_t: String) -> void:
		_title_edit.release_focus()
	)
	title_row.add_child(_title_edit)

	var sug_btn := Button.new()
	sug_btn.text = "✨ Sugerir"
	sug_btn.custom_minimum_size = Vector2(82.0, 28.0)
	sug_btn.pressed.connect(_on_suggest_title_pressed)
	title_row.add_child(sug_btn)

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	edit_vbox.add_child(style_row)

	var st_lbl := Label.new()
	st_lbl.text = "Estilo:"
	st_lbl.add_theme_font_size_override("font_size", 12)
	st_lbl.modulate = Color(0.92, 0.88, 0.80)
	style_row.add_child(st_lbl)

	_add_style_btn(style_row, VibeTubeSimulator.STYLE_BALANCED, "Vlog Raiz")
	_add_style_btn(style_row, VibeTubeSimulator.STYLE_ASMR, "ASMR")
	_add_style_btn(style_row, VibeTubeSimulator.STYLE_ADVENTURE, "Aventura")

	_style_hint_lbl = Label.new()
	_style_hint_lbl.add_theme_font_size_override("font_size", 11)
	_style_hint_lbl.modulate = Color(0.78, 0.80, 0.76)
	_style_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	edit_vbox.add_child(_style_hint_lbl)

	_publish_btn = Button.new()
	_publish_btn.text = "Editar e Publicar Vídeo"
	_publish_btn.pressed.connect(_on_publish_clicked)
	add_child(_publish_btn)


func _add_style_btn(parent: HBoxContainer, style_id: StringName, text_label: String) -> void:
	var btn := Button.new()
	btn.text = text_label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 28.0)
	btn.pressed.connect(func() -> void: _select_style(style_id))
	parent.add_child(btn)
	_style_buttons[style_id] = btn


func _clip_card_style(selected: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.18, 0.16, 0.13, 0.94) if selected else Color(0.14, 0.13, 0.12, 0.90)
	s.border_color = Color(1.0, 0.84, 0.44, 0.75) if selected else Color(0.72, 0.64, 0.52, 0.25)
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.content_margin_left = 8.0
	s.content_margin_right = 8.0
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	return s
