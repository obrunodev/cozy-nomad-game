class_name CampUI
extends CanvasLayer
## Menus leves de apresentação para Acampamento ([B]), Receitas do Fogareiro e Abrigo na Barraca.

var _camp: CampManager = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _shop_ref: ShopSystem = ShopSystem.new()

var _panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _buttons_box: VBoxContainer = null
var _placement_banner: PanelContainer = null
var _placement_label: Label = null
var _ritual_ui: CookingRitualUI = null
var _mode: StringName = &"none"
var _ritual_return_mode: StringName = &"none"


func _ready() -> void:
	_build_ui()


func setup(camp_manager: CampManager, player: PlayerController, hud: GameHUD) -> void:
	_camp = camp_manager
	_player = player
	_hud = hud
	_camp.tent_menu_requested.connect(_on_tent_menu_requested)
	_camp.stove_menu_requested.connect(_on_stove_menu_requested)
	_camp.tripod_menu_requested.connect(_on_tripod_menu_requested)
	_camp.camp_status_message.connect(_on_status_message)


func bind_village_manager(village_mgr: VillageManager) -> void:
	if village_mgr != null and not village_mgr.open_station_ui.is_connected(_on_village_station_ui):
		village_mgr.open_station_ui.connect(_on_village_station_ui)


func get_ritual_ui() -> CookingRitualUI:
	return _ritual_ui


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
	if _ritual_ui != null and _ritual_ui.is_active():
		return
	if _camp.is_tripod_recording() and event.is_action_pressed(&"cancel"):
		_camp.cancel_tripod_recording()
		get_viewport().set_input_as_handled()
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

	for pid: StringName in CampPropCatalog.all_ids():
		var prop_id: StringName = pid
		var dname: String = CampPropCatalog.get_display_name(prop_id)
		if _camp.has_placed_extra_prop(prop_id):
			_add_button("Recolher %s" % dname, func() -> void:
				_camp.pack_extra_prop(prop_id)
				close_menu()
			, true)
		elif _player.inventory.has_item(prop_id):
			_add_button("Montar %s" % dname, func() -> void:
				close_menu()
				_camp.start_placing(prop_id)
			, true)

	for snack: ItemData in _shop_ref.get_edible_snacks():
		var cnt: int = _player.inventory.get_count(snack.item_id)
		if cnt > 0:
			var sid: StringName = snack.item_id
			var sname: String = snack.display_name
			_add_button("Comer %s (+%.0f fome, +%.0f conf.) [%d]" % [
				sname, snack.hunger_restore, snack.comfort_restore, cnt
			], func() -> void:
				if _shop_ref.eat_snack(sid, _player.inventory, _player.needs):
					UIAudioBank.play_ui(self, UIAudioBank.get_eat_snack_stream(), -5.5)
					if _hud != null:
						_hud.show_toast("Você comeu %s!" % sname, 2.4)
				open_camp_kit_menu()
			, true)

	_add_button("Fechar", close_menu, true)
	_set_cursor_for_menu(true)


func open_cooking_menu() -> void:
	_mode = &"cooking"
	_show_panel("Fogareiro de Acampamento", "Escolha a receita para iniciar o preparo na panela (~3,5 s)")
	_clear_buttons()

	for r: RecipeData in _camp.cooking.get_recipes_for_station(&"stove"):
		var can: bool = _camp.cooking.can_cook(r, _player.inventory)
		var txt: String = _format_recipe_button_label(r)
		var recipe_ref: RecipeData = r
		_add_button(txt, func() -> void:
			_start_cooking_ritual(recipe_ref, &"cooking")
		, can)

	_add_button("Recolher Fogareiro", func() -> void:
		_camp.pack_stove()
		close_menu()
	, true)
	_add_button("Fechar", close_menu, true)
	_set_cursor_for_menu(true)


func open_communal_firepit_menu() -> void:
	_mode = &"firepit"
	_show_panel("Fogueira Coletiva", "Asse marshmallow na brasa ou alimente a chama com lenha seca")
	_clear_buttons()

	for r: RecipeData in _camp.cooking.get_recipes_for_station(&"firepit"):
		var can: bool = _camp.cooking.can_cook(r, _player.inventory)
		var txt: String = _format_recipe_button_label(r)
		var recipe_ref: RecipeData = r
		_add_button(txt, func() -> void:
			_start_cooking_ritual(recipe_ref, &"firepit")
		, can)

	var wood_cnt: int = _player.inventory.get_count(&"firewood")
	_add_button("Alimentar fogueira com Lenha (+18 conf.) [%d/1]" % wood_cnt, func() -> void:
		_camp.add_firewood_to_communal_firepit()
		open_communal_firepit_menu()
	, wood_cnt >= 1)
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


func open_tripod_menu(tripod: CampTripod) -> void:
	if tripod == null or not is_instance_valid(tripod):
		return
	_mode = &"tripod"
	_show_panel("Tripé de Celular", "Aponte a cena e escolha o modo de gravação ([Esc] cancela)")
	_clear_buttons()
	_add_button("● Gravar Vlog 3ª Pessoa (8 s · +28 pts)", func() -> void:
		close_menu()
		_camp.start_tripod_vlog(tripod)
	, not _camp.is_tripod_recording())
	_add_button("⏱ Gravar Time-Lapse (+1,5 h · +30 pts)", func() -> void:
		close_menu()
		_camp.start_tripod_timelapse(tripod)
	, not _camp.is_tripod_recording())
	_add_button("Recolher Tripé", func() -> void:
		_camp.pack_extra_prop(&"camera_tripod")
		close_menu()
	, true)
	_add_button("Fechar", close_menu, true)
	_set_cursor_for_menu(true)


func close_menu() -> void:
	_mode = &"none"
	if _ritual_ui != null and _ritual_ui.is_active():
		_ritual_ui.cancel_ritual()
	if _panel != null:
		if _panel.visible:
			UIAudioBank.play_ui(self, UIAudioBank.get_menu_close_stream(), -8.0)
		_panel.visible = false
	_set_cursor_for_menu(false)


func _start_cooking_ritual(recipe: RecipeData, return_mode: StringName) -> void:
	if _ritual_ui == null or recipe == null:
		return
	_ritual_return_mode = return_mode
	_mode = &"ritual"
	if _panel != null:
		_panel.visible = false
	_set_cursor_for_menu(true)
	_ritual_ui.start_ritual(recipe, _camp, Callable(self, "_on_ritual_closed"))


func _on_ritual_closed() -> void:
	if _mode == &"ritual":
		_mode = &"none"
	_set_cursor_for_menu(false)


func _format_recipe_button_label(r: RecipeData) -> String:
	var have1: int = (
		_camp.cooking.count_group_items(r, _player.inventory)
		if not r.ingredient_group.is_empty()
		else _player.inventory.get_count(r.ingredient_id)
	)
	var ing_str: String = "[%d/%d]" % [have1, r.ingredient_qty]
	if not r.extra_ingredient_id.is_empty() and r.extra_ingredient_qty > 0:
		var have2: int = _player.inventory.get_count(r.extra_ingredient_id)
		ing_str = "[%d/%d + %d/%d]" % [have1, r.ingredient_qty, have2, r.extra_ingredient_qty]
	var stats: PackedStringArray = PackedStringArray()
	if r.hunger_restore > 0.0:
		stats.append("+%.0f fome" % r.hunger_restore)
	if r.comfort_restore > 0.0:
		stats.append("+%.0f conf." % r.comfort_restore)
	if r.energy_restore > 10.0:
		stats.append("+%.0f ener." % r.energy_restore)
	return "%s (%s) %s" % [r.display_name, ", ".join(stats), ing_str]


func _on_village_station_ui(station_id: StringName) -> void:
	if station_id == &"communal_firepit":
		open_communal_firepit_menu()


func _on_tent_menu_requested(_tent: CampTent) -> void:
	open_shelter_menu()


func _on_stove_menu_requested(_stove: CampStove) -> void:
	open_cooking_menu()


func _on_tripod_menu_requested(tripod: CampTripod) -> void:
	open_tripod_menu(tripod)


func _on_status_message(text: String) -> void:
	if _hud != null:
		_hud.show_toast(text, 3.0)


func _set_cursor_for_menu(menu_open: bool) -> void:
	if _player != null:
		_player.set_ui_menu_open(&"camp", menu_open)
	elif menu_open and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_panel(title: String, subtitle: String) -> void:
	if not _panel.visible:
		UIAudioBank.play_ui(self, UIAudioBank.get_menu_open_stream(), -8.0)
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
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.offset_left = 0.0
	_panel.offset_right = 0.0
	_panel.offset_top = 0.0
	_panel.offset_bottom = 0.0
	_panel.custom_minimum_size = Vector2(456.0, 0.0)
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

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(420.0, 290.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_buttons_box = VBoxContainer.new()
	_buttons_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_buttons_box)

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

	_ritual_ui = CookingRitualUI.new()
	root.add_child(_ritual_ui)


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
