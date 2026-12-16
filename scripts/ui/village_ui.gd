class_name VillageUI
extends CanvasLayer
## Menus de apresentação do vilarejo (Mercearia, Mural de Bicos, Posto e Oficina do 1º Carro).

var _village: VillageManager = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _refuel_callback: Callable = Callable()
var _wardrobe: WardrobeUI = null

var _panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _list_box: VBoxContainer = null
var _market_tab: StringName = &"buy"


func _ready() -> void:
	_build_ui()


func setup(
	village_mgr: VillageManager,
	player: PlayerController,
	hud: GameHUD,
	refuel_cb: Callable = Callable(),
	wardrobe_ui: WardrobeUI = null
) -> void:
	_village = village_mgr
	_player = player
	_hud = hud
	_refuel_callback = refuel_cb
	_wardrobe = wardrobe_ui
	_village.open_station_ui.connect(_on_open_station_ui)
	_village.status_message.connect(_on_status_message)


func _unhandled_input(event: InputEvent) -> void:
	if _panel != null and _panel.visible and event.is_action_pressed(&"cancel"):
		close_menu()
		get_viewport().set_input_as_handled()


func open_market(tab: StringName = &"") -> void:
	if not tab.is_empty():
		_market_tab = tab
	var day_num: int = _village.get_current_day()
	var is_fair: bool = CampingSchedule.is_cantina_market_day(day_num)
	var subtitle: String = "Saldo: $ %d · Mochila: %d/%d" % [
		_player.needs.money, _player.inventory.total_units(), _player.inventory.max_units
	]
	if is_fair and _market_tab == &"buy":
		subtitle = "★ FEIRINHA DA CANTINA (-20% hoje!)\n" + subtitle
	elif _market_tab == &"sell":
		subtitle = "Transforme cogumelos, ervas, amoras, lenha e peixes em renda extra!\n" + subtitle
	_show("Recepção & Cantina do Camping", subtitle)
	_subtitle_label.modulate = Color(1.0, 0.90, 0.48) if (is_fair and _market_tab == &"buy") else Color(0.84, 0.82, 0.78)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 6)
	_list_box.add_child(tabs_row)

	var buy_tab_btn := Button.new()
	buy_tab_btn.text = "🛒 Comprar"
	buy_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_tab_btn.modulate = Color(1.0, 0.92, 0.60) if _market_tab == &"buy" else Color(0.75, 0.75, 0.72)
	buy_tab_btn.pressed.connect(func() -> void:
		if _market_tab != &"buy":
			UIAudioBank.play_ui(self, UIAudioBank.get_tab_switch_stream(), -8.0)
		open_market(&"buy")
	)
	tabs_row.add_child(buy_tab_btn)

	var sell_tab_btn := Button.new()
	sell_tab_btn.text = "🌿 Vender Coleta"
	sell_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_tab_btn.modulate = Color(0.66, 0.96, 0.66) if _market_tab == &"sell" else Color(0.75, 0.75, 0.72)
	sell_tab_btn.pressed.connect(func() -> void:
		if _market_tab != &"sell":
			UIAudioBank.play_ui(self, UIAudioBank.get_tab_switch_stream(), -8.0)
		open_market(&"sell")
	)
	tabs_row.add_child(sell_tab_btn)

	if _market_tab == &"sell":
		for s_item: ItemData in _village.shop.get_sellable_items():
			var have_s: int = _player.inventory.get_count(s_item.item_id)
			var unit_p: int = _village.shop.get_sell_price(s_item.item_id)
			var iid_s: StringName = s_item.item_id
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			_list_box.add_child(row)

			var sell_one := Button.new()
			sell_one.text = "Vender %s — +$ %d (mochila: %d)" % [s_item.display_name, unit_p, have_s]
			sell_one.disabled = have_s < 1
			sell_one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sell_one.custom_minimum_size = Vector2(280.0, 32.0)
			sell_one.pressed.connect(func() -> void:
				_village.sell_shop_item(iid_s, 1)
				open_market(&"sell")
			)
			row.add_child(sell_one)

			if have_s >= 2:
				var sell_all := Button.new()
				sell_all.text = "Tudo (+$ %d)" % (unit_p * have_s)
				sell_all.custom_minimum_size = Vector2(100.0, 32.0)
				sell_all.pressed.connect(func() -> void:
					_village.sell_shop_item(iid_s, have_s)
					open_market(&"sell")
				)
				row.add_child(sell_all)
	else:
		for item: ItemData in _village.shop.catalog:
			var have: int = _player.inventory.get_count(item.item_id)
			var eff_price: int = _village.get_item_effective_price(item)
			var iid: StringName = item.item_id
			var is_extra_prop: bool = CampPropCatalog.is_extra_prop(iid)
			var is_unique_equip: bool = iid == &"tent_igloo" or iid == &"fishing_rod" or iid == &"bike_pannier" or is_extra_prop
			var already_owned: bool = false
			if iid == &"bike_pannier":
				already_owned = _village.bike_pannier_owned
			elif is_extra_prop:
				already_owned = _village.is_prop_owned(iid)
			elif is_unique_equip:
				already_owned = have > 0
			var needs_pack_slot: bool = iid != &"bike_pannier"
			var can: bool = (
				_player.needs.money >= eff_price
				and not already_owned
				and (_player.inventory.free_units() >= 1 if needs_pack_slot else true)
			)
			var suffix: String = " (Já adquirido)" if already_owned else (" (Upgrade 24 slots)" if iid == &"bike_pannier" else " (na mochila: %d)" % have)
			var price_txt: String = (
				"$ %d (era $ %d)" % [eff_price, item.price]
				if eff_price < item.price
				else "$ %d" % eff_price
			)
			_add_button("%s — %s%s" % [item.display_name, price_txt, suffix], func() -> void:
				_village.buy_shop_item(iid)
				open_market(&"buy")
			, can)
	if _wardrobe != null:
		_add_button("🪞 Espelho & Roupas (Guarda-Roupa)", func() -> void:
			close_menu()
			_wardrobe.open_wardrobe(&"gear")
		, true)
	_add_button("Fechar", close_menu, true)


func open_job_board() -> void:
	var active_txt: String = (
		"Ativo: %s" % _village.job_board.get_hud_status_text()
		if _village.job_board.active_job != null
		else "Escolha um bico local com ação física no camping"
	)
	var sched_banner: String = CampingSchedule.get_next_event_banner(_village.get_current_day())
	var subtitle: String = "%s\n%s" % [active_txt, sched_banner] if not sched_banner.is_empty() else active_txt
	_show("Mural do Camping", subtitle)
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
			_village.cancel_active_job()
			open_job_board()
		, true)
	_add_button("Fechar", close_menu, true)


func open_exit_gate() -> void:
	var st: Dictionary = _village.get_exit_gate_status()
	var completed: bool = bool(st.get("completed", false))
	var subtitle: String = (
		"★ Pronto para a Estrada! (Fase 2: Hub da Vila em desenvolvimento)"
		if completed
		else "Meta da Fase 1 no Recanto do Pinhal para pegar a estrada rumo ao Hub da Vila:"
	)
	_show("Portão de Saída · Estrada para a Vila", subtitle)
	_subtitle_label.modulate = Color(1.0, 0.90, 0.46) if completed else Color(0.84, 0.82, 0.78)

	var econ_ok: bool = bool(st.get("channel_or_money_ok", false))
	var spots_ok: bool = bool(st.get("spots_ok", false))
	var nights_ok: bool = bool(st.get("nights_ok", false))

	_add_info_row(
		"%s VibeTube ou Reserva: %d/%d inscritos  OU  $ %d/$ %d" % [
			"✔" if econ_ok else "○",
			int(st.get("subscribers", 0)),
			int(st.get("target_subscribers", NomadJournal.PHASE1_TARGET_SUBSCRIBERS)),
			int(st.get("money", 0)),
			int(st.get("target_money", NomadJournal.PHASE1_TARGET_MONEY)),
		],
		econ_ok
	)
	_add_info_row(
		"%s Pontos Cênicos descobertos: %d/%d" % [
			"✔" if spots_ok else "○",
			int(st.get("spots_discovered", 0)),
			int(st.get("target_spots", NomadJournal.PHASE1_TARGET_SPOTS)),
		],
		spots_ok
	)
	_add_info_row(
		"%s Noites acampado no vale: %d/%d" % [
			"✔" if nights_ok else "○",
			int(st.get("nights_slept", 0)),
			int(st.get("target_nights", NomadJournal.PHASE1_TARGET_NIGHTS)),
		],
		nights_ok
	)
	_add_info_row(
		"Selo 'Pronto para a Estrada!' desbloqueado no seu Diário!"
		if completed
		else "Dica: explore os mirantes/riacho, acampe nos lotes e publique vlogs no VibeTube.",
		completed
	)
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
		if _panel.visible:
			UIAudioBank.play_ui(self, UIAudioBank.get_menu_close_stream(), -8.0)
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
		&"exit_gate":
			open_exit_gate()


func _on_status_message(text: String) -> void:
	if _hud != null:
		_hud.show_toast(text, 3.5)


func _show(title: String, subtitle: String) -> void:
	if not _panel.visible:
		UIAudioBank.play_ui(self, UIAudioBank.get_menu_open_stream(), -8.0)
	_title_label.text = title
	_subtitle_label.text = subtitle
	_subtitle_label.modulate = Color(0.84, 0.82, 0.78)
	for child: Node in _list_box.get_children():
		child.queue_free()
	_panel.visible = true
	if _player != null:
		_player.set_ui_menu_open(&"village", true)
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _add_info_row(text: String, done: bool) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.64, 0.94, 0.66) if done else Color(0.92, 0.90, 0.86)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list_box.add_child(lbl)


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
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.offset_left = 0.0
	_panel.offset_right = 0.0
	_panel.offset_top = 0.0
	_panel.offset_bottom = 0.0
	_panel.custom_minimum_size = Vector2(584.0, 0.0)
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

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(548.0, 380.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_box)
