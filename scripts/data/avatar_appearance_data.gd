class_name AvatarAppearanceData
extends Resource
## Configuração modular de aparência e roupas do avatar (preparada para customização futura).

@export var outfit_id: StringName = &"nomad_starter"
@export var jacket_color: Color = Color(0.84, 0.45, 0.24)
@export var pants_color: Color = Color(0.24, 0.34, 0.48)
@export var boots_color: Color = Color(0.28, 0.20, 0.14)
@export var skin_color: Color = Color(0.92, 0.77, 0.64)
@export var hair_color: Color = Color(0.24, 0.17, 0.12)
@export var eyes_color: Color = Color(0.12, 0.14, 0.18)
@export var backpack_id: StringName = &"starter_pack"


static func create_default() -> AvatarAppearanceData:
	return AvatarAppearanceData.new()


func cache_key() -> String:
	return "%s_%s_%s_%s_%s_%s" % [
		String(outfit_id),
		jacket_color.to_html(false),
		pants_color.to_html(false),
		boots_color.to_html(false),
		skin_color.to_html(false),
		hair_color.to_html(false),
	]
