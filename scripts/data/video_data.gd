class_name VideoData
extends Resource
## Registro de um vídeo editado e publicado no VibeTube com suas métricas probabilísticas.

@export var video_id: StringName = &""
@export var title: String = ""
@export var day_published: int = 1
@export var clip_count: int = 2
@export var video_score: float = 0.0
@export var tags: Array[StringName] = []
@export var went_viral: bool = false
@export var target_views: int = 0
@export var current_views: int = 0
@export var conversion_rate: float = 0.01
@export var target_subscribers: int = 0
@export var current_subscribers: int = 0
@export var rpm_per_1k: float = 2.2
@export var total_revenue_paid: int = 0
@export var days_processed: int = 0


func to_dict() -> Dictionary[String, Variant]:
	var tag_strs: Array[String] = []
	for t: StringName in tags:
		tag_strs.append(String(t))
	var out: Dictionary[String, Variant] = {
		"video_id": String(video_id),
		"title": title,
		"day_published": day_published,
		"clip_count": clip_count,
		"video_score": video_score,
		"tags": tag_strs,
		"went_viral": went_viral,
		"target_views": target_views,
		"current_views": current_views,
		"conversion_rate": conversion_rate,
		"target_subscribers": target_subscribers,
		"current_subscribers": current_subscribers,
		"rpm_per_1k": rpm_per_1k,
		"total_revenue_paid": total_revenue_paid,
		"days_processed": days_processed,
	}
	return out


static func from_dict(data: Dictionary) -> VideoData:
	var v := VideoData.new()
	v.video_id = StringName(String(data.get("video_id", "")))
	v.title = String(data.get("title", "Vlog Nômade"))
	v.day_published = maxi(1, int(data.get("day_published", 1)))
	v.clip_count = maxi(1, int(data.get("clip_count", 2)))
	v.video_score = maxf(0.0, float(data.get("video_score", 0.0)))
	v.went_viral = bool(data.get("went_viral", false))
	v.target_views = maxi(0, int(data.get("target_views", 0)))
	v.current_views = maxi(0, int(data.get("current_views", 0)))
	v.conversion_rate = clampf(float(data.get("conversion_rate", 0.01)), 0.0005, 0.15)
	v.target_subscribers = maxi(0, int(data.get("target_subscribers", 0)))
	v.current_subscribers = maxi(0, int(data.get("current_subscribers", 0)))
	v.rpm_per_1k = maxf(0.5, float(data.get("rpm_per_1k", 2.2)))
	v.total_revenue_paid = maxi(0, int(data.get("total_revenue_paid", 0)))
	v.days_processed = maxi(0, int(data.get("days_processed", 0)))
	var raw_tags: Variant = data.get("tags", [])
	if raw_tags is Array:
		var arr: Array = raw_tags
		for t: Variant in arr:
			if t is String:
				v.tags.append(StringName(String(t)))
	return v
