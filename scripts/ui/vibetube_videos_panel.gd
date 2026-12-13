class_name VibeTubeVideosPanel
extends VBoxContainer
## Painel modular de Vídeos Publicados & Comentários Reativos da comunidade.

var _detail_card: PanelContainer = null
var _detail_thumb_holder: PanelContainer = null
var _detail_title_lbl: Label = null
var _detail_meta_lbl: Label = null
var _comments_box: VBoxContainer = null
var _list_box: VBoxContainer = null

var _selected_video_id: StringName = &""


func _init() -> void:
	name = "VibeTubeVideosPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_layout()


func refresh(sim: VibeTubeSimulator) -> void:
	if sim == null:
		return
	for ch: Node in _list_box.get_children():
		_list_box.remove_child(ch)
		ch.queue_free()

	if sim.published_videos.is_empty():
		_detail_card.visible = false
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhum vídeo publicado ainda. Monte seu primeiro vídeo no Estúdio!"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.modulate = Color(0.76, 0.74, 0.70)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty_lbl)
		return

	var selected_video: VideoData = null
	for v: VideoData in sim.published_videos:
		if v.video_id == _selected_video_id:
			selected_video = v
			break
	if selected_video == null:
		selected_video = sim.published_videos[sim.published_videos.size() - 1]
		_selected_video_id = selected_video.video_id

	_render_detail(selected_video)

	for i: int in range(sim.published_videos.size() - 1, -1, -1):
		var v: VideoData = sim.published_videos[i]
		var card := PanelContainer.new()
		var is_sel: bool = v.video_id == _selected_video_id
		card.add_theme_stylebox_override("panel", _card_style(is_sel))
		_list_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		row.add_child(_make_thumbnail_node(v.thumbnail_path, Vector2(78.0, 44.0)))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var badges: PackedStringArray = PackedStringArray([VibeTubeSimulator.get_style_label(v.style)])
		if v.went_viral:
			badges.append("VIRAL!")
		if v.matched_trend:
			badges.append("🔥 EM ALTA")
		if v.fulfilled_request:
			badges.append("📌 Pedido")

		var t_lbl := Label.new()
		t_lbl.text = "%s  [%s]" % [v.title, " · ".join(badges)]
		t_lbl.add_theme_font_size_override("font_size", 12)
		t_lbl.modulate = Color(1.0, 0.88, 0.48) if v.went_viral else Color(0.96, 0.94, 0.88)
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(t_lbl)

		var m_lbl := Label.new()
		m_lbl.text = "Dia %d · %d views · +%d inscritos (%.2f%%) · $ %d · 💬 %d" % [
			v.day_published,
			v.current_views,
			v.current_subscribers,
			v.conversion_rate * 100.0,
			v.total_revenue_paid,
			v.comments.size(),
		]
		m_lbl.add_theme_font_size_override("font_size", 11)
		m_lbl.modulate = Color(0.80, 0.80, 0.76)
		m_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(m_lbl)

		var open_btn := Button.new()
		open_btn.text = "Ler"
		open_btn.custom_minimum_size = Vector2(54.0, 28.0)
		var vid_id: StringName = v.video_id
		open_btn.pressed.connect(func() -> void:
			_selected_video_id = vid_id
			refresh(sim)
		)
		row.add_child(open_btn)


func _render_detail(v: VideoData) -> void:
	_detail_card.visible = true
	for ch: Node in _detail_thumb_holder.get_children():
		_detail_thumb_holder.remove_child(ch)
		ch.queue_free()
	_detail_thumb_holder.add_child(_make_thumbnail_node(v.thumbnail_path, Vector2(148.0, 84.0)))

	_detail_title_lbl.text = v.title
	var viral_txt: String = " · 🔥 VIRAL!" if v.went_viral else ""
	_detail_meta_lbl.text = "%s · Dia %d%s\n%d views · +%d inscritos (%.2f%%) · Receita: $ %d" % [
		VibeTubeSimulator.get_style_label(v.style),
		v.day_published,
		viral_txt,
		v.current_views,
		v.current_subscribers,
		v.conversion_rate * 100.0,
		v.total_revenue_paid,
	]

	for ch: Node in _comments_box.get_children():
		_comments_box.remove_child(ch)
		ch.queue_free()

	if v.comments.is_empty():
		var no_c := Label.new()
		no_c.text = "Ainda sem comentários neste vídeo."
		no_c.add_theme_font_size_override("font_size", 11)
		no_c.modulate = Color(0.70, 0.70, 0.66)
		_comments_box.add_child(no_c)
		return

	for cm: Dictionary in v.comments:
		var c_card := PanelContainer.new()
		c_card.add_theme_stylebox_override("panel", _comment_style())
		_comments_box.add_child(c_card)

		var c_lbl := Label.new()
		c_lbl.text = "%s (♥ %d): %s" % [
			String(cm.get("author", "@Inscrito")),
			int(cm.get("likes", 1)),
			String(cm.get("text", "")),
		]
		c_lbl.add_theme_font_size_override("font_size", 11)
		c_lbl.modulate = Color(0.92, 0.92, 0.88)
		c_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c_card.add_child(c_lbl)


func _make_thumbnail_node(thumb_path: String, min_sz: Vector2) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = min_sz
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.18, 0.17, 0.16, 0.95)
	st.border_color = Color(0.68, 0.60, 0.48, 0.40)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", st)

	var tex: ImageTexture = ThumbnailCache.get_texture(thumb_path)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = min_sz - Vector2(2.0, 2.0)
		frame.add_child(tr)
	else:
		var lbl := Label.new()
		lbl.text = "VIBETUBE"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.modulate = Color(0.75, 0.72, 0.66)
		frame.add_child(lbl)
	return frame


func _build_layout() -> void:
	_detail_card = PanelContainer.new()
	_detail_card.visible = false
	_detail_card.add_theme_stylebox_override("panel", _card_style(true))
	add_child(_detail_card)

	var d_vbox := VBoxContainer.new()
	d_vbox.add_theme_constant_override("separation", 6)
	_detail_card.add_child(d_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	d_vbox.add_child(top_row)

	_detail_thumb_holder = PanelContainer.new()
	_detail_thumb_holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	top_row.add_child(_detail_thumb_holder)

	var meta_col := VBoxContainer.new()
	meta_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_col.add_theme_constant_override("separation", 4)
	top_row.add_child(meta_col)

	_detail_title_lbl = Label.new()
	_detail_title_lbl.add_theme_font_size_override("font_size", 14)
	_detail_title_lbl.modulate = Color(1.0, 0.90, 0.56)
	_detail_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_col.add_child(_detail_title_lbl)

	_detail_meta_lbl = Label.new()
	_detail_meta_lbl.add_theme_font_size_override("font_size", 11)
	_detail_meta_lbl.modulate = Color(0.88, 0.88, 0.84)
	_detail_meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_col.add_child(_detail_meta_lbl)

	var cm_hdr := Label.new()
	cm_hdr.text = "💬 Comentários da Comunidade:"
	cm_hdr.add_theme_font_size_override("font_size", 12)
	cm_hdr.modulate = Color(0.95, 0.86, 0.66)
	d_vbox.add_child(cm_hdr)

	_comments_box = VBoxContainer.new()
	_comments_box.add_theme_constant_override("separation", 4)
	d_vbox.add_child(_comments_box)

	var list_hdr := Label.new()
	list_hdr.text = "Histórico de Vídeos Publicados:"
	list_hdr.add_theme_font_size_override("font_size", 12)
	list_hdr.modulate = Color(0.95, 0.86, 0.66)
	add_child(list_hdr)

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 4)
	add_child(_list_box)


func _card_style(selected: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.16, 0.15, 0.14, 0.94) if selected else Color(0.13, 0.12, 0.11, 0.90)
	s.border_color = Color(1.0, 0.82, 0.44, 0.62) if selected else Color(0.72, 0.64, 0.52, 0.25)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s


func _comment_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.11, 0.11, 0.12, 0.90)
	s.border_color = Color(0.58, 0.62, 0.72, 0.20)
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	s.content_margin_left = 8.0
	s.content_margin_right = 8.0
	s.content_margin_top = 5.0
	s.content_margin_bottom = 5.0
	return s
