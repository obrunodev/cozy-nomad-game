class_name VibeTubeMilestonesPanel
extends VBoxContainer
## Painel modular exibindo Tendência do Dia, Pedido de Inscrito, Barra de Marcos e Permutas.

var _trend_title_lbl: Label = null
var _trend_desc_lbl: Label = null
var _req_lbl: Label = null
var _progress_lbl: Label = null
var _progress_bar: ProgressBar = null
var _milestones_box: VBoxContainer = null


func _init() -> void:
	name = "VibeTubeMilestonesPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_layout()


func refresh(sim: VibeTubeSimulator, current_day: int) -> void:
	if sim == null:
		return
	var day_num: int = maxi(1, current_day)
	var trend: Dictionary = sim.trends.get_daily_trend(day_num)
	_trend_title_lbl.text = "🔥 EM ALTA (Dia %d): %s (tag: %s)" % [
		day_num, String(trend.get("title", "")), String(trend.get("tag", ""))
	]
	_trend_desc_lbl.text = "%s (+30%% chance de viralizar)" % String(trend.get("description", ""))

	var req: Dictionary = sim.trends.get_daily_request(day_num)
	var fulfilled: bool = sim.is_request_fulfilled_on_day(day_num)
	if fulfilled:
		_req_lbl.text = "✔ Pedido do dia cumprido! %s agradeceu e você ganhou +%d inscritos." % [
			String(req.get("author", "")), int(req.get("bonus_subs", 20))
		]
		_req_lbl.modulate = Color(0.62, 0.94, 0.66)
	else:
		_req_lbl.text = "📌 Pedido de %s: \"%s\" (Recompensa: +%d inscritos)" % [
			String(req.get("author", "")),
			String(req.get("text", "")),
			int(req.get("bonus_subs", 20)),
		]
		_req_lbl.modulate = Color(0.96, 0.92, 0.78)

	var next_thr: int = sim.milestones.get_next_threshold(sim.subscribers)
	_progress_lbl.text = "Crescimento do Canal: %d / %d inscritos até o próximo marco" % [
		sim.subscribers, next_thr
	]
	_progress_bar.max_value = float(maxi(1, next_thr))
	_progress_bar.value = float(mini(sim.subscribers, next_thr))

	for ch: Node in _milestones_box.get_children():
		_milestones_box.remove_child(ch)
		ch.queue_free()

	for ms: Dictionary in sim.milestones.get_all_status():
		var st: StringName = ms["state"] as StringName
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _milestone_card_style(st))
		_milestones_box.add_child(card)

		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 3)
		card.add_child(mv)

		var hdr := Label.new()
		var status_tag: String = "🔒 Bloqueado"
		var hdr_col := Color(0.72, 0.70, 0.66)
		if st == VibeTubeMilestones.STATE_ACTIVE_OFFER:
			status_tag = "📩 PROPOSTA ATIVA!"
			hdr_col = Color(1.0, 0.88, 0.44)
		elif st == VibeTubeMilestones.STATE_COMPLETED:
			status_tag = "✔ CONCLUÍDO"
			hdr_col = Color(0.62, 0.94, 0.66)
		hdr.text = "%s — %s" % [String(ms["title"]), status_tag]
		hdr.add_theme_font_size_override("font_size", 12)
		hdr.modulate = hdr_col
		mv.add_child(hdr)

		var desc := Label.new()
		desc.text = "%s\nRecompensa: %s" % [String(ms["offer_desc"]), String(ms["reward_label"])]
		desc.add_theme_font_size_override("font_size", 11)
		desc.modulate = Color(0.86, 0.84, 0.80) if st != VibeTubeMilestones.STATE_LOCKED else Color(0.64, 0.62, 0.58)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mv.add_child(desc)


func _build_layout() -> void:
	var t_hdr := Label.new()
	t_hdr.text = "🔥 TENDÊNCIAS & PEDIDOS DO DIA"
	t_hdr.add_theme_font_size_override("font_size", 13)
	t_hdr.modulate = Color(0.98, 0.84, 0.56)
	add_child(t_hdr)

	var trend_card := PanelContainer.new()
	trend_card.add_theme_stylebox_override("panel", _milestone_card_style(VibeTubeMilestones.STATE_ACTIVE_OFFER))
	add_child(trend_card)

	var t_vbox := VBoxContainer.new()
	t_vbox.add_theme_constant_override("separation", 4)
	trend_card.add_child(t_vbox)

	_trend_title_lbl = Label.new()
	_trend_title_lbl.add_theme_font_size_override("font_size", 13)
	_trend_title_lbl.modulate = Color(1.0, 0.86, 0.44)
	_trend_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_vbox.add_child(_trend_title_lbl)

	_trend_desc_lbl = Label.new()
	_trend_desc_lbl.add_theme_font_size_override("font_size", 11)
	_trend_desc_lbl.modulate = Color(0.90, 0.88, 0.84)
	_trend_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_vbox.add_child(_trend_desc_lbl)

	_req_lbl = Label.new()
	_req_lbl.add_theme_font_size_override("font_size", 12)
	_req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_vbox.add_child(_req_lbl)

	var m_hdr := Label.new()
	m_hdr.text = "🏆 MARCOS DO CANAL & PERMUTAS (\"RECEBIDOS\")"
	m_hdr.add_theme_font_size_override("font_size", 13)
	m_hdr.modulate = Color(0.98, 0.84, 0.56)
	add_child(m_hdr)

	_progress_lbl = Label.new()
	_progress_lbl.add_theme_font_size_override("font_size", 12)
	_progress_lbl.modulate = Color(0.92, 0.90, 0.84)
	add_child(_progress_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0.0, 12.0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.18, 0.17, 0.16, 0.95)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.96, 0.68, 0.34, 1.0)
	fg.set_corner_radius_all(4)
	_progress_bar.add_theme_stylebox_override("background", bg)
	_progress_bar.add_theme_stylebox_override("fill", fg)
	add_child(_progress_bar)

	_milestones_box = VBoxContainer.new()
	_milestones_box.add_theme_constant_override("separation", 6)
	add_child(_milestones_box)


func _milestone_card_style(state: StringName) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.14, 0.13, 0.12, 0.92)
	if state == VibeTubeMilestones.STATE_ACTIVE_OFFER:
		s.border_color = Color(1.0, 0.80, 0.38, 0.68)
	elif state == VibeTubeMilestones.STATE_COMPLETED:
		s.border_color = Color(0.50, 0.88, 0.58, 0.55)
	else:
		s.border_color = Color(0.66, 0.60, 0.52, 0.25)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s
