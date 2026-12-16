class_name AvatarAppearanceData
extends Resource
## Configuração modular de aparência, roupas, chapéus e mochilas do avatar.

@export var outfit_id: StringName = &"nomad_starter"
@export var hat_id: StringName = &"none"
@export var hat_color: Color = Color(0.28, 0.44, 0.34)
@export var jacket_color: Color = Color(0.84, 0.45, 0.24)
@export var pants_color: Color = Color(0.24, 0.34, 0.48)
@export var boots_color: Color = Color(0.28, 0.20, 0.14)
@export var skin_color: Color = Color(0.92, 0.77, 0.64)
@export var hair_color: Color = Color(0.24, 0.17, 0.12)
@export var eyes_color: Color = Color(0.12, 0.14, 0.18)
@export var backpack_id: StringName = &"starter_pack"


static func create_default() -> AvatarAppearanceData:
	return AvatarAppearanceData.new()


func get_rain_protection() -> float:
	if outfit_id == &"raincoat_yellow":
		return 0.60
	return 0.0


func cache_key() -> String:
	return "%s_%s_%s_%s_%s_%s_%s_%s_%s" % [
		String(outfit_id),
		String(hat_id),
		hat_color.to_html(false),
		String(backpack_id),
		jacket_color.to_html(false),
		pants_color.to_html(false),
		boots_color.to_html(false),
		skin_color.to_html(false),
		hair_color.to_html(false),
	]


func duplicate_appearance() -> AvatarAppearanceData:
	var copy := AvatarAppearanceData.new()
	copy.outfit_id = outfit_id
	copy.hat_id = hat_id
	copy.hat_color = hat_color
	copy.jacket_color = jacket_color
	copy.pants_color = pants_color
	copy.boots_color = boots_color
	copy.skin_color = skin_color
	copy.hair_color = hair_color
	copy.eyes_color = eyes_color
	copy.backpack_id = backpack_id
	return copy


func to_dict() -> Dictionary[String, Variant]:
	var out: Dictionary[String, Variant] = {
		"outfit_id": String(outfit_id),
		"hat_id": String(hat_id),
		"hat_color": _col_to_arr(hat_color),
		"jacket_color": _col_to_arr(jacket_color),
		"pants_color": _col_to_arr(pants_color),
		"boots_color": _col_to_arr(boots_color),
		"skin_color": _col_to_arr(skin_color),
		"hair_color": _col_to_arr(hair_color),
		"eyes_color": _col_to_arr(eyes_color),
		"backpack_id": String(backpack_id),
	}
	return out


static func from_dict(data: Dictionary) -> AvatarAppearanceData:
	var app := create_default()
	if data.is_empty():
		return app
	var oid: String = String(data.get("outfit_id", String(app.outfit_id)))
	if not oid.is_empty():
		app.outfit_id = StringName(oid)
	var hid: String = String(data.get("hat_id", String(app.hat_id)))
	if not hid.is_empty():
		app.hat_id = StringName(hid)
	var bid: String = String(data.get("backpack_id", String(app.backpack_id)))
	if not bid.is_empty():
		app.backpack_id = StringName(bid)
	app.hat_color = _arr_to_col(data.get("hat_color", null), app.hat_color)
	app.jacket_color = _arr_to_col(data.get("jacket_color", null), app.jacket_color)
	app.pants_color = _arr_to_col(data.get("pants_color", null), app.pants_color)
	app.boots_color = _arr_to_col(data.get("boots_color", null), app.boots_color)
	app.skin_color = _arr_to_col(data.get("skin_color", null), app.skin_color)
	app.hair_color = _arr_to_col(data.get("hair_color", null), app.hair_color)
	app.eyes_color = _arr_to_col(data.get("eyes_color", null), app.eyes_color)
	return app


static func _col_to_arr(c: Color) -> Array[float]:
	return [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001)]


static func _arr_to_col(raw: Variant, fallback: Color) -> Color:
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3:
			return Color(
				clampf(float(arr[0]), 0.0, 1.0),
				clampf(float(arr[1]), 0.0, 1.0),
				clampf(float(arr[2]), 0.0, 1.0)
			)
	return fallback
