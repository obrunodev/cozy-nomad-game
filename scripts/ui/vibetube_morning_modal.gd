class_name VibeTubeMorningModal
extends PanelContainer
## Cartão modal de Resumo da Manhã do VibeTube com notificações e mini-gráfico de 7 dias em _draw().

signal dismissed

var _title_lbl: Label = null
var _views_lbl: Label = null
var _subs_lbl: Label = null
var _rev_lbl: Label = null
var _highlight_lbl: Label = null
var _comment_lbl: Label = null
var _chart: SevenDayChart = null
var _close_btn: Button = null


func _init() -> void:
	name = "VibeTubeMorningModal"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", _modal_style())
	_build_layout()


func populate(summary: Dictionary, history_7d: Array[Dictionary]) -> void:
	var day_num: int = maxi(1, int(summary.get("day", 1)))
	var views_gained: int = maxi(0, int(summary.get("views_gained", 0)))
	var subs_gained: int = maxi(0, int(summary.get("subs_gained", 0)))
	var rev_gained: int = maxi(0, int(summary.get("revenue_gained", 0)))

	_title_lbl.text = "☀ RESUMO DA MANHÃ · DIA %d" % day_num
	_views_lbl.text = "+%d\nViews" % views_gained
	_subs_lbl.text = "+%d\nInscritos" % subs_gained
	_rev_lbl.text = "+$ %d\nReceita" % rev_gained

	var hl_title: String = String(summary.get("highlight_video_title", ""))
	var hl_viral: bool = bool(summary.get("highlight_went_viral", false))
	if hl_title.is_empty():
		_highlight_lbl.text = "Nenhum vídeo ativo gerando métricas ainda. Grave clipes e publique no Estúdio!"
		_highlight_lbl.modulate = Color(0.80, 0.78, 0.74)
	elif hl_viral:
		_highlight_lbl.text = "🔥 ALGORITMO EXPLODIU! \"%s\" viralizou durante a noite!" % hl_title
		_highlight_lbl.modulate = Color(1.0, 0.88, 0.44)
	else:
		_highlight_lbl.text = "▶ Em destaque: \"%s\" continua ganhando tração." % hl_title
		_highlight_lbl.modulate = Color(0.92, 0.94, 0.88)

	var c_author: String = String(summary.get("highlight_comment_author", ""))
	var c_text: String = String(summary.get("highlight_comment_text", ""))
	if c_author.is_empty() or c_text.is_empty():
		_comment_lbl.visible = false
	else:
		_comment_lbl.visible = true
		_comment_lbl.text = "💬 Comentário em destaque · %s: \"%s\"" % [c_author, c_text]

	_chart.set_data(history_7d)


func _build_layout() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.text = "☀ RESUMO DA MANHÃ"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_title_lbl.modulate = Color(1.0, 0.88, 0.52)
	vbox.add_child(_title_lbl)

	var metrics_row := HBoxContainer.new()
	metrics_row.add_theme_constant_override("separation", 8)
	vbox.add_child(metrics_row)

	_views_lbl = _make_metric_pill(metrics_row, Color(0.98, 0.86, 0.52))
	_subs_lbl = _make_metric_pill(metrics_row, Color(0.62, 0.88, 1.0))
	_rev_lbl = _make_metric_pill(metrics_row, Color(0.58, 0.94, 0.64))

	var hl_card := PanelContainer.new()
	hl_card.add_theme_stylebox_override("panel", _inner_card_style())
	vbox.add_child(hl_card)

	var hl_vbox := VBoxContainer.new()
	hl_vbox.add_theme_constant_override("separation", 4)
	hl_card.add_child(hl_vbox)

	_highlight_lbl = Label.new()
	_highlight_lbl.add_theme_font_size_override("font_size", 12)
	_highlight_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl_vbox.add_child(_highlight_lbl)

	_comment_lbl = Label.new()
	_comment_lbl.add_theme_font_size_override("font_size", 12)
	_comment_lbl.modulate = Color(0.86, 0.90, 0.96)
	_comment_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl_vbox.add_child(_comment_lbl)

	var chart_hdr := Label.new()
	chart_hdr.text = "Evolução de Views (últimos 7 dias):"
	chart_hdr.add_theme_font_size_override("font_size", 12)
	chart_hdr.modulate = Color(0.92, 0.86, 0.72)
	vbox.add_child(chart_hdr)

	_chart = SevenDayChart.new()
	_chart.custom_minimum_size = Vector2(0.0, 126.0)
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_chart)

	_close_btn = Button.new()
	_close_btn.text = "Continuar para o Estúdio"
	_close_btn.custom_minimum_size = Vector2(0.0, 34.0)
	_close_btn.pressed.connect(func() -> void: dismissed.emit())
	vbox.add_child(_close_btn)


func _make_metric_pill(parent: HBoxContainer, accent: Color) -> Label:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _inner_card_style())
	parent.add_child(card)

	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.modulate = accent
	card.add_child(lbl)
	return lbl


func _modal_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.09, 0.09, 1.0)
	s.border_color = Color(1.0, 0.80, 0.40, 0.78)
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 12.0
	return s


func _inner_card_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.16, 0.15, 0.14, 0.94)
	s.border_color = Color(0.75, 0.66, 0.52, 0.25)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s


class SevenDayChart extends Control:
	var _bars: Array[Dictionary] = []

	func set_data(history_7d: Array[Dictionary]) -> void:
		_bars.clear()
		for item: Dictionary in history_7d:
			_bars.append({
				"day": int(item.get("day", 1)),
				"views": maxi(0, int(item.get("views", 0))),
			})
		while _bars.size() < 7:
			_bars.push_front({"day": 0, "views": 0})
		if _bars.size() > 7:
			_bars = _bars.slice(_bars.size() - 7, _bars.size())
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.08, 0.08, 0.09, 0.95), true)
		draw_rect(rect, Color(0.70, 0.62, 0.50, 0.28), false, 1.0)

		var font: Font = ThemeDB.fallback_font
		var pad_x: float = 16.0
		var pad_top: float = 26.0
		var pad_bottom: float = 22.0
		var plot_w: float = maxf(size.x - pad_x * 2.0, 20.0)
		var plot_h: float = maxf(size.y - pad_top - pad_bottom, 20.0)

		# Linhas horizontais sutis de referência
		for step_i: int in [1, 2, 3]:
			var gy: float = pad_top + plot_h * (float(step_i) / 3.0)
			draw_line(
				Vector2(pad_x, gy),
				Vector2(pad_x + plot_w, gy),
				Color(0.65, 0.62, 0.58, 0.16),
				1.0
			)

		var max_views: int = 1
		for b: Dictionary in _bars:
			max_views = maxi(max_views, int(b["views"]))

		var slot_w: float = plot_w / 7.0
		var bar_w: float = minf(slot_w * 0.56, 44.0)
		var base_y: float = pad_top + plot_h

		for idx: int in _bars.size():
			var b: Dictionary = _bars[idx]
			var day_val: int = int(b["day"])
			var views_val: int = int(b["views"])
			var cx: float = pad_x + slot_w * (float(idx) + 0.5)

			var ratio: float = float(views_val) / float(max_views) if max_views > 0 else 0.0
			var bh: float = maxf(ratio * (plot_h - 4.0), 3.0 if views_val > 0 else 2.0)
			var bar_rect := Rect2(cx - bar_w * 0.5, base_y - bh, bar_w, bh)
			var is_latest: bool = idx == _bars.size() - 1
			var col := Color(0.32, 0.30, 0.28, 0.55)
			if views_val > 0:
				col = Color(1.0, 0.78, 0.36, 0.96) if is_latest else Color(0.92, 0.56, 0.38, 0.88)
			draw_rect(bar_rect, col, true)

			if views_val > 0 and font != null:
				var v_txt: String = _format_compact(views_val)
				draw_string(
					font,
					Vector2(cx - slot_w * 0.45, base_y - bh - 5.0),
					v_txt,
					HORIZONTAL_ALIGNMENT_CENTER,
					slot_w * 0.90,
					10,
					Color(0.98, 0.94, 0.84)
				)

			if font != null:
				var d_txt: String = ("D%d" % day_val) if day_val > 0 else "-"
				draw_string(
					font,
					Vector2(cx - slot_w * 0.45, size.y - 6.0),
					d_txt,
					HORIZONTAL_ALIGNMENT_CENTER,
					slot_w * 0.90,
					10,
					Color(0.84, 0.82, 0.76) if is_latest else Color(0.64, 0.62, 0.58)
				)

	func _format_compact(v: int) -> String:
		if v >= 1000:
			return "%.1fk" % (float(v) / 1000.0)
		return str(v)
