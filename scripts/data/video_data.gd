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
@export var style: StringName = &"balanced"
@export var matched_trend: bool = false
@export var fulfilled_request: bool = false
@export var request_author: String = ""
@export var framing_perfect: bool = false
@export var thumbnail_path: String = ""
@export var scenic_spot_ids: Array[StringName] = []
@export var comments: Array[Dictionary] = []
@export var comfort_ratio: float = 0.8


func to_dict() -> Dictionary[String, Variant]:
	var tag_strs: Array[String] = []
	for t: StringName in tags:
		tag_strs.append(String(t))
	var spot_strs: Array[String] = []
	for sid: StringName in scenic_spot_ids:
		spot_strs.append(String(sid))
	var comments_out: Array[Dictionary] = []
	for cm: Dictionary in comments:
		comments_out.append({
			"author": String(cm.get("author", "@Inscrito")),
			"text": String(cm.get("text", "")),
			"likes": maxi(0, int(cm.get("likes", 1))),
			"tag": String(cm.get("tag", "")),
		})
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
		"style": String(style),
		"matched_trend": matched_trend,
		"fulfilled_request": fulfilled_request,
		"request_author": request_author,
		"framing_perfect": framing_perfect,
		"thumbnail_path": thumbnail_path if ThumbnailCache.is_valid_thumbnail_path(thumbnail_path) else "",
		"scenic_spot_ids": spot_strs,
		"comments": comments_out,
		"comfort_ratio": comfort_ratio,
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
	var raw_style: String = String(data.get("style", "balanced"))
	v.style = StringName(raw_style) if raw_style in ["balanced", "asmr", "adventure"] else &"balanced"
	v.matched_trend = bool(data.get("matched_trend", false))
	v.fulfilled_request = bool(data.get("fulfilled_request", false))
	v.request_author = String(data.get("request_author", ""))
	v.framing_perfect = bool(data.get("framing_perfect", false))
	var raw_thumb: String = String(data.get("thumbnail_path", ""))
	v.thumbnail_path = raw_thumb if ThumbnailCache.is_valid_thumbnail_path(raw_thumb) else ""
	v.comfort_ratio = clampf(float(data.get("comfort_ratio", 0.8)), 0.0, 1.0)

	var raw_tags: Variant = data.get("tags", [])
	if raw_tags is Array:
		for t: Variant in (raw_tags as Array):
			if t is String:
				v.tags.append(StringName(String(t)))

	var raw_spots: Variant = data.get("scenic_spot_ids", [])
	if raw_spots is Array:
		for s: Variant in (raw_spots as Array):
			if s is String:
				v.scenic_spot_ids.append(StringName(String(s)))

	var raw_comments: Variant = data.get("comments", [])
	if raw_comments is Array:
		for item: Variant in (raw_comments as Array):
			if item is Dictionary:
				var cm: Dictionary = item as Dictionary
				var txt: String = String(cm.get("text", ""))
				if not txt.is_empty():
					v.comments.append({
						"author": String(cm.get("author", "@Inscrito")),
						"text": txt,
						"likes": maxi(0, int(cm.get("likes", 1))),
						"tag": String(cm.get("tag", "")),
					})
	return v
