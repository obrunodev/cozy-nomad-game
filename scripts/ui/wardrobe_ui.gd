class_name WardrobeUI
extends CanvasLayer
## Menu de Guarda-Roupa & Espelho (chapéus, jaquetas, capa de chuva, mochilas e cores) com prévia 3D ao vivo.

var _player: PlayerController = null
var _village: VillageManager = null
var _camp: CampManager = null
var _hud: GameHUD = null

var _panel: PanelContainer = null
var _subtitle_label: Label = null
var _list_box: VBoxContainer = null
var _preview_camera: Camera3D = null
var _active_tab: StringName = &"gear"
var _saved_yaw: float = 0.0
var _preview_turn_yaw: float = 0.0
var _cam_dir_world: Vector3 = Vector3(0.0, 0.0, -1.0)


func _ready() -> void:
	_build_ui()


func setup(
	player: PlayerController,
	village: VillageManager,
	camp: CampManager = null,
	hud: GameHUD = null
) -> void:
	_player = player
	_village = village
	_camp = camp
	_hud = hud
	if _village != null and not _village.open_station_ui.is_connected(_on_open_station_ui):
		_village.open_station_ui.connect(_on_open_station_ui)


func is_open() -> bool:
	return _panel != null and _panel.visible


func open_wardrobe(tab: StringName = &"") -> void:
	if _player == null or _player.appearance == null:
		return
	var was_open: bool = is_open()
	var prev_tab: StringName = _active_tab
	if not tab.is_empty():
		_active_tab = tab
	if _camp != null:
		_camp.cancel_tripod_recording("Gravação no tripé encerrada.")
	if not was_open:
		_saved_yaw = _player.global_rotation.y
		_preview_turn_yaw = 0.0
		_cam_dir_world = _pick_open_camera_direction(_saved_yaw)
		UIAudioBank.play_ui(self, UIAudioBank.get_menu_open_stream(), -8.0)
	elif _active_tab != prev_tab:
		UIAudioBank.play_ui(self, UIAudioBank.get_tab_switch_stream(), -8.0)
	_panel.visible = true
	_player.set_ui_menu_open(&"wardrobe", true)
	_activate_preview_camera()
	_rebuild_contents()


func close_menu() -> void:
	if not is_open():
		return
	_panel.visible = false
	UIAudioBank.play_ui(self, UIAudioBank.get_menu_close_stream(), -8.0)
	if _preview_camera != null:
		_preview_camera.current = false
	if _player != null and is_instance_valid(_player):
		_player.align_facing_yaw(_saved_yaw, true)
		_player.activate_camera()
		_player.set_ui_menu_open(&"wardrobe", false)


func rotate_preview(step_rad: float = PI * 0.5) -> void:
	if _player == null:
		return
	_preview_turn_yaw = wrapf(_preview_turn_yaw + step_rad, -PI, PI)
	_player.align_facing_yaw(_saved_yaw + _preview_turn_yaw, true)


func buy_or_equip_cosmetic(cosmetic_id: StringName) -> bool:
	if _player == null or _player.appearance == null:
		return false
	var mult: float = _village.get_shop_price_multiplier() if _village != null else 1.0
	var res: Dictionary = AvatarCosmeticsHelper.unlock_or_buy(
		cosmetic_id, _player.unlocked_cosmetics, _player.needs, mult
	)
	if not bool(res.get("ok", false)):
		if _hud != null:
			_hud.show_toast(String(res.get("reason", "Indisponível.")), 2.8)
		return false
	var copy: AvatarAppearanceData = _player.appearance.duplicate_appearance()
	AvatarCosmeticsHelper.equip_cosmetic(copy, cosmetic_id)
	_player.apply_appearance_data(copy)
	var cost: int = int(res.get("cost", 0))
	var spec: Dictionary = res.get("spec", {}) as Dictionary
	var item_name: String = String(spec.get("name", String(cosmetic_id)))
	UIAudioBank.play_ui(self, UIAudioBank.get_wardrobe_equip_stream(), -6.0)
	if cost > 0:
		UIAudioBank.play_ui(self, UIAudioBank.get_shop_buy_stream(), -6.5)
	if _hud != null:
		if cost > 0:
			_hud.show_toast("Comprou e vestiu %s (-$ %d)" % [item_name, cost], 3.0)
		else:
			_hud.show_toast("Vestiu: %s" % item_name, 2.2)
	if is_open():
		_rebuild_contents()
	return true


func set_appearance_color(slot: StringName, color: Color) -> void:
	if _player == null or _player.appearance == null:
		return
	var copy: AvatarAppearanceData = _player.appearance.duplicate_appearance()
	match slot:
		&"hair":
			copy.hair_color = color
		&"pants":
			copy.pants_color = color
		&"skin":
			copy.skin_color = color
	_player.apply_appearance_data(copy)
	UIAudioBank.play_ui(self, UIAudioBank.get_tab_switch_stream(), -7.5)
	if is_open():
		_rebuild_contents()


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed(&"cancel"):
		close_menu()
		get_viewport().set_input_as_handled()


func _on_open_station_ui(station_id: StringName) -> void:
	if station_id == &"bathhouse":
		open_wardrobe(&"gear")


func _rebuild_contents() -> void:
	for child: Node in _list_box.get_children():
		child.queue_free()

	var app: AvatarAppearanceData = _player.appearance
	var rain_pct: int = int(roundf(app.get_rain_protection() * 100.0))
	var rain_txt: String = "-%d%% chuva ☔" % rain_pct if rain_pct > 0 else "0% chuva"
	var mult: float = _village.get_shop_price_multiplier() if _village != null else 1.0
	var fair_prefix: String = "★ Feirinha (-20% hoje!) · " if mult < 0.99 else ""
	_subtitle_label.text = "%sSaldo: $ %d · Proteção: %s" % [fair_prefix, _player.needs.money, rain_txt]

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	_list_box.add_child(top_row)

	var gear_btn := Button.new()
	gear_btn.text = "🧥 Roupas"
	gear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_btn.modulate = Color(1.0, 0.92, 0.60) if _active_tab == &"gear" else Color(0.76, 0.76, 0.74)
	gear_btn.pressed.connect(func() -> void: open_wardrobe(&"gear"))
	top_row.add_child(gear_btn)

	var style_btn := Button.new()
	style_btn.text = "🎒 Mochilas/Cores"
	style_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style_btn.modulate = Color(1.0, 0.92, 0.60) if _active_tab == &"style" else Color(0.76, 0.76, 0.74)
	style_btn.pressed.connect(func() -> void: open_wardrobe(&"style"))
	top_row.add_child(style_btn)

	var spin_btn := Button.new()
	spin_btn.text = "Girar ↻"
	spin_btn.pressed.connect(func() -> void: rotate_preview(PI * 0.5))
	top_row.add_child(spin_btn)

	if _active_tab == &"gear":
		_add_section_header("Chapéus & Gorros")
		for spec: Dictionary in AvatarCosmeticsHelper.HAT_SPECS:
			_add_cosmetic_button(spec, app.hat_id == (spec["id"] as StringName), mult)
		_add_section_header("Jaquetas & Capa de Chuva")
		for spec: Dictionary in AvatarCosmeticsHelper.OUTFIT_SPECS:
			_add_cosmetic_button(spec, app.outfit_id == (spec["id"] as StringName), mult)
	else:
		_add_section_header("Mochilas")
		for spec: Dictionary in AvatarCosmeticsHelper.BACKPACK_SPECS:
			_add_cosmetic_button(spec, app.backpack_id == (spec["id"] as StringName), mult)
		_add_color_row("Cabelo", &"hair", AvatarCosmeticsHelper.HAIR_PRESETS)
		_add_color_row("Calça", &"pants", AvatarCosmeticsHelper.PANTS_PRESETS)
		_add_color_row("Pele", &"skin", AvatarCosmeticsHelper.SKIN_PRESETS)

	var close_btn := Button.new()
	close_btn.text = "Confirmar & Sair [Esc]"
	close_btn.custom_minimum_size = Vector2(360.0, 34.0)
	close_btn.pressed.connect(close_menu)
	_list_box.add_child(close_btn)


func _add_section_header(title_txt: String) -> void:
	var lbl := Label.new()
	lbl.text = title_txt
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.95, 0.85, 0.58)
	_list_box.add_child(lbl)


func _add_cosmetic_button(spec: Dictionary, equipped: bool, mult: float) -> void:
	var cid: StringName = spec["id"] as StringName
	var owned: bool = _player.unlocked_cosmetics.has(cid)
	var unlock_src: StringName = spec["unlock"] as StringName
	var base_price: int = int(spec["price"])
	var price: int = maxi(0, int(roundf(float(base_price) * clampf(mult, 0.1, 2.0))))
	var item_name: String = String(spec["name"])

	var status_txt: String = ""
	var enabled: bool = true
	if equipped:
		status_txt = " [Em uso ✓]"
	elif owned:
		status_txt = " [Vestir]"
	elif unlock_src == &"milestone_100":
		status_txt = " [Permuta: 100 inscritos]"
		enabled = false
	elif unlock_src == &"milestone_500":
		status_txt = " [Permuta: 500 inscritos]"
		enabled = false
	else:
		status_txt = " — $ %d" % price
		enabled = _player.needs.money >= price

	var b := Button.new()
	b.text = item_name + status_txt
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(360.0, 31.0)
	if equipped:
		b.modulate = Color(0.76, 1.0, 0.78)
	b.pressed.connect(func() -> void: buy_or_equip_cosmetic(cid))
	_list_box.add_child(b)


func _add_color_row(label_txt: String, slot: StringName, presets: Array[Dictionary]) -> void:
	_add_section_header("Cor: %s" % label_txt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_list_box.add_child(row)
	for p: Dictionary in presets:
		var col: Color = p["color"] as Color
		var b := Button.new()
		b.text = String(p["name"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(72.0, 28.0)
		b.pressed.connect(func() -> void: set_appearance_color(slot, col))
		row.add_child(b)


func _pick_open_camera_direction(base_yaw: float) -> Vector3:
	var chest: Vector3 = _player.global_position + Vector3(0.0, 1.08, 0.0)
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state if _player.get_world_3d() != null else null
	var best_dir: Vector3 = (-Basis(Vector3.UP, base_yaw).z).normalized()
	var best_dist: float = -1.0
	for angle: float in [0.0, 0.65, -0.65, PI * 0.5, -PI * 0.5, PI]:
		var d: Vector3 = (-Basis(Vector3.UP, base_yaw + angle).z).normalized()
		var dist: float = 2.45
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(chest, chest + d * 2.55, PhysicsLayers.CAMERA_COLLISION, [_player.get_rid()])
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				dist = maxf(1.25, chest.distance_to(hit["position"] as Vector3) - 0.28)
		if dist > best_dist:
			best_dist = dist
			best_dir = d
	return best_dir


func _activate_preview_camera() -> void:
	if _preview_camera == null:
		_preview_camera = Camera3D.new()
		_preview_camera.name = "WardrobePreviewCamera"
		_preview_camera.fov = 48.0
		_preview_camera.far = 1400.0
		_preview_camera.cull_mask = PlayerCameraRig.ALL_RENDER_LAYERS
		add_child(_preview_camera)

	var chest: Vector3 = _player.global_position + Vector3(0.0, 1.02, 0.0)
	var dist: float = 2.40
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state if _player.get_world_3d() != null else null
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(chest, chest + _cam_dir_world * 2.55, PhysicsLayers.CAMERA_COLLISION, [_player.get_rid()])
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			dist = maxf(1.30, chest.distance_to(hit["position"] as Vector3) - 0.28)

	var cam_pos: Vector3 = chest + _cam_dir_world * dist + Vector3(0.0, 0.24, 0.0)
	var dir_to_chest: Vector3 = (chest - cam_pos).normalized()
	var cam_right: Vector3 = dir_to_chest.cross(Vector3.UP).normalized()
	# Desloca alvo à esquerda da câmera para o avatar aparecer nítido na metade direita da tela.
	var look_target: Vector3 = chest - cam_right * 0.42

	_preview_camera.global_position = cam_pos
	_preview_camera.look_at(look_target, Vector3.UP)
	_preview_camera.cull_mask = PlayerCameraRig.ALL_RENDER_LAYERS
	_preview_camera.current = true
	_preview_camera.reset_physics_interpolation()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	_panel.offset_left = 20.0
	_panel.offset_right = 510.0
	_panel.offset_top = 154.0
	_panel.offset_bottom = 668.0
	_panel.visible = false
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.11, 0.10, 0.09, 0.92)
	s.border_color = Color(0.86, 0.74, 0.52, 0.50)
	s.set_border_width_all(1)
	s.set_corner_radius_all(10)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", s)
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(vbox)

	var title := Label.new()
	title.text = "🪞 Espelho & Guarda-Roupa"
	title.add_theme_font_size_override("font_size", 18)
	title.modulate = Color(0.98, 0.90, 0.72)
	vbox.add_child(title)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.modulate = Color(0.86, 0.84, 0.78)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(458.0, 385.0)
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_box)
