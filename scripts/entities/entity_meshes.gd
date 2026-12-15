class_name EntityMeshes
extends RefCounted
## Malhas estilizadas modulares de personagem, mochila, bicicleta articulada e 1º carro.
## Contrato estrito: 1 u = 1 m, pivô na base (y = 0) ou na articulação exata, frente -Z.

static var _cache: Dictionary[StringName, ArrayMesh] = {}


# ------------------------------------------------------------------------------
# PERSONAGEM MODULAR (pivôs nas articulações; pose neutra pés y = 0, topo 1.75 m)
# ------------------------------------------------------------------------------

static func get_player_torso_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_torso_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no quadril (y_mundo = 0.80); jaqueta sobrepõe levemente o cinto sem dividir face inferior (y = 0)
	_box(st, Vector3(0.0, 0.315, 0.0), Vector3(0.46, 0.53, 0.24), app.jacket_color)
	# Cinto/barra da jaqueta e gola sutil com degrau nítido (>= 1 cm) sem coplanaridade
	_box(st, Vector3(0.0, 0.0325, 0.0), Vector3(0.48, 0.065, 0.26), app.boots_color)
	_box(st, Vector3(0.0, 0.585, 0.0), Vector3(0.24, 0.04, 0.20), app.jacket_color.darkened(0.12))

	return _commit_mesh(st, key, &"player_vc", 0.86)


static func get_player_head_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_head_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no pescoço (y_mundo = 1.38); cabeça cobre 0.00..0.34 (topo facial 1.72)
	_box(st, Vector3(0.0, 0.17, 0.0), Vector3(0.32, 0.34, 0.32), app.skin_color)
	# Olhos voltados para frente -Z (embutidos 8 mm no rosto e salientes 1.8 cm)
	_box(st, Vector3(-0.07, 0.18, -0.165), Vector3(0.04, 0.05, 0.026), app.eyes_color)
	_box(st, Vector3(0.07, 0.18, -0.165), Vector3(0.04, 0.05, 0.026), app.eyes_color)

	return _commit_mesh(st, key, &"player_vc", 0.86)


static func get_player_hair_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_hair_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no pescoço (y_mundo = 1.38); topo em 0.37 -> y_mundo = 1.75 m exato.
	# Topo saliente 1.5 cm à frente da testa (-0.175 vs -0.160) e 1.0 cm atrás da nuca (+0.185 vs +0.175): zero z-fighting.
	_box(st, Vector3(0.0, 0.33, 0.005), Vector3(0.356, 0.08, 0.36), app.hair_color)
	_box(st, Vector3(0.0, 0.20, 0.145), Vector3(0.34, 0.20, 0.06), app.hair_color)

	return _commit_mesh(st, key, &"player_vc", 0.88)


static func get_player_upper_arm_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_uarm_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no ombro (0,0,0), comprimento 0.27 m para baixo (-Y)
	_box(st, Vector3(0.0, -0.135, 0.0), Vector3(0.136, 0.29, 0.148), app.jacket_color.darkened(0.07))

	return _commit_mesh(st, key, &"player_vc", 0.86)


static func get_player_forearm_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_farm_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no cotovelo (0,0,0), antebraço + mão alcançando -0.27 m (degrau >= 1 cm por junta)
	_box(st, Vector3(0.0, -0.095, 0.0), Vector3(0.116, 0.21, 0.128), app.jacket_color.darkened(0.11))
	_box(st, Vector3(0.0, -0.23, 0.0), Vector3(0.096, 0.10, 0.102), app.skin_color)

	return _commit_mesh(st, key, &"player_vc", 0.86)


static func get_player_thigh_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_thigh_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no quadril (y_mundo = 0.80), desce até o joelho (-0.40 m)
	_box(st, Vector3(0.0, -0.20, 0.0), Vector3(0.166, 0.42, 0.176), app.pants_color)

	return _commit_mesh(st, key, &"player_vc", 0.88)


static func get_player_shin_boot_mesh(appearance: AvatarAppearanceData = null) -> ArrayMesh:
	var app: AvatarAppearanceData = appearance if appearance != null else AvatarAppearanceData.create_default()
	var key := StringName("p_shin_" + app.cache_key())
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Pivô no joelho (y_mundo = 0.40), sola da bota exatamente em -0.40 -> y_mundo = 0.00
	_box(st, Vector3(0.0, -0.125, 0.0), Vector3(0.146, 0.27, 0.156), app.pants_color.darkened(0.05))
	_box(st, Vector3(0.0, -0.32, -0.02), Vector3(0.166, 0.16, 0.24), app.boots_color)

	return _commit_mesh(st, key, &"player_vc", 0.88)


## Mantido para compatibilidade legada (corpo rígido único).
static func get_player_body_mesh() -> ArrayMesh:
	if _cache.has(&"player_body"):
		return _cache[&"player_body"]
	var app: AvatarAppearanceData = AvatarAppearanceData.create_default()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_box(st, Vector3(-0.12, 0.08, -0.02), Vector3(0.166, 0.16, 0.24), app.boots_color)
	_box(st, Vector3(0.12, 0.08, -0.02), Vector3(0.166, 0.16, 0.24), app.boots_color)
	_box(st, Vector3(-0.12, 0.48, 0.0), Vector3(0.146, 0.64, 0.16), app.pants_color)
	_box(st, Vector3(0.12, 0.48, 0.0), Vector3(0.146, 0.64, 0.16), app.pants_color)
	_box(st, Vector3(0.0, 1.09, 0.0), Vector3(0.46, 0.58, 0.24), app.jacket_color)
	_box(st, Vector3(-0.30, 1.05, 0.0), Vector3(0.13, 0.50, 0.15), app.jacket_color.darkened(0.08))
	_box(st, Vector3(0.30, 1.05, 0.0), Vector3(0.13, 0.50, 0.15), app.jacket_color.darkened(0.08))
	_box(st, Vector3(0.0, 1.55, 0.0), Vector3(0.32, 0.34, 0.32), app.skin_color)
	_box(st, Vector3(0.0, 1.71, 0.005), Vector3(0.356, 0.08, 0.36), app.hair_color)
	_box(st, Vector3(0.0, 1.58, 0.145), Vector3(0.34, 0.20, 0.06), app.hair_color)
	_box(st, Vector3(-0.07, 1.56, -0.165), Vector3(0.04, 0.05, 0.026), app.eyes_color)
	_box(st, Vector3(0.07, 1.56, -0.165), Vector3(0.04, 0.05, 0.026), app.eyes_color)

	return _commit_mesh(st, &"player_body", &"player_vc", 0.86)


## Mochila de acampamento (pivô local acoplado em %BackpackSlot nas costas do personagem).
static func get_backpack_mesh() -> ArrayMesh:
	if _cache.has(&"backpack"):
		return _cache[&"backpack"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pack_green := Color(0.25, 0.48, 0.32)
	var strap := Color(0.38, 0.26, 0.16)
	var tent_roll := Color(0.86, 0.66, 0.26)

	_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.36, 0.44, 0.20), pack_green)
	_box(st, Vector3(0.0, -0.08, 0.11), Vector3(0.28, 0.18, 0.06), pack_green.darkened(0.10))
	_box(st, Vector3(0.0, 0.27, 0.0), Vector3(0.42, 0.13, 0.13), tent_roll)
	# Tiras recuadas para dentro da largura do bolso (±0.10 vs ±0.14) eliminando faces coplanares em X
	_box(st, Vector3(-0.10, 0.05, 0.108), Vector3(0.04, 0.36, 0.026), strap)
	_box(st, Vector3(0.10, 0.05, 0.108), Vector3(0.04, 0.36, 0.026), strap)

	return _commit_mesh(st, &"backpack", &"player_vc", 0.88)


# ------------------------------------------------------------------------------
# BICICLETA ARTICULADA (quadro, garfo+guidão, rodas com raios, pedivela, pezinho)
# ------------------------------------------------------------------------------

## Quadro, selim, bagageiro e alforjes laterais (pivô em y = 0, centro entre eixos, frente -Z).
static func get_bicycle_frame_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle_frame"):
		return _cache[&"bicycle_frame"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var frame := Color(0.86, 0.35, 0.24)
	var rim := Color(0.76, 0.78, 0.80)
	var saddle := Color(0.24, 0.18, 0.13)
	var bag := Color(0.32, 0.50, 0.35)

	# Tubo superior, tubo inferior diagonal e tubo do selim (raios distintos evitam faces coplanares nas junções)
	_strut(st, Vector3(0.0, 0.74, -0.44), Vector3(0.0, 0.74, 0.20), 0.022, frame)
	_strut(st, Vector3(0.0, 0.72, -0.44), Vector3(0.0, 0.36, 0.06), 0.028, frame)
	_strut(st, Vector3(0.0, 0.36, 0.06), Vector3(0.0, 0.89, 0.22), 0.025, frame)
	# Movimento central
	_box(st, Vector3(0.0, 0.36, 0.06), Vector3(0.11, 0.075, 0.075), rim.darkened(0.2))
	# Selim (topo em y = 0.955 m)
	_box(st, Vector3(0.0, 0.92, 0.23), Vector3(0.18, 0.07, 0.29), saddle)
	# Triângulo traseiro (chainstays e seatstays) até eixo traseiro (0, 0.34, 0.56)
	for sx: float in [-0.06, 0.06]:
		_strut(st, Vector3(sx, 0.36, 0.06), Vector3(sx, 0.34, 0.56), 0.018, frame)
		_strut(st, Vector3(sx * 0.7, 0.74, 0.20), Vector3(sx, 0.34, 0.56), 0.015, frame)
	# Bagageiro traseiro + alforjes nômades
	_box(st, Vector3(0.0, 0.73, 0.55), Vector3(0.24, 0.045, 0.42), rim)
	_strut(st, Vector3(-0.08, 0.72, 0.68), Vector3(-0.06, 0.34, 0.56), 0.014, rim)
	_strut(st, Vector3(0.08, 0.72, 0.68), Vector3(0.06, 0.34, 0.56), 0.014, rim)
	_box(st, Vector3(-0.16, 0.58, 0.58), Vector3(0.12, 0.26, 0.30), bag)
	_box(st, Vector3(0.16, 0.58, 0.58), Vector3(0.12, 0.26, 0.30), bag)

	return _commit_mesh(st, &"bicycle_frame", &"bike_vc", 0.45)


## Garfo dianteiro, mesa, guidão levemente curvado, manoplas, farol e campainha.
## Pivô em ForkPivot = (0.0, 0.72, -0.46) no espaço da bicicleta.
static func get_bicycle_fork_handlebar_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle_fork"):
		return _cache[&"bicycle_fork"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var frame := Color(0.86, 0.35, 0.24)
	var rim := Color(0.76, 0.78, 0.80)
	var grip := Color(0.24, 0.18, 0.13)
	var lamp := Color(0.98, 0.92, 0.65)
	var lamp_body := Color(0.22, 0.23, 0.25)
	var bell := Color(0.92, 0.74, 0.28)

	# Tubo da direção + garfo alcançando o eixo dianteiro (0, -0.38, -0.10)
	_box(st, Vector3(0.0, 0.14, 0.01), Vector3(0.066, 0.34, 0.066), frame)
	_box(st, Vector3(0.0, -0.02, -0.02), Vector3(0.15, 0.05, 0.056), frame)
	for sx: float in [-0.06, 0.06]:
		_strut(st, Vector3(sx, -0.02, -0.02), Vector3(sx, -0.38, -0.10), 0.020, frame)

	# Guidão estilo passeio/nômade levemente recuado para as mãos em (∓0.30, 0.32, 0.07)
	_box(st, Vector3(0.0, 0.32, 0.01), Vector3(0.36, 0.044, 0.044), rim)
	_strut(st, Vector3(-0.17, 0.32, 0.01), Vector3(-0.30, 0.32, 0.07), 0.020, rim)
	_strut(st, Vector3(0.17, 0.32, 0.01), Vector3(0.30, 0.32, 0.07), 0.020, rim)
	# Manoplas de couro
	_box(st, Vector3(-0.29, 0.32, 0.065), Vector3(0.11, 0.06, 0.06), grip)
	_box(st, Vector3(0.29, 0.32, 0.065), Vector3(0.11, 0.06, 0.06), grip)
	# Campainha dourada apoiada sobre o lado direito do guidão (sem face coplanar em Z)
	_box(st, Vector3(0.15, 0.364, 0.010), Vector3(0.056, 0.044, 0.056), bell)
	# Farol retrô apontado para -Z
	_box(st, Vector3(0.0, 0.21, -0.045), Vector3(0.095, 0.095, 0.08), lamp_body)
	_box(st, Vector3(0.0, 0.21, -0.090), Vector3(0.078, 0.078, 0.024), lamp)

	return _commit_mesh(st, &"bicycle_fork", &"bike_vc", 0.45)


## Roda raiada estilizada centrada em (0, 0, 0), raio exato 0.34 m (toca y = 0 com eixo em y = 0.34).
static func get_bicycle_wheel_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle_wheel"):
		return _cache[&"bicycle_wheel"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tire := Color(0.14, 0.15, 0.16)
	var rim := Color(0.76, 0.78, 0.80)
	var spoke := Color(0.56, 0.58, 0.62)
	var valve := Color(0.92, 0.74, 0.26)

	_spoked_wheel(st, Vector3.ZERO, 0.34, 0.265, 0.07, 16, tire, rim, spoke)
	# Marcador discreto de válvula para facilitar a leitura do giro da roda
	_box(st, Vector3(0.0, 0.25, 0.0), Vector3(0.025, 0.045, 0.025), valve)

	return _commit_mesh(st, &"bicycle_wheel", &"bike_vc", 0.50)


## Coroa e braços do pedivela centrados em (0, 0, 0), braços de 0.14 m em oposição (180°).
static func get_bicycle_crank_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle_crank"):
		return _cache[&"bicycle_crank"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var metal := Color(0.70, 0.72, 0.74)
	var dark_metal := Color(0.28, 0.30, 0.33)

	# Coroa direita
	_wheel(st, Vector3(0.065, 0.0, 0.0), 0.10, 0.018, 10, dark_metal, metal)
	# Eixo e braços esquerdo (+Y) / direito (-Y) com folga nítida em Z
	_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.185, 0.030, 0.030), dark_metal)
	_box(st, Vector3(-0.095, 0.07, 0.0), Vector3(0.026, 0.15, 0.040), metal)
	_box(st, Vector3(0.095, -0.07, 0.0), Vector3(0.026, 0.15, 0.040), metal)

	return _commit_mesh(st, &"bicycle_crank", &"bike_vc", 0.42)


## Pedal plano centrado no pino (0, 0, 0).
static func get_bicycle_pedal_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle_pedal"):
		return _cache[&"bicycle_pedal"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.095, 0.028, 0.105), Color(0.18, 0.19, 0.20))

	return _commit_mesh(st, &"bicycle_pedal", &"bike_vc", 0.65)


## Pezinho articulado (pivô no topo em (0,0,0), desce 0.31 m até o pé de apoio).
static func get_bicycle_kickstand_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle_kickstand"):
		return _cache[&"bicycle_kickstand"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var metal := Color(0.26, 0.28, 0.30)
	_strut(st, Vector3.ZERO, Vector3(0.0, -0.30, 0.0), 0.015, metal)
	_box(st, Vector3(0.0, -0.305, 0.0), Vector3(0.045, 0.02, 0.045), Color(0.14, 0.15, 0.16))

	return _commit_mesh(st, &"bicycle_kickstand", &"bike_vc", 0.55)


## Mantido para compatibilidade legada (bicicleta monolítica).
static func get_bicycle_mesh() -> ArrayMesh:
	if _cache.has(&"bicycle"):
		return _cache[&"bicycle"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tire := Color(0.14, 0.15, 0.16)
	var rim := Color(0.76, 0.78, 0.80)
	var frame := Color(0.86, 0.35, 0.24)
	var saddle := Color(0.24, 0.18, 0.13)
	var bag := Color(0.32, 0.50, 0.35)
	var lamp := Color(0.98, 0.92, 0.65)

	_wheel(st, Vector3(0.0, 0.34, -0.56), 0.34, 0.07, 12, tire, rim)
	_wheel(st, Vector3(0.0, 0.34, 0.56), 0.34, 0.07, 12, tire, rim)
	_box(st, Vector3(0.0, 0.58, 0.0), Vector3(0.052, 0.056, 0.98), frame)
	_box(st, Vector3(0.0, 0.72, -0.05), Vector3(0.046, 0.052, 0.72), frame)
	_box(st, Vector3(-0.055, 0.54, -0.50), Vector3(0.04, 0.44, 0.05), frame)
	_box(st, Vector3(0.055, 0.54, -0.50), Vector3(0.04, 0.44, 0.05), frame)
	_box(st, Vector3(0.0, 0.86, -0.44), Vector3(0.064, 0.36, 0.064), frame)
	_box(st, Vector3(0.0, 1.03, -0.44), Vector3(0.64, 0.05, 0.05), rim)
	_box(st, Vector3(-0.30, 1.03, -0.44), Vector3(0.12, 0.065, 0.065), saddle)
	_box(st, Vector3(0.30, 1.03, -0.44), Vector3(0.12, 0.065, 0.065), saddle)
	_box(st, Vector3(0.0, 0.94, -0.51), Vector3(0.09, 0.09, 0.08), lamp)
	_box(st, Vector3(0.0, 0.74, 0.22), Vector3(0.055, 0.38, 0.055), frame)
	_box(st, Vector3(0.0, 0.94, 0.24), Vector3(0.17, 0.07, 0.28), saddle)
	_box(st, Vector3(-0.06, 0.50, 0.42), Vector3(0.04, 0.36, 0.34), frame)
	_box(st, Vector3(0.06, 0.50, 0.42), Vector3(0.04, 0.36, 0.34), frame)
	_box(st, Vector3(0.0, 0.73, 0.56), Vector3(0.24, 0.05, 0.42), rim)
	_box(st, Vector3(-0.16, 0.58, 0.58), Vector3(0.12, 0.26, 0.30), bag)
	_box(st, Vector3(0.16, 0.58, 0.58), Vector3(0.12, 0.26, 0.30), bag)

	return _commit_mesh(st, &"bicycle", &"bike_vc", 0.45)


## 1º Carro Velho Compacto (4.1 x 1.56 x 1.78 m, pivô y = 0 tocando pneus no chão, frente -Z).
static func get_old_car_mesh() -> ArrayMesh:
	if _cache.has(&"old_car"):
		return _cache[&"old_car"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var body_paint := Color(0.28, 0.56, 0.62)
	var roof_paint := Color(0.92, 0.88, 0.78)
	var bumper := Color(0.28, 0.29, 0.31)
	var glass := Color(0.68, 0.82, 0.90)
	var tire := Color(0.13, 0.14, 0.15)
	var rim := Color(0.76, 0.76, 0.74)
	var headlight := Color(1.0, 0.95, 0.74)
	var taillight := Color(0.86, 0.22, 0.20)
	var rack := Color(0.32, 0.24, 0.17)

	for sx: float in [-0.82, 0.82]:
		for sz: float in [-1.26, 1.26]:
			_wheel(st, Vector3(sx, 0.34, sz), 0.34, 0.22, 12, tire, rim)

	_box(st, Vector3(0.0, 0.62, 0.0), Vector3(1.74, 0.56, 3.96), body_paint)
	_box(st, Vector3(0.0, 0.42, -2.02), Vector3(1.78, 0.22, 0.16), bumper)
	_box(st, Vector3(0.0, 0.42, 2.02), Vector3(1.78, 0.22, 0.16), bumper)
	_box(st, Vector3(0.0, 1.18, 0.24), Vector3(1.56, 0.58, 2.18), roof_paint)
	_box(st, Vector3(0.0, 1.16, -0.86), Vector3(1.42, 0.44, 0.06), glass)
	_box(st, Vector3(0.0, 1.16, 1.34), Vector3(1.42, 0.44, 0.06), glass)
	_box(st, Vector3(-0.79, 1.16, 0.24), Vector3(0.06, 0.42, 1.88), glass)
	_box(st, Vector3(0.79, 1.16, 0.24), Vector3(0.06, 0.42, 1.88), glass)
	_box(st, Vector3(0.0, 1.51, 0.30), Vector3(1.26, 0.07, 1.44), rack)
	_box(st, Vector3(-0.60, 0.68, -1.99), Vector3(0.28, 0.18, 0.06), headlight)
	_box(st, Vector3(0.60, 0.68, -1.99), Vector3(0.28, 0.18, 0.06), headlight)
	_box(st, Vector3(-0.62, 0.68, 1.99), Vector3(0.26, 0.16, 0.06), taillight)
	_box(st, Vector3(0.62, 0.68, 1.99), Vector3(0.26, 0.16, 0.06), taillight)

	return _commit_mesh(st, &"old_car", &"car_vc", 0.34)


## Caixote de madeira amarrado para entregas na garupa da bike e ponto de entrega (pivô y = 0).
static func get_delivery_crate_mesh() -> ArrayMesh:
	if _cache.has(&"delivery_crate"):
		return _cache[&"delivery_crate"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wood := Color(0.68, 0.50, 0.30)
	var trim := Color(0.46, 0.32, 0.18)
	var strap := Color(0.26, 0.44, 0.32)
	var parcel := Color(0.88, 0.80, 0.62)

	_box(st, Vector3(0.0, 0.09, 0.0), Vector3(0.28, 0.18, 0.34), wood)
	_box(st, Vector3(0.0, 0.18, 0.0), Vector3(0.30, 0.032, 0.36), trim)
	_box(st, Vector3(0.0, 0.21, -0.06), Vector3(0.20, 0.07, 0.18), parcel)
	_box(st, Vector3(0.0, 0.12, 0.0), Vector3(0.305, 0.19, 0.045), strap)

	return _commit_mesh(st, &"delivery_crate", &"crate_vc", 0.86)


## Ponto de recebimento de suprimentos na Prainha (palete rústico com placa, pivô y = 0).
static func get_delivery_pallet_mesh() -> ArrayMesh:
	if _cache.has(&"delivery_pallet"):
		return _cache[&"delivery_pallet"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wood := Color(0.50, 0.36, 0.22)
	var slat := Color(0.62, 0.46, 0.28)
	var post := Color(0.36, 0.25, 0.16)
	var sign_col := Color(0.92, 0.82, 0.56)

	_box(st, Vector3(0.0, 0.05, 0.0), Vector3(0.92, 0.10, 0.78), wood)
	_box(st, Vector3(0.0, 0.115, -0.22), Vector3(0.90, 0.03, 0.16), slat)
	_box(st, Vector3(0.0, 0.115, 0.0), Vector3(0.90, 0.03, 0.16), slat)
	_box(st, Vector3(0.0, 0.115, 0.22), Vector3(0.90, 0.03, 0.16), slat)
	_box(st, Vector3(-0.42, 0.55, 0.34), Vector3(0.09, 1.10, 0.09), post)
	_box(st, Vector3(-0.42, 0.96, 0.34), Vector3(0.46, 0.26, 0.06), sign_col)

	return _commit_mesh(st, &"delivery_pallet", &"crate_vc", 0.88)


static func clear_cache() -> void:
	_cache.clear()


static func _commit_mesh(
	st: SurfaceTool, cache_key: StringName, mat_key: StringName, roughness: float
) -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, WorldMaterials.get_vertex_color_material(mat_key, roughness, false))
	_cache[cache_key] = mesh
	return mesh


static func _spoked_wheel(
	st: SurfaceTool,
	center: Vector3,
	outer_r: float,
	inner_r: float,
	width: float,
	sides: int,
	tire_col: Color,
	rim_col: Color,
	spoke_col: Color
) -> void:
	var hw: float = width * 0.5
	var rim_hw: float = width * 0.36
	var step: float = TAU / float(sides)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var sy0: float = sin(a0)
		var cz0: float = cos(a0)
		var sy1: float = sin(a1)
		var cz1: float = cos(a1)

		var ol0: Vector3 = center + Vector3(-hw, sy0 * outer_r, cz0 * outer_r)
		var ol1: Vector3 = center + Vector3(-hw, sy1 * outer_r, cz1 * outer_r)
		var or0: Vector3 = center + Vector3(hw, sy0 * outer_r, cz0 * outer_r)
		var or1: Vector3 = center + Vector3(hw, sy1 * outer_r, cz1 * outer_r)

		var il0: Vector3 = center + Vector3(-rim_hw, sy0 * inner_r, cz0 * inner_r)
		var il1: Vector3 = center + Vector3(-rim_hw, sy1 * inner_r, cz1 * inner_r)
		var ir0: Vector3 = center + Vector3(rim_hw, sy0 * inner_r, cz0 * inner_r)
		var ir1: Vector3 = center + Vector3(rim_hw, sy1 * inner_r, cz1 * inner_r)

		# Banda externa do pneu
		_quad(st, ol0, or0, or1, ol1, tire_col)
		# Parede interna do aro
		_quad(st, il1, ir1, ir0, il0, rim_col.darkened(0.12))
		# Faces laterais do anel pneu+aro
		_quad(st, il0, ol0, ol1, il1, rim_col)
		_quad(st, ir1, or1, or0, ir0, rim_col)

	# Cubo central + 3 pares de raios cruzados para giro nítido
	_box(st, center, Vector3(width * 1.15, 0.075, 0.075), rim_col)
	for k: int in 3:
		var ang: float = float(k) * (PI / 3.0)
		var tip := Vector3(0.0, sin(ang) * (inner_r + 0.01), cos(ang) * (inner_r + 0.01))
		_strut(st, center - tip, center + tip, 0.010, spoke_col)


static func _wheel(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	width: float,
	sides: int,
	tire_col: Color,
	rim_col: Color
) -> void:
	var hw: float = width * 0.5
	var step: float = TAU / float(sides)
	for i: int in sides:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var y0: float = sin(a0) * radius
		var z0: float = cos(a0) * radius
		var y1: float = sin(a1) * radius
		var z1: float = cos(a1) * radius

		var l0: Vector3 = center + Vector3(-hw, y0, z0)
		var l1: Vector3 = center + Vector3(-hw, y1, z1)
		var r0: Vector3 = center + Vector3(hw, y0, z0)
		var r1: Vector3 = center + Vector3(hw, y1, z1)
		var cl: Vector3 = center + Vector3(-hw, 0.0, 0.0)
		var cr: Vector3 = center + Vector3(hw, 0.0, 0.0)

		_tri(st, l0, r0, r1, tire_col)
		_tri(st, l0, r1, l1, tire_col)
		_tri(st, cl, l1, l0, rim_col)
		_tri(st, cr, r0, r1, rim_col)


static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.001:
		return
	var z_axis: Vector3 = dir / length
	var up_ref: Vector3 = Vector3.UP if absf(z_axis.y) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = up_ref.cross(z_axis).normalized() * radius
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized() * radius

	var a0: Vector3 = a - x_axis - y_axis
	var a1: Vector3 = a + x_axis - y_axis
	var a2: Vector3 = a + x_axis + y_axis
	var a3: Vector3 = a - x_axis + y_axis

	var b0: Vector3 = b - x_axis - y_axis
	var b1: Vector3 = b + x_axis - y_axis
	var b2: Vector3 = b + x_axis + y_axis
	var b3: Vector3 = b - x_axis + y_axis

	_quad(st, a0, a1, b1, b0, color)
	_quad(st, a1, a2, b2, b1, color.darkened(0.05))
	_quad(st, a2, a3, b3, b2, color.lightened(0.04))
	_quad(st, a3, a0, b0, b3, color.darkened(0.05))


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var p000: Vector3 = center + Vector3(-h.x, -h.y, -h.z)
	var p100: Vector3 = center + Vector3(h.x, -h.y, -h.z)
	var p110: Vector3 = center + Vector3(h.x, h.y, -h.z)
	var p010: Vector3 = center + Vector3(-h.x, h.y, -h.z)
	var p001: Vector3 = center + Vector3(-h.x, -h.y, h.z)
	var p101: Vector3 = center + Vector3(h.x, -h.y, h.z)
	var p111: Vector3 = center + Vector3(h.x, h.y, h.z)
	var p011: Vector3 = center + Vector3(-h.x, h.y, h.z)

	_quad(st, p100, p000, p010, p110, color)
	_quad(st, p001, p101, p111, p011, color)
	_quad(st, p000, p001, p011, p010, color.darkened(0.05))
	_quad(st, p101, p100, p110, p111, color.darkened(0.05))
	_quad(st, p011, p111, p110, p010, color.lightened(0.06))
	_quad(st, p000, p100, p101, p001, color.darkened(0.10))


static func _quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color
) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(c)
	st.set_color(color)
	st.add_vertex(b)
