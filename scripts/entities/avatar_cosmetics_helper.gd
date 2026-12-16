class_name AvatarCosmeticsHelper
extends RefCounted
## Catálogo de cosméticos (chapéus, jaquetas, capa de chuva, mochilas, cores) e sincronização de layers no PlayerAvatarRig.

const HAT_SPECS: Array[Dictionary] = [
	{"id": &"none", "slot": &"hat", "name": "Sem Chapéu", "price": 0, "unlock": &"starter", "color": Color(0.8, 0.8, 0.8)},
	{"id": &"trail_cap", "slot": &"hat", "name": "Boné de Trilha", "price": 40, "unlock": &"shop", "color": Color(0.24, 0.44, 0.30)},
	{"id": &"nomad_beanie", "slot": &"hat", "name": "Gorro Nômade", "price": 45, "unlock": &"shop", "color": Color(0.74, 0.30, 0.24)},
	{"id": &"explorer_hat", "slot": &"hat", "name": "Chapéu de Explorador", "price": 65, "unlock": &"shop", "color": Color(0.70, 0.60, 0.42)},
	{"id": &"vibetube_cap", "slot": &"hat", "name": "Boné VibeTube ★", "price": 0, "unlock": &"milestone_500", "color": Color(0.92, 0.30, 0.26)},
]

const OUTFIT_SPECS: Array[Dictionary] = [
	{"id": &"nomad_starter", "slot": &"outfit", "name": "Jaqueta Laranja Nômade", "price": 0, "unlock": &"starter", "color": Color(0.84, 0.45, 0.24)},
	{"id": &"forest_green", "slot": &"outfit", "name": "Jaqueta Verde Floresta", "price": 50, "unlock": &"shop", "color": Color(0.24, 0.48, 0.32)},
	{"id": &"serra_blue", "slot": &"outfit", "name": "Jaqueta Azul Serra", "price": 50, "unlock": &"shop", "color": Color(0.26, 0.46, 0.68)},
	{"id": &"raincoat_yellow", "slot": &"outfit", "name": "Capa de Chuva (-60% chuva)", "price": 130, "unlock": &"shop", "color": Color(0.95, 0.78, 0.16)},
]

const BACKPACK_SPECS: Array[Dictionary] = [
	{"id": &"starter_pack", "slot": &"backpack", "name": "Mochila Inicial", "price": 0, "unlock": &"starter", "color": Color(0.25, 0.48, 0.32)},
	{"id": &"expedition_olive", "slot": &"backpack", "name": "Mochila Expedição Oliva", "price": 75, "unlock": &"shop", "color": Color(0.24, 0.36, 0.24)},
	{"id": &"mustard_retro", "slot": &"backpack", "name": "Mochila Mostarda Retrô ★", "price": 0, "unlock": &"milestone_100", "color": Color(0.90, 0.66, 0.18)},
]

const HAIR_PRESETS: Array[Dictionary] = [
	{"name": "Castanho", "color": Color(0.24, 0.17, 0.12)},
	{"name": "Preto", "color": Color(0.11, 0.10, 0.11)},
	{"name": "Loiro", "color": Color(0.82, 0.67, 0.34)},
	{"name": "Ruivo", "color": Color(0.72, 0.30, 0.16)},
]

const PANTS_PRESETS: Array[Dictionary] = [
	{"name": "Jeans", "color": Color(0.24, 0.34, 0.48)},
	{"name": "Cáqui", "color": Color(0.56, 0.48, 0.34)},
	{"name": "Musgo", "color": Color(0.24, 0.34, 0.25)},
	{"name": "Grafite", "color": Color(0.20, 0.21, 0.24)},
]

const SKIN_PRESETS: Array[Dictionary] = [
	{"name": "Claro", "color": Color(0.92, 0.77, 0.64)},
	{"name": "Pêssego", "color": Color(0.88, 0.70, 0.56)},
	{"name": "Bronze", "color": Color(0.74, 0.52, 0.36)},
	{"name": "Retinto", "color": Color(0.42, 0.26, 0.18)},
]


static func default_unlocked() -> Array[StringName]:
	return [&"none", &"nomad_starter", &"starter_pack"]


static func all_specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: Dictionary in HAT_SPECS:
		out.append(h)
	for o: Dictionary in OUTFIT_SPECS:
		out.append(o)
	for b: Dictionary in BACKPACK_SPECS:
		out.append(b)
	return out


static func get_spec(cosmetic_id: StringName) -> Dictionary:
	for entry: Dictionary in all_specs():
		if (entry["id"] as StringName) == cosmetic_id:
			return entry
	return {}


static func is_cosmetic_id(cosmetic_id: StringName) -> bool:
	return not get_spec(cosmetic_id).is_empty()


static func unlock_id(unlocked: Array[StringName], cosmetic_id: StringName) -> bool:
	if cosmetic_id.is_empty() or not is_cosmetic_id(cosmetic_id) or unlocked.has(cosmetic_id):
		return false
	unlocked.append(cosmetic_id)
	return true


static func unlock_or_buy(
	cosmetic_id: StringName,
	unlocked: Array[StringName],
	needs: NeedsSimulator,
	price_mult: float = 1.0
) -> Dictionary:
	var spec: Dictionary = get_spec(cosmetic_id)
	if spec.is_empty():
		return {"ok": false, "reason": "Item desconhecido."}
	if unlocked.has(cosmetic_id):
		return {"ok": true, "already_owned": true, "cost": 0, "spec": spec}
	var unlock_src: StringName = spec["unlock"] as StringName
	if unlock_src != &"shop" and unlock_src != &"starter":
		return {"ok": false, "reason": "Exclusivo por permuta do VibeTube!", "spec": spec}
	var base_price: int = int(spec["price"])
	var cost: int = maxi(0, int(roundf(float(base_price) * clampf(price_mult, 0.1, 2.0))))
	if cost > 0 and (needs == null or not needs.try_spend_money(cost)):
		return {"ok": false, "reason": "Saldo insuficiente ($ %d)." % cost, "spec": spec}
	unlocked.append(cosmetic_id)
	return {"ok": true, "already_owned": false, "cost": cost, "spec": spec}


static func equip_cosmetic(app: AvatarAppearanceData, cosmetic_id: StringName) -> bool:
	if app == null:
		return false
	var spec: Dictionary = get_spec(cosmetic_id)
	if spec.is_empty():
		return false
	match spec["slot"] as StringName:
		&"hat":
			app.hat_id = cosmetic_id
			app.hat_color = spec["color"] as Color
		&"outfit":
			app.outfit_id = cosmetic_id
			app.jacket_color = spec["color"] as Color
		&"backpack":
			app.backpack_id = cosmetic_id
		_:
			return false
	return true


## Atualiza chapéu, extras da capa de chuva, mochila e garante herança exata de layers (1ª pessoa limpa + sombra real).
static func apply_cosmetics(rig: PlayerAvatarRig, app: AvatarAppearanceData) -> void:
	if rig == null or app == null:
		return
	var layer_mask: int = PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
	if rig._torso_mi != null:
		layer_mask = rig._torso_mi.layers

	if rig.hair_hat_slot != null:
		var hat_mi: MeshInstance3D = rig.hair_hat_slot.get_node_or_null("PlayerHatMesh") as MeshInstance3D
		if hat_mi == null:
			hat_mi = MeshInstance3D.new()
			hat_mi.name = "PlayerHatMesh"
			rig.hair_hat_slot.add_child(hat_mi)
		hat_mi.layers = layer_mask
		hat_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var hmesh: ArrayMesh = AvatarCosmeticsMeshes.get_hat_mesh(app.hat_id)
		hat_mi.mesh = hmesh
		hat_mi.visible = (hmesh != null)

	if rig.torso_pivot != null:
		var coat_mi: MeshInstance3D = rig.torso_pivot.get_node_or_null("RaincoatExtrasMesh") as MeshInstance3D
		if coat_mi == null:
			coat_mi = MeshInstance3D.new()
			coat_mi.name = "RaincoatExtrasMesh"
			rig.torso_pivot.add_child(coat_mi)
		coat_mi.layers = layer_mask
		coat_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var is_raincoat: bool = app.outfit_id == &"raincoat_yellow"
		if is_raincoat:
			coat_mi.mesh = AvatarCosmeticsMeshes.get_raincoat_extras_mesh()
		coat_mi.visible = is_raincoat

	if rig.backpack_slot != null:
		var pack_mi: MeshInstance3D = rig.backpack_slot.get_node_or_null("StarterBackpack") as MeshInstance3D
		if pack_mi == null and rig.backpack_slot.get_child_count() > 0:
			pack_mi = rig.backpack_slot.get_child(0) as MeshInstance3D
		if pack_mi == null:
			pack_mi = MeshInstance3D.new()
			pack_mi.name = "StarterBackpack"
			rig.backpack_slot.add_child(pack_mi)
		pack_mi.layers = layer_mask
		pack_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		pack_mi.mesh = AvatarCosmeticsMeshes.get_backpack_mesh(app.backpack_id)
