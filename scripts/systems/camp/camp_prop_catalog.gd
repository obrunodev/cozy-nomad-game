class_name CampPropCatalog
extends RefCounted
## Registro declarativo dos equipamentos extras colocáveis e personalizáveis do acampamento (Issue #17).

const SPECS: Array[Dictionary] = [
	{
		"id": &"folding_chair",
		"display_name": "Cadeira Dobrável",
		"price": 55,
		"footprint": Vector3(0.85, 0.95, 0.85),
		"scene_path": "res://scenes/camp/folding_chair.tscn",
		"place_dist": 2.2,
		"max_placed": 1,
		"shop_visible": true,
		"placed_toast": "Cadeira Dobrável montada! ([E] Sentar)",
		"packed_toast": "Cadeira Dobrável recolhida para a mochila.",
	},
	{
		"id": &"camp_lights",
		"display_name": "Varal de Luzinhas",
		"price": 85,
		"footprint": Vector3(2.45, 2.20, 0.55),
		"scene_path": "res://scenes/camp/camp_lights.tscn",
		"place_dist": 2.6,
		"max_placed": 1,
		"shop_visible": true,
		"placed_toast": "Varal de Luzinhas montado! Acende automaticamente à noite.",
		"packed_toast": "Varal de Luzinhas recolhido para a mochila.",
	},
	{
		"id": &"camp_radio",
		"display_name": "Rádio Portátil",
		"price": 110,
		"footprint": Vector3(0.55, 0.50, 0.45),
		"scene_path": "res://scenes/camp/camp_radio.tscn",
		"place_dist": 2.0,
		"max_placed": 1,
		"shop_visible": true,
		"placed_toast": "Rádio Portátil apoiado! ([E] Ligar / Trocar Estação)",
		"packed_toast": "Rádio Portátil recolhido para a mochila.",
	},
	{
		"id": &"camera_tripod",
		"display_name": "Tripé de Celular",
		"price": 140,
		"footprint": Vector3(0.75, 1.50, 0.75),
		"scene_path": "res://scenes/camp/camera_tripod.tscn",
		"place_dist": 2.3,
		"max_placed": 1,
		"shop_visible": true,
		"placed_toast": "Tripé montado! Aponte para a cena e use [E] para gravar Vlog ou Time-Lapse.",
		"packed_toast": "Tripé de Celular recolhido para a mochila.",
	},
	{
		"id": &"vibetube_plaque",
		"display_name": "Placa 1K VibeTube",
		"price": 0,
		"footprint": Vector3(0.65, 1.05, 0.45),
		"scene_path": "res://scenes/camp/vibetube_plaque.tscn",
		"place_dist": 2.1,
		"max_placed": 1,
		"shop_visible": false,
		"placed_toast": "Placa de 1.000 Inscritos exibida no acampamento!",
		"packed_toast": "Placa 1K VibeTube recolhida para a mochila.",
	},
]


static func normalize_id(kind: StringName) -> StringName:
	if kind == &"vibetube_plaque_1k":
		return &"vibetube_plaque"
	return kind


static func is_extra_prop(kind: StringName) -> bool:
	return not get_spec(kind).is_empty()


static func get_spec(kind: StringName) -> Dictionary:
	var norm: StringName = normalize_id(kind)
	for entry: Dictionary in SPECS:
		if (entry["id"] as StringName) == norm:
			return entry
	return {}


static func all_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in SPECS:
		out.append(entry["id"] as StringName)
	return out


static func get_footprint(kind: StringName) -> Vector3:
	var spec: Dictionary = get_spec(kind)
	if spec.is_empty():
		return Vector3(1.0, 1.0, 1.0)
	return spec["footprint"] as Vector3


static func get_display_name(kind: StringName) -> String:
	var spec: Dictionary = get_spec(kind)
	return String(spec.get("display_name", String(kind)))


static func get_place_distance(kind: StringName) -> float:
	var spec: Dictionary = get_spec(kind)
	return float(spec.get("place_dist", 2.4))


static func get_max_placed(kind: StringName) -> int:
	var spec: Dictionary = get_spec(kind)
	return int(spec.get("max_placed", 1))


static func get_ghost_mesh(kind: StringName) -> ArrayMesh:
	match normalize_id(kind):
		&"folding_chair":
			return CampExtraMeshes.get_folding_chair_mesh()
		&"camp_lights":
			return CampExtraMeshes.get_camp_lights_mesh(true)
		&"camp_radio":
			return CampExtraMeshes.get_camp_radio_mesh()
		&"camera_tripod":
			return CampExtraMeshes.get_camera_tripod_mesh()
		&"vibetube_plaque":
			return CampExtraMeshes.get_vibetube_plaque_mesh()
		_:
			return null


static func instantiate_prop(kind: StringName) -> Node3D:
	var spec: Dictionary = get_spec(kind)
	if spec.is_empty():
		return null
	var path: String = String(spec.get("scene_path", ""))
	if path.is_empty():
		return null
	var packed: Resource = ResourceLoader.load(path)
	if packed is PackedScene:
		return (packed as PackedScene).instantiate() as Node3D
	return null


static func create_shop_items() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for entry: Dictionary in SPECS:
		if bool(entry.get("shop_visible", false)):
			out.append(ItemData.make(
				entry["id"] as StringName,
				String(entry["display_name"]),
				ItemData.ItemCategory.EQUIPMENT,
				int(entry["price"])
			))
	return out


static func create_reward_items() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for entry: Dictionary in SPECS:
		if not bool(entry.get("shop_visible", false)):
			out.append(ItemData.make(
				entry["id"] as StringName,
				String(entry["display_name"]),
				ItemData.ItemCategory.EQUIPMENT,
				0
			))
	return out
