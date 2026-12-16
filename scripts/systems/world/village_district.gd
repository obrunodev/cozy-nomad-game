class_name VillageDistrict
extends Node3D
## Estruturas acolhedoras da Fase 1 ("Camping Recanto do Pinhal"):
## Portaria & Cancela, Recepção/Cantina, Varanda Wi-Fi, Mural de Bicos, Bicicletário,
## Vestiário com Pia Coletiva, Redário Sombreado e Fogueira Coletiva com Varal de Luzinhas.

signal station_activated(station_id: StringName, actor: Node)

var stations: Dictionary[StringName, VillageStation] = {}
var relax_spots: Array[RelaxSpot] = []
var display_car_node: Node3D = null
var display_car_price_label: Label3D = null
var _built: bool = false


func build() -> void:
	if _built:
		return
	_built = true
	var vy: float = ValleyLayout.VILLAGE_Y
	var cy: float = ValleyLayout.CONVIVENCIA_Y

	# --- Núcleo da Portaria & Recepção ---
	_build_entrance_gate(Vector3(ValleyLayout.GATE_CENTER_X, vy, ValleyLayout.FENCE_MAX_Z - 1.0), 0.0)
	_build_reception_cantina(Vector3(-25.5, vy, 58.5), -PI * 0.5)
	_build_wifi_pergola(Vector3(-23.0, vy, 46.0), -PI * 0.75)
	_build_job_board(Vector3(-14.0, vy, 47.5), PI)
	_build_bike_shelter(Vector3(-4.5, vy, 62.0), PI * 0.5)

	# --- Área de Serviços & Convivência ---
	_build_bathhouse(Vector3(-34.0, cy, 19.5), -PI * 0.5)
	_build_hammock_grove(Vector3(-35.0, cy, 30.5))
	_build_communal_firepit_and_string_lights(Vector3(-18.5, cy, 20.5))


## Mantido para compatibilidade de interface com VillageManager / SaveSystem (Oficina migrou para o futuro Hub da Vila).
func set_display_car_sold(_sold: bool) -> void:
	pass


func _build_entrance_gate(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(
		&"exit_gate", "[E] Portão de Saída · Estrada para a Vila", pos, yaw, Vector3(0.0, 1.2, -2.0)
	)
	var body: StaticBody3D = _make_solid_body(st)

	var mat_log: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.36, 0.24, 0.15), 0.90)
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_wood", Color(0.56, 0.40, 0.24), 0.88)
	var mat_roof: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_roof", Color(0.56, 0.25, 0.19), 0.88)
	var mat_stone: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_stone", Color(0.52, 0.51, 0.48), 0.92)
	var mat_red: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_gate_red", Color(0.84, 0.24, 0.20), 0.65)
	var mat_white: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_gate_white", Color(0.94, 0.92, 0.86), 0.65)
	var mat_win: StandardMaterial3D = _make_warm_window_mat()

	# Pórtico rústico de entrada com bases de pedra embutidas no solo
	for sx: float in [-4.8, 4.8]:
		_add_solid_box(st, body, Vector3(sx, 0.51, 0.0), Vector3(0.95, 1.18, 0.95), mat_stone)
		_add_solid_box(st, body, Vector3(sx, 2.45, 0.0), Vector3(0.34, 4.10, 0.34), mat_log)
	_add_solid_box(st, body, Vector3(0.0, 4.35, 0.0), Vector3(10.6, 0.36, 0.44), mat_log)
	_add_solid_box(st, body, Vector3(0.0, 4.78, 0.0), Vector3(11.0, 0.26, 1.05), mat_roof)
	_add_visual_box(st, Vector3(0.0, 3.78, 0.0), Vector3(7.2, 0.82, 0.14), mat_wood)
	_add_sign_label(st, "Camping Recanto do Pinhal", Vector3(0.0, 3.78, -0.14), 0.0062)

	# Guarita da portaria à esquerda (-X) com folga limpa em relação à base de pedra
	_add_solid_box(st, body, Vector3(-6.54, 1.35, -0.6), Vector3(2.4, 2.70, 2.6), mat_wood)
	_add_solid_box(st, body, Vector3(-6.54, 2.95, -0.6), Vector3(3.0, 0.48, 3.2), mat_roof)
	_add_visual_box(st, Vector3(-5.32, 1.65, -0.6), Vector3(0.08, 0.95, 1.25), mat_win)

	# Cancela listrada fechando o acesso de veículos
	_add_solid_box(st, body, Vector3(-3.8, 0.55, -0.5), Vector3(0.36, 1.10, 0.36), mat_stone)
	for seg_i: int in 6:
		var bx: float = -3.0 + float(seg_i) * 1.15
		_add_visual_box(st, Vector3(bx, 0.96, -0.5), Vector3(1.12, 0.14, 0.12), mat_red if seg_i % 2 == 0 else mat_white)
	_add_warm_light(st, Vector3(0.0, 3.9, -0.8), 1.9, 13.0)


func _build_reception_cantina(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(
		&"shop", "[E] Recepção & Cantina do Camping", pos, yaw, Vector3(0.0, 1.1, -3.9)
	)
	var body: StaticBody3D = _make_solid_body(st)

	var mat_stone: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_stone", Color(0.52, 0.51, 0.48), 0.92)
	var mat_wall: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_cabin_wall", Color(0.84, 0.74, 0.58), 0.88)
	var mat_log: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.36, 0.24, 0.15), 0.90)
	var mat_roof: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_roof", Color(0.56, 0.25, 0.19), 0.88)
	var mat_roof_mid: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_roof_mid", Color(0.50, 0.22, 0.17), 0.88)
	var mat_roof_top: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_roof_top", Color(0.45, 0.20, 0.15), 0.88)
	var mat_crate_a: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_crate_a", Color(0.66, 0.54, 0.38), 0.90)
	var mat_crate_b: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_crate_b", Color(0.58, 0.46, 0.32), 0.90)
	var mat_awning: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_awning", Color(0.24, 0.48, 0.32), 0.86)
	var mat_win: StandardMaterial3D = _make_warm_window_mat()

	# Cabana de madeira e base de pedra embutida no solo + varanda sem sobrepor base
	_add_solid_box(st, body, Vector3(0.0, 0.34, 0.0), Vector3(8.6, 0.84, 5.4), mat_stone)
	_add_solid_box(st, body, Vector3(0.0, 2.15, 0.0), Vector3(8.2, 2.85, 5.0), mat_wall)
	# Telhado duas águas escalonado (silhueta aconchegante de chalé)
	_add_solid_box(st, body, Vector3(0.0, 3.82, 0.0), Vector3(9.2, 0.52, 6.0), mat_roof)
	_add_solid_box(st, body, Vector3(0.0, 4.30, 0.0), Vector3(8.6, 0.48, 4.1), mat_roof_mid)
	_add_solid_box(st, body, Vector3(0.0, 4.72, 0.0), Vector3(8.0, 0.38, 2.0), mat_roof_top)
	# Varanda de madeira + cobertura + pilares + balcão externo
	_add_solid_box(st, body, Vector3(0.0, 0.12, -3.70), Vector3(8.4, 0.24, 2.0), mat_log)
	_add_solid_box(st, body, Vector3(0.0, 2.75, -3.45), Vector3(8.4, 0.20, 2.2), mat_awning)
	for px: float in [-3.8, 0.0, 3.8]:
		_add_solid_box(st, body, Vector3(px, 1.44, -4.45), Vector3(0.22, 2.60, 0.22), mat_log)
	_add_solid_box(st, body, Vector3(0.0, 0.62, -3.25), Vector3(4.8, 1.05, 0.68), mat_log)
	# Janelas quentes e caixotes de mantimentos (embutidas 2 cm na parede)
	_add_visual_box(st, Vector3(0.0, 1.92, -2.52), Vector3(4.4, 1.15, 0.08), mat_win)
	_add_visual_box(st, Vector3(-2.7, 0.56, -3.4), Vector3(0.75, 0.65, 0.65), mat_crate_a)
	_add_visual_box(st, Vector3(2.9, 0.56, -3.4), Vector3(0.75, 0.65, 0.65), mat_crate_b)
	# Placa frontal
	_add_visual_box(st, Vector3(0.0, 3.30, -2.54), Vector3(5.0, 0.72, 0.12), mat_log)
	_add_sign_label(st, "Recepção & Cantina", Vector3(0.0, 3.31, -2.68), 0.0060)
	_add_warm_light(st, Vector3(0.0, 2.55, -3.7), 2.2, 13.5)


func _build_wifi_pergola(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(
		&"wifi_plaza", "[E] Varanda Wi-Fi (Sinal Forte)", pos, yaw, Vector3(0.0, 1.0, -1.8)
	)
	var body: StaticBody3D = _make_solid_body(st)

	var mat_log: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.36, 0.24, 0.15), 0.90)
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_wood", Color(0.56, 0.40, 0.24), 0.88)
	var mat_metal: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_metal", Color(0.32, 0.36, 0.40), 0.55)
	var mat_beacon: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_wifi_glow", Color(0.38, 0.88, 0.62), 0.3)
	mat_beacon.emission_enabled = true
	mat_beacon.emission = Color(0.30, 0.85, 0.55)
	mat_beacon.emission_energy_multiplier = 1.4

	# Pérgola aconchegante com banco + mesinha de apoio + anteninha discreta
	for px: float in [-1.7, 1.7]:
		for pz: float in [-1.1, 1.1]:
			_add_solid_box(st, body, Vector3(px, 1.30, pz), Vector3(0.20, 2.60, 0.20), mat_log)
	_add_visual_box(st, Vector3(0.0, 2.66, 0.0), Vector3(4.0, 0.16, 2.8), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 0.45, 0.35), Vector3(2.8, 0.16, 0.68), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 0.86, 0.64), Vector3(2.8, 0.58, 0.12), mat_wood)
	_add_solid_box(st, body, Vector3(1.90, 2.0, 1.15), Vector3(0.12, 4.0, 0.12), mat_metal)
	_add_visual_box(st, Vector3(1.90, 4.08, 1.15), Vector3(0.30, 0.30, 0.30), mat_beacon)
	_add_sign_label(st, "Varanda Wi-Fi", Vector3(0.0, 2.38, -1.46), 0.0048)
	_add_warm_light(st, Vector3(0.0, 2.45, 0.0), 1.5, 10.5)


func _build_job_board(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(
		&"job_board", "[E] Mural do Camping (Bicos)", pos, yaw, Vector3(0.0, 1.2, -1.3)
	)
	var body: StaticBody3D = _make_solid_body(st)

	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.36, 0.24, 0.15), 0.90)
	var mat_cork: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_cork", Color(0.68, 0.52, 0.34), 0.92)
	var mat_paper: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_paper", Color(0.96, 0.94, 0.86), 0.92)

	_add_solid_box(st, body, Vector3(-1.35, 1.3, 0.0), Vector3(0.20, 2.6, 0.20), mat_wood)
	_add_solid_box(st, body, Vector3(1.35, 1.3, 0.0), Vector3(0.20, 2.6, 0.20), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 1.55, 0.0), Vector3(2.6, 1.35, 0.18), mat_cork)
	_add_solid_box(st, body, Vector3(0.0, 2.58, 0.0), Vector3(3.1, 0.22, 0.85), mat_wood)
	for px: float in [-0.75, 0.0, 0.72]:
		_add_visual_box(st, Vector3(px, 1.52, -0.100), Vector3(0.46, 0.54, 0.03), mat_paper)
	_add_sign_label(st, "Mural do Camping", Vector3(0.0, 2.34, -0.22), 0.0050)
	_add_warm_light(st, Vector3(0.0, 2.35, -0.8), 1.3, 8.5)


func _build_bike_shelter(pos: Vector3, yaw: float) -> void:
	var shelter := Node3D.new()
	shelter.name = "BikeShelter"
	shelter.position = pos
	shelter.rotation = Vector3(0.0, yaw, 0.0)
	add_child(shelter)
	var body: StaticBody3D = _make_solid_body(shelter)

	var mat_log: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.36, 0.24, 0.15), 0.90)
	var mat_roof: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_awning", Color(0.24, 0.48, 0.32), 0.88)
	var mat_metal: StandardMaterial3D = WorldMaterials.get_solid_material(&"v_metal", Color(0.32, 0.36, 0.40), 0.55)

	for px: float in [-2.1, 2.1]:
		for pz: float in [-1.2, 1.2]:
			_add_solid_box(shelter, body, Vector3(px, 1.15, pz), Vector3(0.18, 2.30, 0.18), mat_log)
	_add_visual_box(shelter, Vector3(0.0, 2.36, 0.0), Vector3(4.8, 0.18, 3.0), mat_roof)
	# Traves do bicicletário
	_add_visual_box(shelter, Vector3(0.0, 0.38, 0.65), Vector3(3.4, 0.08, 0.08), mat_metal)
	for rx: float in [-1.2, -0.4, 0.4, 1.2]:
		_add_visual_box(shelter, Vector3(rx, 0.34, 0.65), Vector3(0.06, 0.64, 0.56), mat_metal)
	_add_sign_label(shelter, "Bicicletário", Vector3(0.0, 2.18, -1.56), 0.0045)


func _build_bathhouse(pos: Vector3, yaw: float) -> void:
	var st: VillageStation = _create_station(
		&"bathhouse", "[E] Vestiário, Banho & Espelho (+Conforto)", pos, yaw, Vector3(0.0, 1.1, -3.3)
	)
	var body: StaticBody3D = _make_solid_body(st)

	var mat_stone: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_stone", Color(0.52, 0.51, 0.48), 0.92)
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_wood", Color(0.56, 0.40, 0.24), 0.88)
	var mat_roof: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_bath_roof", Color(0.28, 0.40, 0.34), 0.88)
	var mat_roof_top: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_bath_roof_top", Color(0.23, 0.34, 0.29), 0.88)
	var mat_sink: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_sink", Color(0.76, 0.78, 0.80), 0.45, 0.35)
	var mat_win: StandardMaterial3D = _make_warm_window_mat()

	_add_solid_box(st, body, Vector3(0.0, 0.56, 0.0), Vector3(7.0, 1.28, 4.4), mat_stone)
	_add_solid_box(st, body, Vector3(0.0, 2.10, 0.0), Vector3(6.8, 1.85, 4.2), mat_wood)
	_add_solid_box(st, body, Vector3(0.0, 3.23, 0.0), Vector3(7.6, 0.45, 5.2), mat_roof)
	_add_solid_box(st, body, Vector3(0.0, 3.64, 0.0), Vector3(7.1, 0.40, 3.2), mat_roof_top)
	# Janelinhas altas iluminadas (embutidas 2 cm na parede) + bancada externa com pias coletivas de inox
	_add_visual_box(st, Vector3(-1.8, 2.48, -2.12), Vector3(1.5, 0.45, 0.08), mat_win)
	_add_visual_box(st, Vector3(1.8, 2.48, -2.12), Vector3(1.5, 0.45, 0.08), mat_win)
	_add_solid_box(st, body, Vector3(0.0, 0.46, -2.65), Vector3(3.4, 0.92, 0.78), mat_stone)
	_add_visual_box(st, Vector3(0.0, 0.94, -2.65), Vector3(3.5, 0.08, 0.82), mat_sink)
	_add_sign_label(st, "Banheiros & Pias", Vector3(0.0, 3.05, -2.66), 0.0052)
	_add_warm_light(st, Vector3(0.0, 2.65, -3.1), 1.8, 12.0)


func _build_hammock_grove(pos: Vector3) -> void:
	var grove := Node3D.new()
	grove.name = "HammockGrove"
	grove.position = pos
	add_child(grove)
	var body: StaticBody3D = _make_solid_body(grove)

	var mat_log: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.36, 0.24, 0.15), 0.90)
	var hammock_cols: Array[Color] = [
		Color(0.84, 0.42, 0.24),
		Color(0.24, 0.56, 0.54),
		Color(0.86, 0.68, 0.26),
	]
	for i: int in 3:
		var z_off: float = (float(i) - 1.0) * 2.5
		_add_solid_box(grove, body, Vector3(-2.1, 0.95, z_off), Vector3(0.22, 1.90, 0.22), mat_log)
		_add_solid_box(grove, body, Vector3(2.1, 0.95, z_off), Vector3(0.22, 1.90, 0.22), mat_log)
		var mat_h: StandardMaterial3D = WorldMaterials.get_solid_material(StringName("hammock_%d" % i), hammock_cols[i], 0.92)
		var mat_h_mid: StandardMaterial3D = WorldMaterials.get_solid_material(
			StringName("hammock_mid_%d" % i), hammock_cols[i].lightened(0.08), 0.92
		)
		var spot := RelaxSpot.new()
		spot.name = "HammockSpot_%d" % (i + 1)
		spot.position = Vector3(0.0, 0.0, z_off)
		spot.interact_offset = Vector3(0.0, 0.88, 0.0)
		grove.add_child(spot)

		var sway_pivot := Node3D.new()
		sway_pivot.name = "SwayPivot"
		sway_pivot.position = Vector3(0.0, 1.25, 0.0)
		spot.add_child(sway_pivot)
		spot.sway_target = sway_pivot

		# Tecido estilizado da rede em 3 segmentos contínuos inclinados sob o eixo de suspensão
		var h_left := MeshInstance3D.new()
		var b_left := BoxMesh.new()
		b_left.size = Vector3(1.30, 0.08, 0.88)
		h_left.mesh = b_left
		h_left.material_override = mat_h
		h_left.position = Vector3(-1.32, -0.27, 0.0)
		h_left.rotation = Vector3(0.0, 0.0, -0.24)
		sway_pivot.add_child(h_left)
		_add_visual_box(sway_pivot, Vector3(0.0, -0.41, 0.0), Vector3(1.65, 0.08, 0.96), mat_h_mid)
		var h_right := MeshInstance3D.new()
		var b_right := BoxMesh.new()
		b_right.size = Vector3(1.30, 0.08, 0.88)
		h_right.mesh = b_right
		h_right.material_override = mat_h
		h_right.position = Vector3(1.32, -0.27, 0.0)
		h_right.rotation = Vector3(0.0, 0.0, 0.24)
		sway_pivot.add_child(h_right)

		var seat := Marker3D.new()
		seat.name = "SeatAnchor"
		sway_pivot.add_child(seat)
		spot.seat_anchor = seat
		spot.configure(&"hammock", "[E] Deitar na Rede", 10.0, 0.065, false, Vector3(0.0, -0.37, 0.0), -PI * 0.5, Vector3(0.0, 0.05, 1.05))
		spot.solid_body = _make_relax_prop_body(spot, Vector3(0.0, 0.88, 0.0), Vector3(3.4, 0.34, 0.92))
		relax_spots.append(spot)
	_add_sign_label(grove, "Redário", Vector3(0.0, 2.25, -3.2), 0.0046)


func _build_communal_firepit_and_string_lights(pos: Vector3) -> void:
	var hub: VillageStation = _create_station(
		&"communal_firepit",
		"[E] Fogueira Coletiva (Marshmallow / Lenha)",
		pos,
		0.0,
		Vector3(0.0, 0.55, 0.0)
	)
	hub.name = "CommunalFirepit"
	var body: StaticBody3D = _make_solid_body(hub)

	var mat_stone: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_stone", Color(0.50, 0.50, 0.48), 0.92)
	var mat_log: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_log", Color(0.40, 0.27, 0.16), 0.90)
	var mat_ember := StandardMaterial3D.new()
	mat_ember.albedo_color = Color(0.98, 0.46, 0.14)
	mat_ember.emission_enabled = true
	mat_ember.emission = Color(1.0, 0.44, 0.12)
	mat_ember.emission_energy_multiplier = 2.2
	var mat_bulb: StandardMaterial3D = _make_warm_window_mat()

	# Anel de pedras da fogueira comunitária (sem faces se tocando em X) + lenha + brasa quente
	for i: int in 10:
		var ang: float = float(i) * (TAU / 10.0)
		_add_visual_box(hub, Vector3(cos(ang) * 0.92, 0.18, sin(ang) * 0.92), Vector3(0.42, 0.36, 0.40), mat_stone)
	_add_visual_box(hub, Vector3(0.0, 0.18, 0.0), Vector3(1.10, 0.16, 0.22), mat_log)
	_add_visual_box(hub, Vector3(0.0, 0.26, 0.0), Vector3(0.22, 0.16, 1.10), mat_log)
	_add_visual_box(hub, Vector3(0.0, 0.24, 0.0), Vector3(0.58, 0.22, 0.58), mat_ember)
	_add_warm_light(hub, Vector3(0.0, 0.95, 0.0), 2.6, 14.5)

	# 4 bancos de tronco em círculo ao redor da fogueira (todos interativos via RelaxSpot)
	for i: int in 4:
		var ang: float = float(i) * (PI * 0.5) + PI * 0.25
		var bx: float = cos(ang) * 3.1
		var bz: float = sin(ang) * 3.1
		var bench := RelaxSpot.new()
		bench.name = "FireBench_%d" % (i + 1)
		bench.position = Vector3(bx, 0.0, bz)
		bench.rotation = Vector3(0.0, -ang + PI * 0.5, 0.0)
		bench.interact_offset = Vector3(0.0, 0.48, 0.0)
		hub.add_child(bench)
		_add_visual_box(bench, Vector3(0.0, 0.28, 0.0), Vector3(2.35, 0.42, 0.46), mat_log)
		bench.configure(&"fire_bench", "[E] Sentar na Fogueira", 12.0, 0.0, true, Vector3(0.0, 0.49, 0.0), 0.0, Vector3(0.0, 0.06, -0.82))
		bench.solid_body = _make_relax_prop_body(bench, Vector3(0.0, 0.24, 0.0), Vector3(2.35, 0.48, 0.48))
		relax_spots.append(bench)

	# 4 postes de madeira + varal de luzinhas quentes (string lights) formando um teto iluminado!
	var posts: Array[Vector3] = [
		Vector3(-4.8, 0.0, -4.4),
		Vector3(4.8, 0.0, -4.4),
		Vector3(4.8, 0.0, 4.4),
		Vector3(-4.8, 0.0, 4.4),
	]
	for p: Vector3 in posts:
		_add_solid_box(hub, body, p + Vector3(0.0, 1.85, 0.0), Vector3(0.20, 3.70, 0.20), mat_log)

	# Varais com cabo fino escuro + lâmpadas emissivas quentes formando um teto iluminado (sem lâmpada duplicada no centro)
	var mat_wire: StandardMaterial3D = WorldMaterials.get_solid_material(&"c_wire", Color(0.14, 0.13, 0.12), 0.90)
	var pairs: Array[Array] = [[0, 1], [1, 2], [2, 3], [3, 0], [0, 2], [1, 3]]
	for pr_idx: int in pairs.size():
		var pr: Array = pairs[pr_idx]
		var pa: Vector3 = posts[int(pr[0])] + Vector3(0.0, 3.55, 0.0)
		var pb: Vector3 = posts[int(pr[1])] + Vector3(0.0, 3.55, 0.0)
		var sag: float = 0.59 if pr_idx == 5 else 0.55
		var segs: int = 6
		var prev_pt: Vector3 = pa
		for b_idx: int in range(1, segs + 1):
			var t: float = float(b_idx) / float(segs)
			var bp: Vector3 = pa.lerp(pb, t)
			bp.y -= sin(t * PI) * sag
			# Segmento de cabo entre pontos da catenária
			var seg_mid: Vector3 = (prev_pt + bp) * 0.5
			var seg_len: float = prev_pt.distance_to(bp)
			var wire_mi := MeshInstance3D.new()
			var wire_box := BoxMesh.new()
			wire_box.size = Vector3(0.025, 0.025, seg_len)
			wire_mi.mesh = wire_box
			wire_mi.material_override = mat_wire
			wire_mi.look_at_from_position(seg_mid, bp, Vector3.UP)
			hub.add_child(wire_mi)
			var is_dup_center_bulb: bool = (pr_idx == 5 and b_idx == 3)
			if b_idx < segs and not is_dup_center_bulb:
				_add_visual_box(hub, bp + Vector3(0.0, -0.09, 0.0), Vector3(0.14, 0.14, 0.14), mat_bulb)
			prev_pt = bp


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


func _make_relax_prop_body(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "RelaxPropCollision"
	body.collision_layer = PhysicsLayers.PROPS_LOW
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)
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
	lbl.rotation = Vector3(0.0, PI, 0.0)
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
