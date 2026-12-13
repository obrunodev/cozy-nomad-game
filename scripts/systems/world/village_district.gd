class_name VillageDistrict
extends Node3D
## Vilarejo aberto Serra Branda sobre o platô nivelado: Mercearia, Posto, Mural, Praça Wi-Fi e Oficina.

signal station_activated(station_id: StringName, actor: Node)

var stations: Dictionary[StringName, VillageStation] = {}
var display_car_node: Node3D = null
var display_car_price_label: Label3D = null
var _built: bool = false


func build() -> void:
	if _built:
		return
	_built = true
	var vy: float = ValleyLayout.VILLAGE_Y

	# 1) Mercearia de Estrada "Empório da Serra" (Sul-Oeste do pátio, olhando para Norte -Z)
	_build_market(Vector3(-230.0, vy, 116.0), 0.0)
	# 2) Mural de Bicos (Centro-Sul do pátio, olhando para Norte -Z)
	_build_job_board(Vector3(-210.0, vy, 114.0), 0.0)
	# 3) Área de Wi-Fi / Banco da Praça (Sul-Leste do pátio)
	_build_wifi_plaza(Vector3(-192.0, vy, 115.0), 0.0)
	# 4) Posto de Combustível "Posto Pinhal" (Nordeste do pátio, olhando para Sul +Z)
	_build_fuel_station(Vector3(-184.0, vy, 58.0), PI)
	# 5) Pátio da Oficina + 1º Carro Velho à venda (Oeste do pátio, olhando para Leste +X)
	_build_car_dealer(Vector3(-244.0, vy, 96.0), -PI * 0.5)
	# 6) 2 Postes acolhedores na praça
	_build_street_lamp(Vector3(-218.0, vy, 102.0))
	_build_street_lamp(Vector3(-196.0, vy, 102.0))


func set_display_car_sold(sold: bool) -> void:
	if display_car_node != null:
		display_car_node.visible = not sold
	if display_car_price_label != null:
		display_car_price_label.text = "VENDIDO!" if sold else "Carro Velho · $ 450"
	if stations.has(&"car_dealer"):
		stations[&"car_dealer"].prompt_text = (
			"[E] Oficina do Zé (Carro já adquirido)" if sold else "[E] Ver Carro Velho à venda ($ 450)"
		)


func _build_market(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(&"shop", "[E] Mercearia da Serra", pos, yaw, Vector3(0.0, 1.1, -3.4))
	var body: StaticBody3D = _make_solid_body(st)

	var mat_wall: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_cream", Color(0.90, 0.84, 0.72), 0.88)
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_wood", Color(0.46, 0.30, 0.18), 0.90)
	var mat_roof: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_roof_red", Color(0.66, 0.26, 0.20), 0.88)
	var mat_awning: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_awning", Color(0.82, 0.34, 0.24), 0.86)
	var mat_win: StandardMaterial3D = _make_warm_window_mat()

	# Bloco principal sólido + telhado + toldo com face inferior fechada + balcão externo
	_add_solid_box(st, body, Vector3(0.0, 2.0, 0.0), Vector3(9.4, 4.0, 5.8), mat_wall)
	_add_solid_box(st, body, Vector3(0.0, 4.35, 0.0), Vector3(10.2, 0.7, 6.6), mat_roof)
	_add_solid_box(st, body, Vector3(0.0, 2.75, -3.55), Vector3(8.6, 0.22, 1.7), mat_awning)
	_add_solid_box(st, body, Vector3(0.0, 0.55, -3.25), Vector3(5.6, 1.1, 0.72), mat_wood)
	# Vitrine emissiva quente
	_add_visual_box(st, Vector3(0.0, 1.85, -2.92), Vector3(4.6, 1.2, 0.08), mat_win)
	# Placa com Label3D afastado 0.12 m da fachada (-Z)
	_add_visual_box(st, Vector3(0.0, 3.55, -2.96), Vector3(5.2, 0.78, 0.12), mat_wood)
	_add_sign_label(st, "Mercearia da Serra", Vector3(0.0, 3.56, -3.12), 0.0065)
	_add_warm_light(st, Vector3(0.0, 2.55, -3.9), 2.1, 13.0)


func _build_job_board(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(&"job_board", "[E] Mural de Bicos", pos, yaw, Vector3(0.0, 1.2, -1.2))
	var body: StaticBody3D = _make_solid_body(st)

	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_wood", Color(0.46, 0.30, 0.18), 0.90)
	var mat_cork: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_cork", Color(0.68, 0.52, 0.34), 0.92)
	var mat_paper: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_paper", Color(0.96, 0.94, 0.86), 0.92)

	_add_solid_box(st, body, Vector3(-1.35, 1.3, 0.0), Vector3(0.20, 2.6, 0.20), mat_wood)
	_add_solid_box(st, body, Vector3(1.35, 1.3, 0.0), Vector3(0.20, 2.6, 0.20), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 1.55, 0.0), Vector3(2.6, 1.35, 0.18), mat_cork)
	_add_solid_box(st, body, Vector3(0.0, 2.58, 0.0), Vector3(3.1, 0.20, 0.85), mat_wood)
	# Papéis afixados na frente (-Z)
	for px: float in [-0.75, 0.0, 0.72]:
		_add_visual_box(st, Vector3(px, 1.52, -0.12), Vector3(0.46, 0.54, 0.03), mat_paper)
	_add_sign_label(st, "Mural de Bicos", Vector3(0.0, 2.34, -0.22), 0.0052)
	_add_warm_light(st, Vector3(0.0, 2.35, -0.8), 1.3, 8.5)


func _build_wifi_plaza(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(&"wifi_plaza", "[E] Praça Wi-Fi (Sinal Forte)", pos, yaw, Vector3(0.0, 1.0, -1.6))
	var body: StaticBody3D = _make_solid_body(st)

	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_wood", Color(0.46, 0.30, 0.18), 0.90)
	var mat_metal: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_metal", Color(0.32, 0.36, 0.40), 0.55)
	var mat_beacon: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_wifi_glow", Color(0.38, 0.88, 0.62), 0.3)
	mat_beacon.emission_enabled = true
	mat_beacon.emission = Color(0.30, 0.85, 0.55)
	mat_beacon.emission_energy_multiplier = 1.4

	# Banco de madeira + mastro de antena Wi-Fi
	_add_solid_box(st, body, Vector3(0.0, 0.45, 0.0), Vector3(2.8, 0.16, 0.72), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 0.88, 0.30), Vector3(2.8, 0.65, 0.14), mat_wood)
	_add_solid_box(st, body, Vector3(1.9, 2.4, 0.4), Vector3(0.16, 4.8, 0.16), mat_metal)
	_add_visual_box(st, Vector3(1.9, 4.9, 0.4), Vector3(0.36, 0.36, 0.36), mat_beacon)
	_add_sign_label(st, "Praça Wi-Fi", Vector3(0.0, 1.65, -0.22), 0.0048)


func _build_fuel_station(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(&"fuel_pump", "[E] Bomba de Combustível", pos, yaw, Vector3(0.0, 1.1, -2.0))
	var body: StaticBody3D = _make_solid_body(st)

	var mat_canopy: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_fuel_top", Color(0.24, 0.46, 0.58), 0.78)
	var mat_pillar: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_stone", Color(0.76, 0.74, 0.70), 0.88)
	var mat_pump: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_pump_red", Color(0.82, 0.24, 0.20), 0.55)

	# Marquise sólida com 4 pilares (espessura real 0.45 m, altura livre 3.8 m para carros/motorhomes)
	_add_solid_box(st, body, Vector3(0.0, 4.05, 0.0), Vector3(9.0, 0.45, 5.4), mat_canopy)
	for px: float in [-3.8, 3.8]:
		for pz: float in [-2.1, 2.1]:
			_add_solid_box(st, body, Vector3(px, 1.9, pz), Vector3(0.42, 3.8, 0.42), mat_pillar)
	# Ilha central + 2 bombas
	_add_solid_box(st, body, Vector3(0.0, 0.12, 0.0), Vector3(4.2, 0.24, 1.3), mat_pillar)
	_add_solid_box(st, body, Vector3(-1.1, 0.98, 0.0), Vector3(0.72, 1.5, 0.54), mat_pump)
	_add_solid_box(st, body, Vector3(1.1, 0.98, 0.0), Vector3(0.72, 1.5, 0.54), mat_pump)
	_add_sign_label(st, "Posto Pinhal", Vector3(0.0, 4.05, -2.82), 0.0072)
	_add_warm_light(st, Vector3(0.0, 3.65, 0.0), 2.4, 14.0)


func _build_car_dealer(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(
		&"car_dealer", "[E] Ver Carro Velho à venda ($ 450)", pos, yaw, Vector3(0.0, 1.1, -3.2)
	)
	var body: StaticBody3D = _make_solid_body(st)

	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_wood", Color(0.46, 0.30, 0.18), 0.90)
	var mat_tin: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_tin", Color(0.42, 0.46, 0.48), 0.72)

	# Telheiro aberto da oficina atrás da vaga do carro
	_add_solid_box(st, body, Vector3(0.0, 2.0, 2.8), Vector3(7.6, 4.0, 2.4), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 4.15, 0.8), Vector3(8.2, 0.35, 7.2), mat_tin)
	_add_solid_box(st, body, Vector3(-3.6, 2.0, -2.3), Vector3(0.32, 4.0, 0.32), mat_wood)
	_add_solid_box(st, body, Vector3(3.6, 2.0, -2.3), Vector3(0.32, 4.0, 0.32), mat_wood)

	# Carro Velho em exposição na vaga (pivô y = 0, frente -Z)
	display_car_node = Node3D.new()
	display_car_node.name = "DisplayOldCar"
	display_car_node.position = Vector3(0.0, 0.0, -0.4)
	var car_mi := MeshInstance3D.new()
	car_mi.mesh = EntityMeshes.get_old_car_mesh()
	display_car_node.add_child(car_mi)
	st.add_child(display_car_node)

	_add_sign_label(st, "Oficina do Zé", Vector3(0.0, 3.72, -2.92), 0.0068)
	display_car_price_label = _add_sign_label(st, "Carro Velho · $ 450", Vector3(0.0, 2.15, -2.55), 0.0050)
	_add_warm_light(st, Vector3(0.0, 3.6, -0.6), 2.0, 12.0)


func _build_street_lamp(pos: Vector3) -> void:
	var lamp := Node3D.new()
	lamp.name = "StreetLamp"
	lamp.position = pos
	add_child(lamp)
	var body: StaticBody3D = _make_solid_body(lamp)
	var mat_post: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_metal", Color(0.32, 0.36, 0.40), 0.65)
	var mat_bulb: StandardMaterial3D = _make_warm_window_mat()
	_add_solid_box(lamp, body, Vector3(0.0, 2.2, 0.0), Vector3(0.18, 4.4, 0.18), mat_post)
	_add_visual_box(lamp, Vector3(0.0, 4.5, 0.0), Vector3(0.42, 0.36, 0.42), mat_bulb)
	_add_warm_light(lamp, Vector3(0.0, 4.35, 0.0), 1.8, 14.0)


func _create_station(
	sid: StringName, prompt: String, pos: Vector3, yaw: float, interact_off: Vector3
) -> VillageStation:
	var st := VillageStation.new()
	st.name = "Station_" + String(sid)
	st.station_id = sid
	st.prompt_text = prompt
	st.interact_offset = interact_off
	st.position = pos
	st.rotation = Vector3(0.0, yaw, 0.0)
	st.station_interacted.connect(_on_station_interacted)
	add_child(st)
	stations[sid] = st
	return st


func _on_station_interacted(sid: StringName, actor: Node) -> void:
	station_activated.emit(sid, actor)


func _make_solid_body(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "SolidCollision"
	body.collision_layer = PhysicsLayers.WORLD_SOLID
	body.collision_mask = 0
	parent.add_child(body)
	return body


func _add_solid_box(
	parent: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D
) -> void:
	_add_visual_box(parent, pos, size, mat)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)


func _add_visual_box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func _add_sign_label(parent: Node3D, text: String, pos: Vector3, px_size: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation = Vector3(0.0, PI, 0.0) # voltado para frente -Z
	lbl.pixel_size = px_size
	lbl.font_size = 40
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.96, 0.86)
	lbl.outline_modulate = Color(0.14, 0.10, 0.07)
	parent.add_child(lbl)
	return lbl


func _add_warm_light(parent: Node3D, pos: Vector3, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(1.0, 0.82, 0.54)
	light.light_energy = energy
	light.omni_range = range_m
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38.0
	light.shadow_enabled = false
	parent.add_child(light)


func _make_warm_window_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.90, 0.66)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.46)
	mat.emission_energy_multiplier = 1.6
	mat.roughness = 0.25
	return mat
