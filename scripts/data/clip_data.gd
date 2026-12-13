class_name ClipData
extends Resource
## Registro de um clipe ou foto capturado pelo celular/câmera do jogador.

@export var clip_id: StringName = &""
@export var label: String = ""
@export var day_captured: int = 1
@export var hour_captured: float = 12.0
@export var scenic_spot_id: StringName = &""
@export var tags: Array[StringName] = []
@export var base_points: float = 12.0
@export var has_rare_night_event: bool = false
@export var used_in_video: bool = false
@export var framing_bonus: float = 1.0
@export var thumbnail_path: String = ""


func to_dict() -> Dictionary[String, Variant]:
	var tag_strs: Array[String] = []
	for t: StringName in tags:
		tag_strs.append(String(t))
	var out: Dictionary[String, Variant] = {
		"clip_id": String(clip_id),
		"label": label,
		"day_captured": day_captured,
		"hour_captured": hour_captured,
		"scenic_spot_id": String(scenic_spot_id),
		"tags": tag_strs,
		"base_points": base_points,
		"has_rare_night_event": has_rare_night_event,
		"used_in_video": used_in_video,
		"framing_bonus": framing_bonus,
		"thumbnail_path": thumbnail_path if ThumbnailCache.is_valid_thumbnail_path(thumbnail_path) else "",
	}
	return out


static func from_dict(data: Dictionary) -> ClipData:
	var c := ClipData.new()
	c.clip_id = StringName(String(data.get("clip_id", "")))
	c.label = String(data.get("label", "Clipe"))
	c.day_captured = maxi(1, int(data.get("day_captured", 1)))
	c.hour_captured = float(data.get("hour_captured", 12.0))
	c.scenic_spot_id = StringName(String(data.get("scenic_spot_id", "")))
	c.base_points = maxf(1.0, float(data.get("base_points", 12.0)))
	c.has_rare_night_event = bool(data.get("has_rare_night_event", false))
	c.used_in_video = bool(data.get("used_in_video", false))
	c.framing_bonus = clampf(float(data.get("framing_bonus", 1.0)), 1.0, 2.0)
	var raw_thumb: String = String(data.get("thumbnail_path", ""))
	c.thumbnail_path = raw_thumb if ThumbnailCache.is_valid_thumbnail_path(raw_thumb) else ""
	var raw_tags: Variant = data.get("tags", [])
	if raw_tags is Array:
		var arr: Array = raw_tags
		for t: Variant in arr:
			if t is String:
				c.tags.append(StringName(String(t)))
	return c
