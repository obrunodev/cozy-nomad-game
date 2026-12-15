class_name SocialDialogueUI
extends CanvasLayer
## Painel leve de diálogo contextual dos campistas visitantes, entrega de mini-pedidos e interação com o Pipoca.

signal deliver_request_pressed(visitor_id: StringName)
signal pet_cuddle_pressed()
signal pet_treat_pressed()
signal pet_rest_pressed()

var _player: PlayerController = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _body_box: VBoxContainer = null
var _mode: StringName = &""
var _active_visitor_id: StringName = &""


func _ready() -> void:
	layer = 22
	_build_ui()


func _exit_tree() -> void:
	if is_open() and _player != null and is_instance_valid(_player):
		_player.set_ui_menu_open(&"social", false)


func setup(player: PlayerController) -> void:
	_player = player


func _unhandled_input(event: InputEvent) -> void:
	if _panel != null and _panel.visible and event.is_action_pressed(&"cancel"):
		close_menu()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _panel != null and _panel.visible


func open_visitor_dialogue(payload: Dictionary) -> void:
	_mode = &"visitor"
	_active_visitor_id = payload.get("visitor_id", &"") as StringName
	var v_name: String = String(payload.get("name", "Visitante"))
	var v_role: String = String(payload.get("role", "Campista"))
	var lot_lbl: String = String(payload.get("lot_label", ""))
	var sub: String = "%s · %s" % [v_role, lot_lbl] if not lot_lbl.is_empty() else v_role
	_prepare_panel(v_name, sub)

	var raw_lines: Variant = payload.get("lines", [])
	if raw_lines is Array:
		for line_var: Variant in (raw_lines as Array):
			_add_line(String(line_var), Color(0.95, 0.93, 0.88))

	if bool(payload.get("has_request", false)):
		if bool(payload.get("request_fulfilled", false)):
			_add_line("✔ Mini-pedido de hoje concluído! Valeu pela força!", Color(0.58, 0.94, 0.64))
		else:
			var req_card := PanelContainer.new()
			var rs := StyleBoxFlat.new()
			rs.bg_color = Color(0.18, 0.14, 0.09, 0.94)
			rs.border_color = Color(0.96, 0.78, 0.36, 0.65)
			rs.set_border_width_all(1)
			rs.set_corner_radius_all(8)
			rs.content_margin_left = 10.0
			rs.content_margin_right = 10.0
			rs.content_margin_top = 8.0
			rs.content_margin_bottom = 8.0
			req_card.add_theme_stylebox_override("panel", rs)
			_body_box.add_child(req_card)

			var rbox := VBoxContainer.new()
			rbox.add_theme_constant_override("separation", 6)
			req_card.add_child(rbox)

			var req_title := Label.new()
			req_title.text = "★ Pedido Espontâneo de Hoje"
			req_title.add_theme_font_size_override("font_size", 13)
			req_title.modulate = Color(1.0, 0.88, 0.46)
			rbox.add_child(req_title)

			var req_txt := Label.new()
			req_txt.text = String(payload.get("request_prompt", ""))
			req_txt.add_theme_font_size_override("font_size", 13)
			req_txt.modulate = Color(0.96, 0.94, 0.88)
			req_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rbox.add_child(req_txt)

			var qty: int = int(payload.get("request_qty", 1))
			var have: int = int(payload.get("request_have_qty", 0))
			var ilabel: String = String(payload.get("request_item_label", "Item"))
			var rmoney: int = int(payload.get("request_reward_money", 0))
			var rsubs: int = int(payload.get("request_reward_subs", 0))
			var can_del: bool = bool(payload.get("can_deliver_request", false))
			var vid: StringName = _active_visitor_id
			_add_button(
				"Entregar %dx %s (+$ %d e +%d inscritos) [%d/%d]" % [qty, ilabel, rmoney, rsubs, have, qty],
				func() -> void: deliver_request_pressed.emit(vid),
				can_del,
				rbox
			)

	_add_button("Fechar", close_menu, true)


func open_pet_menu(status: Dictionary) -> void:
	_mode = &"pet"
	_active_visitor_id = &""
	var is_following: bool = bool(status.get("is_following", false))
	var sub: String = (
		"Te acompanhando pelo camping hoje!" if is_following else "Descansando na caminha perto da Cantina"
	)
	_prepare_panel("Pipoca · Mascote do Recanto", sub)

	_add_line("Um vira-lata caramelo amigável que adora carinho e um bom petisco!", Color(0.95, 0.92, 0.85))

	var can_comfort: bool = bool(status.get("can_pet_comfort", true))
	var pet_txt: String = (
		"❤ Fazer carinho (+12 Conforto)"
		if can_comfort
		else "❤ Fazer carinho (carinho feliz! Conforto já ganho neste período)"
	)
	_add_button(pet_txt, func() -> void: pet_cuddle_pressed.emit(), true)

	if is_following:
		_add_button("Mandar descansar na Cantina", func() -> void: pet_rest_pressed.emit(), true)
	else:
		var treat_label: String = String(status.get("treat_label", ""))
		if not treat_label.is_empty():
			_add_button(
				"🦴 Dar petisco (%s) — Seguir pelo dia!" % treat_label,
				func() -> void: pet_treat_pressed.emit(),
				true
			)
		else:
			_add_button(
				"🦴 Dar petisco (compre Petisco $ 12 na Cantina ou pesque peixe comum)",
				Callable(),
				false
			)

	_add_button("Fechar", close_menu, true)


func close_menu() -> void:
	_mode = &""
	if _panel != null:
		_panel.visible = false
	if _player != null:
		_player.set_ui_menu_open(&"social", false)


func _prepare_panel(title: String, subtitle: String) -> void:
	_title_label.text = title
	_subtitle_label.text = subtitle
	for ch: Node in _body_box.get_children():
		ch.queue_free()
	_panel.visible = true
	if _player != null:
		_player.set_ui_menu_open(&"social", true)
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _add_line(text: String, color: Color) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.modulate = color
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(lbl)


func _add_button(text: String, cb: Callable, enabled: bool, parent_box: VBoxContainer = null) -> void:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(400.0, 34.0)
	if cb.is_valid():
		b.pressed.connect(cb)
	(parent_box if parent_box != null else _body_box).add_child(b)


func _build_ui() -> void:
	var root := Control.new()
	root.name = "SocialUIRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(510.0, 0.0)
	_panel.visible = false

	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.11, 0.10, 0.09, 0.92)
	s.border_color = Color(0.88, 0.76, 0.52, 0.52)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.content_margin_left = 18.0
	s.content_margin_right = 18.0
	s.content_margin_top = 14.0
	s.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override("panel", s)
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 19)
	_title_label.modulate = Color(0.99, 0.90, 0.70)
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.modulate = Color(0.82, 0.80, 0.76)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	_body_box = VBoxContainer.new()
	_body_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_body_box)
