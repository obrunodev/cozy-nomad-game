class_name CampUI
extends CanvasLayer
## Menus leves de apresentação para Acampamento ([B]), Receitas do Fogareiro e Abrigo na Barraca.

var _camp: CampManager = null
var _player: PlayerController = null
var _hud: GameHUD = null

var _panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _buttons_box: VBoxContainer = null
var _placement_banner: PanelContainer = null
var _placement_label: Label = null
var _mode: StringName = &"none"


func _ready() -> void:
	_build_ui()


func setup(camp_manager: CampManager, player: PlayerController, hud: GameHUD) -> void:
	_camp = camp_manager
	_player = player
	_hud = hud
	_camp.tent_menu_requested.connect(_on_tent_menu_requested)
	_camp.stove_menu_requested.connect(_on_stove_menu_requested)
	_camp.camp_status_message.connect(_on_status_message)


func _process(delta: float) -> void:
	if _camp == null or _placement_banner == null:
		return
	var placing: bool = not _camp.placing_kind.is_empty()
	_placement_banner.visible = placing
	if placing:
		if _player != null and not _player.has_open_ui_menu():
			var rot_axis: float = Input.get_axis(&"rotate_right", &"rotate_left")
			if absf(rot_axis) > 0.05:
				_camp.rotate_placement(rot_axis * deg_to_rad(95.0) * delta)
		if _camp.last_validation != null:
			var ok: bool = _camp.last_validation.valid
			_placement_label.text = "[E] Confirmar · [Scroll / Q-R] Girar · [Esc] Cancelar — %s" % _camp.last_validation.reason
			_placement_label.modulate = Color(0.62, 0.96, 0.68) if ok else Color(1.0, 0.56, 0.52)


func _unhandled_input(event: InputEvent) -> void:
	if _camp == null or _player == null:
		return
	if not _camp.placing_kind.is_empty() and not _player.has_open_ui_menu():
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_camp.rotate_placement(deg_to_rad(15.0))
				get_viewport().set_input_as_handled()
				return
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_camp.rotate_placement(deg_to_rad(-15.0))
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed(&"rotate_left") or event.is_action_pressed(&"rotate_right"):
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"interact"):
			_camp.confirm_placing()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"cancel"):
			_camp.cancel_placing()
			get_viewport().set_input_as_handled()
		return

	if _player.current_state == PlayerController.PlayerState.CAMP_SHELTER and _mode == &"none" and not _player.has_open_ui_menu():
		if event.is_action_pressed(&"interact"):
			open_shelter_menu()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(&"camp_menu"):
		if _mode == &"camp_kit":
			close_menu()
			get_viewport().set_input_as_handled()
		elif _player.current_state == PlayerController.PlayerState.ON_FOOT and not _player.has_open_ui_menu():
			open_camp_kit_menu()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"cancel") and _mode != &"none":
		close_menu()
		get_viewport().set_input_as_handled()


func open_camp_kit_menu() -> void:
	_mode = &"camp_kit"
	_show_panel("Acampamento", "Escolha o equipamento da mochila")
	_clear_buttons()

	if _camp.active_tent == null:
		var tent_label: String = "Montar Barraca Iglu" if _camp.get_best_tent_tier() >= 1 else "Montar Barraca Simples"
		_add_button(tent_label, func() -> void:
			close_menu()
			_camp.start_placing(&"tent")
		, _camp.has_any_tent_in_inventory())
	else:
		_add_button("Recolher Barraca", func() -> void:
			_camp.pack_tent()
			close_menu()
		, true)

	if _camp.active_stove == null:
		_add_button("Montar Fogareiro / Fogueira", func() -> void:
			close_menu()
			_camp.start_placing(&"camp_stove")
		, _player.inventory.has_item(&"camp_stove"))
	else:
		_add_button("Recolher Fogareiro", func() -> void:
			_camp.pack_stove()
			close_menu()
		, true)

	_add_button("Fechar", close_menu, true)
	_set_cursor_for_menu(true)


func open_cooking_menu() -> void:
	_mode = &"cooking"
	_show_panel("Fogareiro de Acampamento", "Prepare uma refeição quente para recuperar fome e conforto")
	_clear_buttons()

	for r: RecipeData in _camp.cooking.recipes:
		var have: int = _player.inventory.get_count(r.ingredient_id)
		var can: bool = _camp.cooking.can_cook(r, _player.inventory)
		var txt: String = "%s (+%.0f fome, +%.0f conf.) [%d/%d]" % [
			r.display_name, r.hunger_restore, r.comfort_restore, have, r.ingredient_qty
		]
		var rid: StringName = r.recipe_id
		_add_button(txt, func() -> void:
			_camp.cook_recipe(rid)
			open_cooking_menu()
		, can)

	_add_button("Recolher Fogareiro", func() -> void:
		_camp.pack_stove()
		close_menu()
	, true)
	_add_button("Fechar", close_menu, true)
	_set_cursor_for_menu(true)


func open_shelter_menu() -> void:
	_mode = &"shelter"
	var is_tent: bool = _camp.current_shelter is CampTent
	var shelter_q: float = 1.2
	var title: String = "Descansando no Carro"
	if is_tent:
		var t: CampTent = _camp.current_shelter as CampTent
		shelter_q = t.get_shelter_quality()
		title = "Barraca Iglu Conforto" if t.tent_tier >= 1 else "Dentro da Barraca Simples"
	_show_panel(title, "Som externo abafado · abrigo seguro na mata")
	_clear_buttons()

	_add_button("Ficar ouvindo a noite", func() -> void:
		_camp.set_listening_to_night(true)
		close_menu()
	, true)
	_add_button("Dormir até amanhecer (06:30)", func() -> void:
		_camp.sleep_until_morning(shelter_q)
		_camp.exit_shelter()
		close_menu()
	, true)
	_add_button("Sair do abrigo", func() -> void:
		_camp.exit_shelter()
		close_menu()
	, true)
	if is_tent:
		_add_button("Recolher barraca", func() -> void:
			_camp.pack_tent()
			close_menu()
		, true)
	_set_cursor_for_menu(true)


func close_menu() -> void:
	_mode = &"none"
	if _panel != null:
		_panel.visible = false
	_set_cursor_for_menu(false)


func _on_tent_menu_requested(_tent: CampTent) -> void:
	open_shelter_menu()


func _on_stove_menu_requested(_stove: CampStove) -> void:
	open_cooking_menu()


func _on_status_message(text: String) -> void:
	if _hud != null:
		_hud.show_toast(text, 3.0)


func _set_cursor_for_menu(menu_open: bool) -> void:
	if _player != null:
		_player.set_ui_menu_open(&"camp", menu_open)
	elif menu_open and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_panel(title: String, subtitle: String) -> void:
	_title_label.text = title
	_subtitle_label.text = subtitle
	_panel.visible = true


func _clear_buttons() -> void:
	for child: Node in _buttons_box.get_children():
		child.queue_free()


func _add_button(label: String, callback: Callable, enabled: bool) -> void:
	var btn := Button.new()
	btn.text = label
	btn.disabled = not enabled
	btn.custom_minimum_size = Vector2(320.0, 36.0)
	btn.pressed.connect(callback)
	_buttons_box.add_child(btn)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -190.0
	_panel.offset_right = 190.0
	_panel.offset_top = -140.0
	_panel.offset_bottom = 140.0
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.modulate = Color(0.98, 0.90, 0.72)
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.modulate = Color(0.84, 0.82, 0.78)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	_buttons_box = VBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_buttons_box)

	_placement_banner = PanelContainer.new()
	_placement_banner.anchor_left = 0.5
	_placement_banner.anchor_right = 0.5
	_placement_banner.anchor_top = 1.0
	_placement_banner.anchor_bottom = 1.0
	_placement_banner.offset_left = -350.0
	_placement_banner.offset_right = 350.0
	_placement_banner.offset_top = -104.0
	_placement_banner.offset_bottom = -64.0
	_placement_banner.visible = false
	_placement_banner.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_placement_banner)

	_placement_label = Label.new()
	_placement_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placement_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_placement_label.add_theme_font_size_override("font_size", 14)
	_placement_banner.add_child(_placement_label)


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.11, 0.10, 0.09, 0.88)
	s.border_color = Color(0.86, 0.74, 0.52, 0.45)
	s.set_border_width_all(1)
	s.set_corner_radius_all(10)
	s.content_margin_left = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 12.0
	return s
