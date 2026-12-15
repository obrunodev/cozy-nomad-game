class_name FishingHUD
extends CanvasLayer
## HUD modular e acolhedora da pesca: status na margem, barra de tensão/progresso na puxada
## e cartão toast de captura (mantendo GameHUD enxuta).

const CATCH_CARD_DURATION: float = 3.8

var _status_panel: PanelContainer = null
var _header_lbl: Label = null
var _tension_box: VBoxContainer = null
var _tension_track: Control = null
var _sweet_rect: ColorRect = null
var _tension_cursor: ColorRect = null
var _progress_bar: ProgressBar = null
var _controls_lbl: Label = null

var _catch_card: PanelContainer = null
var _catch_title_lbl: Label = null
var _catch_detail_lbl: Label = null
var _catch_badge_lbl: Label = null
var _catch_timer: float = 0.0


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if _catch_timer > 0.0:
		_catch_timer -= delta
		if _catch_timer <= 0.0 and _catch_card != null:
			_catch_card.visible = false


func update_fishing_state(
	active: bool, spot_name: String, phase_key: StringName, snapshot: Dictionary = {}
) -> void:
	if _status_panel == null:
		return
	_status_panel.visible = active
	if not active:
		return

	var is_reeling: bool = phase_key == &"reeling"
	_tension_box.visible = is_reeling

	var place_txt: String = spot_name if not spot_name.is_empty() else "Margem do Riacho"
	match phase_key:
		&"casting":
			_header_lbl.text = "🎣 %s · Arremessando a boia..." % place_txt
			_header_lbl.modulate = Color(0.98, 0.92, 0.72)
			_controls_lbl.text = "[Esc / E] Recolher vara · [V] Câmera"
		&"waiting":
			_header_lbl.text = "🎣 %s · Aguardando mordida..." % place_txt
			_header_lbl.modulate = Color(0.86, 0.94, 0.98)
			_controls_lbl.text = "[E / Esc] Cancelar · [V] Câmera · [Tab] Gravar Vlog"
		&"reeling":
			var in_sweet: bool = bool(snapshot.get("in_sweet_zone", true))
			var tension: float = clampf(float(snapshot.get("tension", 0.35)), 0.0, 1.0)
			var progress: float = clampf(float(snapshot.get("progress", 0.0)), 0.0, 1.0)
			if tension > FishingSystem.TENSION_SAFE_MAX:
				_header_lbl.text = "🐟 Linha tensa! Solte um pouco [Espaço / Clique]"
				_header_lbl.modulate = Color(1.0, 0.74, 0.42)
			elif in_sweet:
				_header_lbl.text = "🐟 Fisgou! Puxe com calma [Espaço / Clique]"
				_header_lbl.modulate = Color(0.62, 0.96, 0.72)
			else:
				_header_lbl.text = "🐟 Segure [Espaço / Clique] para puxar!"
				_header_lbl.modulate = Color(0.98, 0.92, 0.64)
			_tension_cursor.anchor_left = tension
			_tension_cursor.anchor_right = tension
			_tension_cursor.color = (
				Color(1.0, 0.64, 0.34)
				if tension > FishingSystem.TENSION_SAFE_MAX
				else Color(0.98, 0.98, 0.94)
			)
			_progress_bar.value = progress * 100.0
			_controls_lbl.text = "[Espaço / Botão Esq.] Puxar na faixa verde · [Esc] Sair"
		_:
			_header_lbl.text = "🎣 %s · Vara pronta" % place_txt
			_header_lbl.modulate = Color(0.96, 0.92, 0.80)
			_controls_lbl.text = "[E / Espaço] Arremessar de novo · [V] Câmera · [Tab] VibeTube · [Esc] Sair"


func show_catch_card(catch_info: Dictionary, is_new_species: bool, catch_and_release: bool) -> void:
	if _catch_card == null:
		return
	var fname: String = String(catch_info.get("display_name", "Peixe"))
	var rarity_lbl: String = String(catch_info.get("rarity_label", "Comum"))
	var size_cm: float = float(catch_info.get("size_cm", 15.0))
	var sell_p: int = int(catch_info.get("sell_price", 14))
	var is_rare: bool = bool(catch_info.get("is_rare", false))

	_catch_title_lbl.text = "🐟 %s (%s)" % [fname, rarity_lbl]
	_catch_title_lbl.modulate = Color(1.0, 0.88, 0.42) if is_rare else Color(0.76, 0.96, 0.88)

	if catch_and_release:
		_catch_detail_lbl.text = "Tamanho: %.1f cm · Solto de volta na água!" % size_cm
	else:
		_catch_detail_lbl.text = "Tamanho: %.1f cm · Valor na Cantina: $ %d" % [size_cm, sell_p]

	var badges: PackedStringArray = PackedStringArray()
	if is_new_species:
		badges.append("★ Nova Espécie no Diário!")
	if catch_and_release:
		badges.append("🌿 Mochila cheia — Pesque & Solte (+8 Conforto)")
	_catch_badge_lbl.visible = not badges.is_empty()
	_catch_badge_lbl.text = " · ".join(badges)
	_catch_badge_lbl.modulate = Color(1.0, 0.90, 0.48) if is_new_species else Color(0.68, 0.94, 0.72)

	_catch_card.visible = true
	_catch_timer = CATCH_CARD_DURATION


func hide_catch_card() -> void:
	_catch_timer = 0.0
	if _catch_card != null:
		_catch_card.visible = false


func is_reel_bar_visible() -> bool:
	return _status_panel != null and _status_panel.visible and _tension_box != null and _tension_box.visible


func is_catch_card_visible() -> bool:
	return _catch_card != null and _catch_card.visible


func _build_ui() -> void:
	var root := Control.new()
	root.name = "FishingHUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Ancoragem em VBoxContainer com ALIGNMENT_END garante altura automática sem sobreposição
	var bottom_holder := VBoxContainer.new()
	bottom_holder.anchor_left = 0.5
	bottom_holder.anchor_right = 0.5
	bottom_holder.anchor_top = 1.0
	bottom_holder.anchor_bottom = 1.0
	bottom_holder.offset_left = -245.0
	bottom_holder.offset_right = 245.0
	bottom_holder.offset_top = -230.0
	bottom_holder.offset_bottom = -46.0
	bottom_holder.alignment = BoxContainer.ALIGNMENT_END
	bottom_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_holder)

	_status_panel = PanelContainer.new()
	_status_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	_status_panel.visible = false
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.42, 0.78, 0.86, 0.65)))
	bottom_holder.add_child(_status_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_status_panel.add_child(vbox)

	_header_lbl = Label.new()
	_header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_lbl.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_header_lbl)

	_tension_box = VBoxContainer.new()
	_tension_box.add_theme_constant_override("separation", 5)
	_tension_box.visible = false
	vbox.add_child(_tension_box)

	_tension_track = Control.new()
	_tension_track.custom_minimum_size = Vector2(400.0, 18.0)
	_tension_box.add_child(_tension_track)

	var track_bg := ColorRect.new()
	track_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_bg.color = Color(0.22, 0.16, 0.16, 0.94)
	_tension_track.add_child(track_bg)

	var safe_rect := ColorRect.new()
	safe_rect.anchor_left = FishingSystem.TENSION_SAFE_MIN
	safe_rect.anchor_right = FishingSystem.TENSION_SAFE_MAX
	safe_rect.anchor_top = 0.0
	safe_rect.anchor_bottom = 1.0
	safe_rect.color = Color(0.24, 0.56, 0.44, 0.80)
	_tension_track.add_child(safe_rect)

	_sweet_rect = ColorRect.new()
	_sweet_rect.anchor_left = FishingSystem.TENSION_SWEET_MIN
	_sweet_rect.anchor_right = FishingSystem.TENSION_SWEET_MAX
	_sweet_rect.anchor_top = 0.0
	_sweet_rect.anchor_bottom = 1.0
	_sweet_rect.color = Color(0.38, 0.84, 0.54, 0.85)
	_tension_track.add_child(_sweet_rect)

	_tension_cursor = ColorRect.new()
	_tension_cursor.anchor_left = 0.34
	_tension_cursor.anchor_right = 0.34
	_tension_cursor.anchor_top = 0.0
	_tension_cursor.anchor_bottom = 1.0
	_tension_cursor.offset_left = -4.0
	_tension_cursor.offset_right = 4.0
	_tension_cursor.offset_top = -3.0
	_tension_cursor.offset_bottom = 3.0
	_tension_cursor.color = Color(0.98, 0.98, 0.94)
	_tension_track.add_child(_tension_cursor)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(400.0, 10.0)
	var p_bg := StyleBoxFlat.new()
	p_bg.bg_color = Color(0.15, 0.17, 0.20, 0.95)
	p_bg.set_corner_radius_all(4)
	var p_fg := StyleBoxFlat.new()
	p_fg.bg_color = Color(0.36, 0.78, 0.94, 1.0)
	p_fg.set_corner_radius_all(4)
	_progress_bar.add_theme_stylebox_override("background", p_bg)
	_progress_bar.add_theme_stylebox_override("fill", p_fg)
	_tension_box.add_child(_progress_bar)

	_controls_lbl = Label.new()
	_controls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_lbl.add_theme_font_size_override("font_size", 12)
	_controls_lbl.modulate = Color(0.84, 0.86, 0.86)
	vbox.add_child(_controls_lbl)

	# Cartão superior central de captura
	_catch_card = PanelContainer.new()
	_catch_card.anchor_left = 0.5
	_catch_card.anchor_right = 0.5
	_catch_card.offset_left = -220.0
	_catch_card.offset_right = 220.0
	_catch_card.offset_top = 64.0
	_catch_card.offset_bottom = 148.0
	_catch_card.visible = false
	_catch_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catch_card.add_theme_stylebox_override("panel", _panel_style(Color(0.96, 0.80, 0.38, 0.80)))
	root.add_child(_catch_card)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 3)
	_catch_card.add_child(c_vbox)

	_catch_title_lbl = Label.new()
	_catch_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_catch_title_lbl.add_theme_font_size_override("font_size", 16)
	c_vbox.add_child(_catch_title_lbl)

	_catch_detail_lbl = Label.new()
	_catch_detail_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_catch_detail_lbl.add_theme_font_size_override("font_size", 13)
	_catch_detail_lbl.modulate = Color(0.92, 0.92, 0.88)
	c_vbox.add_child(_catch_detail_lbl)

	_catch_badge_lbl = Label.new()
	_catch_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_catch_badge_lbl.add_theme_font_size_override("font_size", 12)
	c_vbox.add_child(_catch_badge_lbl)


func _panel_style(border_col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.09, 0.10, 0.11, 0.90)
	s.border_color = border_col
	s.set_border_width_all(2)
	s.set_corner_radius_all(12)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 9.0
	s.content_margin_bottom = 9.0
	return s
