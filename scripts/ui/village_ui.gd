class_name VillageUI
extends CanvasLayer
## Menus de apresentação do vilarejo (Mercearia, Mural de Bicos, Posto e Oficina do 1º Carro).

var _village: VillageManager = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _refuel_callback: Callable = Callable()

var _panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _list_box: VBoxContainer = null


func _ready() -> void:
	_build_ui()


func setup(
	village_mgr: VillageManager,
	player: PlayerController,
	hud: GameHUD,
	refuel_cb: Callable = Callable()
) -> void:
	_village = village_mgr
	_player = player
	_hud = hud
	_refuel_callback = refuel_cb
	_village.open_station_ui.connect(_on_open_station_ui)
	_village.status_message.connect(_on_status_message)


func _unhandled_input(event: InputEvent) -> void:
	if _panel != null and _panel.visible and event.is_action_pressed(&"cancel"):
		close_menu()
		get_viewport().set_input_as_handled()


func open_market() -> void:
	_show("Recepção & Cantina do Camping", "Saldo: $ %d · Mochila: %d/%d" % [
		_player.needs.money, _player.inventory.total_units(), _player.inventory.max_units
	])
	for item: ItemData in _village.shop.catalog:
		var have: int = _player.inventory.get_count(item.item_id)
		var is_igloo: bool = item.item_id == &"tent_igloo"
		var can: bool = (
			_player.needs.money >= item.price
			and (have == 0 if is_igloo else _player.inventory.free_units() >= 1)
		)
		var iid: StringName = item.item_id
		var suffix: String = " (Já adquirida)" if (is_igloo and have > 0) else " (na mochila: %d)" % have
		_add_button("%s — $ %d%s" % [item.display_name, item.price, suffix], func() -> void:
			_village.buy_shop_item(iid)
			open_market()
		, can)
	_add_button("Fechar", close_menu, true)


func open_job_board() -> void:
	var active_txt: String = (
		"Ativo: %s (%s)" % [_village.job_board.active_job.title, _village.job_board.active_job.target_label]
		if _village.job_board.active_job != null
		else "Escolha um bico local para ganhar dinheiro no camping"
	)
	_show("Mural do Camping", active_txt)
	var tier: int = _village.get_max_vehicle_tier()
	for job: JobData in _village.job_board.jobs:
		var locked: bool = tier < job.min_vehicle_tier
		var can: bool = _village.job_board.can_accept(job, tier)
		var tag: String = " [Requer 1º Carro]" if locked else ""
		var jid: StringName = job.job_id
		_add_button("%s — +$ %d%s" % [job.title, job.reward_money, tag], func() -> void:
			_village.accept_job(jid)
			close_menu()
		, can)
	if _village.job_board.active_job != null:
		_add_button("Cancelar bico atual", func() -> void:
			_village.job_board.cancel_active_job()
			open_job_board()
		, true)
	_add_button("Fechar", close_menu, true)


func open_car_dealer() -> void:
	if _village.old_car_owned:
		_show("Oficina do Zé", "Você já adquiriu o 1º Carro Velho! Aproveite a estrada e os bicos Tier 1.")
		_add_button("Fechar", close_menu, true)
		return
	var can_buy: bool = _player.needs.money >= VillageManager.OLD_CAR_PRICE
	_show(
		"Oficina do Zé — 1º Carro Velho",
		"Porta-malas 24 unid., dormir ouvindo chuva na lataria e bicos Tier 1. Seu saldo: $ %d" % _player.needs.money
	)
	_add_button("Comprar 1º Carro Velho ($ %d)" % VillageManager.OLD_CAR_PRICE, func() -> void:
		if _village.try_buy_old_car():
			close_menu()
	, can_buy)
	_add_button("Voltar", close_menu, true)


func open_fuel_pump() -> void:
	if not _village.old_car_owned:
		_show("Posto Pinhal", "Sua bicicleta não usa combustível! Volte aqui quando comprar o 1º Carro Velho.")
		_add_button("Fechar", close_menu, true)
		return
	_show("Posto Pinhal", "Combustível: $ 2 por litro · Saldo: $ %d" % _player.needs.money)
	_add_button("Encher tanque do carro", func() -> void:
		if _refuel_callback.is_valid():
			_refuel_callback.call()
		close_menu()
	, true)
	_add_button("Fechar", close_menu, true)


func close_menu() -> void:
	if _panel != null:
		_panel.visible = false
	if _player != null:
		_player.set_ui_menu_open(&"village", false)


func _on_open_station_ui(station_id: StringName) -> void:
	match station_id:
		&"shop":
			open_market()
		&"job_board":
			open_job_board()
		&"car_dealer":
			open_car_dealer()
		&"fuel_pump":
			open_fuel_pump()


func _on_status_message(text: String) -> void:
	if _hud != null:
		_hud.show_toast(text, 3.5)


func _show(title: String, subtitle: String) -> void:
	_title_label.text = title
	_subtitle_label.text = subtitle
	for child: Node in _list_box.get_children():
		child.queue_free()
	_panel.visible = true
	if _player != null:
		_player.set_ui_menu_open(&"village", true)
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _add_button(text: String, cb: Callable, enabled: bool) -> void:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(380.0, 34.0)
	b.pressed.connect(cb)
	_list_box.add_child(b)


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
	_panel.offset_left = -220.0
	_panel.offset_right = 220.0
	_panel.offset_top = -175.0
	_panel.offset_bottom = 175.0
	_panel.visible = false
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.11, 0.10, 0.09, 0.90)
	s.border_color = Color(0.86, 0.74, 0.52, 0.45)
	s.set_border_width_all(1)
	s.set_corner_radius_all(10)
	s.content_margin_left = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", s)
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

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_list_box)
