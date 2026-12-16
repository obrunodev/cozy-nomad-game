class_name VibeTubeSimulator
extends RefCounted
## Motor probabilístico puro do VibeTube (100% testável headless com seed fixa).
## Modela VideoScore, estilos de edição, tendências diárias, pedidos, comentários reativos, marcos e resumo matinal.

const MIN_CLIPS_PER_VIDEO: int = 2
const MAX_CLIPS_PER_VIDEO: int = 4
const EDIT_ENERGY_COST: float = 15.0
const PAYOUT_CURVE: Array[float] = [0.42, 0.26, 0.15, 0.10, 0.07]
const MAX_HISTORY_DAYS: int = 14

const STYLE_BALANCED: StringName = &"balanced"
const STYLE_ASMR: StringName = &"asmr"
const STYLE_ADVENTURE: StringName = &"adventure"

const STYLE_LABELS: Dictionary[StringName, String] = {
	&"balanced": "Vlog Raiz",
	&"asmr": "ASMR",
	&"adventure": "Aventura",
}

var subscribers: int = 0
var total_views: int = 0
var total_revenue_earned: int = 0
var clips: Array[ClipData] = []
var published_videos: Array[VideoData] = []
var visited_spots_featured: Array[StringName] = []

var trends: VibeTubeTrends = VibeTubeTrends.new()
var comments_gen: VibeTubeComments = VibeTubeComments.new()
var milestones: VibeTubeMilestones = VibeTubeMilestones.new()

var daily_history: Array[Dictionary] = []
var pending_morning_summary: Dictionary = {}
var fulfilled_request_days: Array[int] = []
var pending_item_rewards: Array[Dictionary] = []
var last_completed_milestones: Array[Dictionary] = []
var next_clip_seq: int = 1

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_video_seq: int = 1
var _last_payout_day: int = 0


func _init(seed_value: int = 202607) -> void:
	_rng.seed = seed_value
	trends.set_seed(seed_value)


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value
	trends.set_seed(seed_value)


func add_clip(clip: ClipData) -> void:
	if clip != null:
		clips.append(clip)


func get_unused_clips() -> Array[ClipData]:
	var out: Array[ClipData] = []
	for c: ClipData in clips:
		if not c.used_in_video:
			out.append(c)
	return out


static func normalize_style(style: StringName) -> StringName:
	if style == STYLE_ASMR or style == STYLE_ADVENTURE or style == STYLE_BALANCED:
		return style
	if style == &"vlog":
		return STYLE_BALANCED
	return STYLE_BALANCED


static func get_style_label(style: StringName) -> String:
	return String(STYLE_LABELS.get(normalize_style(style), "Vlog Raiz"))


## Calcula a pontuação do vídeo somando clipes específicos, variedade de tags, raridade e conforto.
func compute_video_score(selected_clips: Array[ClipData], presentation_bonus: float = 1.0) -> float:
	if selected_clips.is_empty():
		return 0.0

	var raw_points: float = 0.0
	var unique_tags: Array[StringName] = []
	var has_rare_event: bool = false
	var novel_spots: int = 0
	var seen_spots_here: Array[StringName] = []

	for c: ClipData in selected_clips:
		raw_points += maxf(c.base_points, 1.0)
		if c.has_rare_night_event:
			has_rare_event = true
		for t: StringName in c.tags:
			if not unique_tags.has(t):
				unique_tags.append(t)
		if not c.scenic_spot_id.is_empty() and not seen_spots_here.has(c.scenic_spot_id):
			seen_spots_here.append(c.scenic_spot_id)
			if not visited_spots_featured.has(c.scenic_spot_id):
				novel_spots += 1

	var variety_mult: float = 1.0 + minf(float(unique_tags.size()) * 0.055, 0.44)
	var rarity_bonus: float = 34.0 if has_rare_event else 0.0
	var novelty_bonus: float = float(novel_spots) * 14.0
	var count_bonus: float = float(clampi(selected_clips.size(), 1, MAX_CLIPS_PER_VIDEO) - 1) * 6.0

	var total_score: float = (raw_points + rarity_bonus + novelty_bonus + count_bonus) * variety_mult * clampf(presentation_bonus, 0.75, 1.35)
	return maxf(total_score, 5.0)


## Probabilidade realista de viralizar: cresce em sigmoide com VideoScore, mas nunca é 0% nem 100%.
func viral_probability(video_score: float) -> float:
	var x: float = (video_score - 108.0) / 26.0
	var sig: float = 1.0 / (1.0 + exp(-x))
	return clampf(0.03 + sig * 0.69, 0.03, 0.72)


## Simula e publica um vídeo com suporte a estilo, tendência em alta, pedido de inscrito, comentários e marcos.
func publish_video(
	title: String,
	selected_clips: Array[ClipData],
	day_published: int,
	has_signal: bool,
	needs: NeedsSimulator = null,
	style: StringName = &"balanced",
	active_trend_tag: StringName = &"",
	comfort_ratio: float = -1.0
) -> VideoData:
	if not has_signal:
		return null
	if selected_clips.size() < MIN_CLIPS_PER_VIDEO or selected_clips.size() > MAX_CLIPS_PER_VIDEO:
		return null
	if needs != null and not needs.can_edit_video():
		return null

	var resolved_comfort: float = (
		clampf(comfort_ratio, 0.0, 1.0)
		if comfort_ratio >= 0.0
		else (clampf(needs.comfort / NeedsSimulator.MAX_VALUE, 0.0, 1.0) if needs != null else 0.8)
	)
	var pres_bonus: float = needs.video_presentation_bonus() if needs != null else 1.0
	var clean_style: StringName = normalize_style(style)
	var eff_trend: StringName = active_trend_tag
	if eff_trend.is_empty():
		eff_trend = trends.get_trend_tag(day_published)

	var score: float = compute_video_score(selected_clips, pres_bonus)
	var video: VideoData = simulate_video_metrics(
		title, selected_clips, score, day_published, clean_style, eff_trend, resolved_comfort
	)

	var req_data: Dictionary = {}
	if not fulfilled_request_days.has(day_published) and trends.matches_request(video.tags, video.scenic_spot_ids, day_published):
		fulfilled_request_days.append(day_published)
		req_data = trends.get_daily_request(day_published)
		var bonus_subs: int = maxi(0, int(req_data.get("bonus_subs", 20)))
		video.fulfilled_request = true
		video.request_author = String(req_data.get("author", ""))
		video.target_subscribers += bonus_subs
		video.current_subscribers += bonus_subs
		subscribers += bonus_subs

	video.comments = comments_gen.generate_comments(video, _rng, resolved_comfort, req_data)

	for c: ClipData in selected_clips:
		c.used_in_video = true
		if not c.scenic_spot_id.is_empty() and not visited_spots_featured.has(c.scenic_spot_id):
			visited_spots_featured.append(c.scenic_spot_id)

	if needs != null:
		needs.spend_energy(EDIT_ENERGY_COST)

	published_videos.append(video)

	# Avalia marcos e propostas de permuta desbloqueadas/concluídas
	last_completed_milestones = milestones.evaluate_published_video(video.tags, subscribers)
	for ms: Dictionary in last_completed_milestones:
		var r_money: int = maxi(0, int(ms.get("reward_money", 0)))
		if r_money > 0 and needs != null:
			needs.add_money(r_money)
		var r_cosmetic: StringName = ms.get("reward_cosmetic_id", &"") as StringName
		var ms_title: String = String(ms.get("title", ""))
		if not r_cosmetic.is_empty():
			pending_item_rewards.append({"item_id": r_cosmetic, "qty": 1, "is_cosmetic": true, "title": ms_title})
		var r_item: StringName = ms.get("reward_item_id", &"") as StringName
		var r_qty: int = maxi(1, int(ms.get("reward_item_qty", 1)))
		if not r_item.is_empty() and r_item != r_cosmetic:
			pending_item_rewards.append({"item_id": r_item, "qty": r_qty, "is_cosmetic": false, "title": ms_title})
		Events.vibetube_milestone_completed.emit(ms["id"] as StringName, r_money, r_item)

	Events.video_published.emit(video.video_id)
	return video


## Fórmula probabilística pura de views, viralização, conversão variável views->inscritos, estilo e tendência.
func simulate_video_metrics(
	title: String,
	selected_clips: Array[ClipData],
	video_score: float,
	day_published: int,
	style: StringName = &"balanced",
	active_trend_tag: StringName = &"",
	comfort_ratio: float = 0.8
) -> VideoData:
	var clean_style: StringName = normalize_style(style)
	var v := VideoData.new()
	v.video_id = StringName("vid_%d" % _next_video_seq)
	_next_video_seq += 1
	v.title = title if not title.strip_edges().is_empty() else "Diário Nômade #%d" % (_next_video_seq - 1)
	v.day_published = day_published
	v.clip_count = selected_clips.size()
	v.video_score = video_score
	v.style = clean_style
	v.comfort_ratio = clampf(comfort_ratio, 0.0, 1.0)

	var best_thumb_pts: float = -1.0
	for c: ClipData in selected_clips:
		if c.framing_bonus > 1.05:
			v.framing_perfect = true
		if not c.scenic_spot_id.is_empty() and not v.scenic_spot_ids.has(c.scenic_spot_id):
			v.scenic_spot_ids.append(c.scenic_spot_id)
		if not c.thumbnail_path.is_empty() and ThumbnailCache.is_valid_thumbnail_path(c.thumbnail_path):
			if c.base_points > best_thumb_pts:
				best_thumb_pts = c.base_points
				v.thumbnail_path = c.thumbnail_path
		for t: StringName in c.tags:
			if not v.tags.has(t):
				v.tags.append(t)

	var v_prob: float = viral_probability(video_score)
	if clean_style == STYLE_ASMR:
		v_prob = clampf(v_prob * 0.78, 0.02, 0.65)
	elif clean_style == STYLE_ADVENTURE:
		v_prob = clampf(v_prob * 1.45 + 0.08, 0.05, 0.86)

	v.matched_trend = VibeTubeTrends.tags_match_trend(v.tags, active_trend_tag)
	if v.matched_trend:
		v_prob = clampf(v_prob * 1.30 + 0.05, 0.03, 0.90)

	v.went_viral = _rng.randf() < v_prob

	var sub_base: float = float(subscribers) * _rng.randf_range(0.45, 1.35)
	if v.went_viral:
		var log_factor: float = exp(_rng.randf_range(0.0, 2.35))
		var viral_views: float = (12000.0 + video_score * 160.0) * log_factor + sub_base
		v.target_views = maxi(10000, int(roundf(viral_views)))
	else:
		var organic: float = (90.0 + video_score * 11.5) * _rng.randf_range(0.55, 1.85) + sub_base
		v.target_views = maxi(60, int(roundf(organic)))

	if clean_style == STYLE_ASMR:
		v.target_views = maxi(45, int(roundf(float(v.target_views) * 0.68)))
	elif clean_style == STYLE_ADVENTURE:
		v.target_views = maxi(90, int(roundf(float(v.target_views) * 1.38)))
	if v.matched_trend:
		v.target_views = maxi(60, int(roundf(float(v.target_views) * 1.15)))

	var affinity_roll: float = _rng.randf()
	var conv: float = 0.008
	if v.went_viral:
		if affinity_roll < 0.45:
			conv = _rng.randf_range(0.0008, 0.0032)
		elif affinity_roll < 0.80:
			conv = _rng.randf_range(0.0050, 0.0180)
		else:
			conv = _rng.randf_range(0.0250, 0.0580)
	else:
		if affinity_roll < 0.35:
			conv = _rng.randf_range(0.0020, 0.0090)
		elif affinity_roll < 0.78:
			conv = _rng.randf_range(0.0100, 0.0280)
		else:
			conv = _rng.randf_range(0.0300, 0.0620)

	if clean_style == STYLE_ASMR:
		var asmr_cozy_synergy: float = 1.15 if (
			v.tags.has(&"rain") or v.tags.has(&"cozy_shelter_rain") or v.tags.has(&"night_vibe") or v.tags.has(&"campfire_cooking")
		) else 1.0
		conv = clampf(conv * 2.10 * asmr_cozy_synergy, 0.0012, 0.1200)
	elif clean_style == STYLE_ADVENTURE:
		conv = clampf(conv * 0.52, 0.0005, 0.0360)
	else:
		conv = clampf(conv, 0.0008, 0.0650)

	v.conversion_rate = conv
	v.target_subscribers = maxi(1, int(roundf(float(v.target_views) * v.conversion_rate)))

	var channel_tier_rpm: float = clampf(1.8 + float(subscribers) / 25000.0, 1.8, 4.2)
	v.rpm_per_1k = channel_tier_rpm * _rng.randf_range(0.85, 1.20)
	return v


## Processa 1 dia de monetização gradual, atualiza histórico de 7 dias e gera Resumo da Manhã.
func process_daily_payout(needs: NeedsSimulator = null, summary_day: int = -1) -> int:
	var paid_today: int = 0
	var day_views: int = 0
	var day_subs: int = 0
	var highlight_video: VideoData = null
	var best_delta_views: int = -1

	for v: VideoData in published_videos:
		if v.days_processed >= PAYOUT_CURVE.size():
			continue
		var frac: float = PAYOUT_CURVE[v.days_processed]
		var is_last: bool = v.days_processed == PAYOUT_CURVE.size() - 1

		var delta_views: int = (
			maxi(0, v.target_views - v.current_views)
			if is_last
			else int(roundf(float(v.target_views) * frac))
		)
		var delta_subs: int = (
			maxi(0, v.target_subscribers - v.current_subscribers)
			if is_last
			else int(roundf(float(v.target_subscribers) * frac))
		)

		v.current_views += delta_views
		v.current_subscribers += delta_subs
		v.days_processed += 1

		total_views += delta_views
		subscribers += delta_subs
		day_views += delta_views
		day_subs += delta_subs

		if delta_views > best_delta_views or (v.went_viral and (highlight_video == null or not highlight_video.went_viral)):
			best_delta_views = delta_views
			highlight_video = v

		var expected_total_rev: int = int(floorf((float(v.current_views) / 1000.0) * v.rpm_per_1k))
		if v.current_views >= 250 and expected_total_rev < 1:
			expected_total_rev = 1
		var delta_rev: int = maxi(0, expected_total_rev - v.total_revenue_paid)
		if delta_rev > 0:
			v.total_revenue_paid += delta_rev
			total_revenue_earned += delta_rev
			paid_today += delta_rev

	if paid_today > 0 and needs != null:
		needs.add_money(paid_today)

	milestones.sync_subscribers(subscribers)

	var hist_day: int = summary_day if summary_day > 0 else (_last_payout_day + 1)
	_last_payout_day = hist_day
	_record_daily_history(hist_day, day_views, day_subs, paid_today)

	if highlight_video == null and not published_videos.is_empty():
		highlight_video = published_videos[published_videos.size() - 1]

	var has_activity: bool = (not published_videos.is_empty()) or day_views > 0 or day_subs > 0 or paid_today > 0
	var c_author: String = ""
	var c_text: String = ""
	if highlight_video != null and not highlight_video.comments.is_empty():
		var top_cm: Dictionary = highlight_video.comments[0]
		c_author = String(top_cm.get("author", ""))
		c_text = String(top_cm.get("text", ""))

	pending_morning_summary = _sanitize_summary_dict({
		"day": hist_day,
		"views_gained": day_views,
		"subs_gained": day_subs,
		"revenue_gained": paid_today,
		"highlight_video_title": highlight_video.title if highlight_video != null else "",
		"highlight_went_viral": highlight_video.went_viral if highlight_video != null else false,
		"highlight_comment_author": c_author,
		"highlight_comment_text": c_text,
		"unseen": has_activity,
	})
	if has_activity:
		Events.morning_summary_ready.emit(pending_morning_summary.duplicate(true))
	return paid_today


func has_unseen_morning_summary() -> bool:
	return bool(pending_morning_summary.get("unseen", false))


func mark_morning_summary_seen() -> void:
	if not pending_morning_summary.is_empty():
		pending_morning_summary["unseen"] = false


func get_recent_daily_history(days_count: int = 7) -> Array[Dictionary]:
	var count: int = clampi(days_count, 1, MAX_HISTORY_DAYS)
	var out: Array[Dictionary] = []
	var start_idx: int = maxi(0, daily_history.size() - count)
	for i: int in range(start_idx, daily_history.size()):
		out.append(daily_history[i].duplicate(true))
	return out


func is_request_fulfilled_on_day(day: int) -> bool:
	return fulfilled_request_days.has(day)


## Entrega itens e cosméticos de permuta pendentes quando existirem no catálogo da loja/guarda-roupa.
func deliver_pending_rewards(
	inventory: Inventory, shop: ShopSystem = null, cosmetic_unlock_cb: Callable = Callable()
) -> Array[StringName]:
	var delivered: Array[StringName] = []
	if inventory == null or pending_item_rewards.is_empty():
		return delivered
	var remaining: Array[Dictionary] = []
	for entry: Dictionary in pending_item_rewards:
		var item_id: StringName = entry.get("item_id", &"") as StringName
		var qty: int = maxi(1, int(entry.get("qty", 1)))
		var is_cosmetic: bool = bool(entry.get("is_cosmetic", false)) or AvatarCosmeticsHelper.is_cosmetic_id(item_id)
		if is_cosmetic:
			if cosmetic_unlock_cb.is_valid():
				cosmetic_unlock_cb.call(item_id)
			delivered.append(item_id)
			continue
		var known_in_shop: bool = shop != null and shop.get_item(item_id) != null
		if known_in_shop and inventory.free_units() >= qty:
			if inventory.add_item(item_id, qty):
				delivered.append(item_id)
				continue
		# Mantém desacoplado caso recompensas futuras (ex.: 5K) ainda não tenham item físico
		if not known_in_shop:
			delivered.append(item_id)
		else:
			remaining.append(entry)
	pending_item_rewards = remaining
	return delivered


func get_active_thumbnail_paths() -> Array[String]:
	var out: Array[String] = []
	for c: ClipData in clips:
		if not c.thumbnail_path.is_empty() and not out.has(c.thumbnail_path):
			out.append(c.thumbnail_path)
	for v: VideoData in published_videos:
		if not v.thumbnail_path.is_empty() and not out.has(v.thumbnail_path):
			out.append(v.thumbnail_path)
	return out


func to_dict() -> Dictionary[String, Variant]:
	var clip_arr: Array[Dictionary] = []
	for c: ClipData in clips:
		clip_arr.append(c.to_dict())
	var vid_arr: Array[Dictionary] = []
	for v: VideoData in published_videos:
		vid_arr.append(v.to_dict())
	var spot_arr: Array[String] = []
	for s: StringName in visited_spots_featured:
		spot_arr.append(String(s))
	var hist_arr: Array[Dictionary] = []
	for h: Dictionary in daily_history:
		hist_arr.append(h.duplicate(true))
	var req_days_out: Array[int] = []
	for d: int in fulfilled_request_days:
		req_days_out.append(d)
	var rew_out: Array[Dictionary] = []
	for r: Dictionary in pending_item_rewards:
		rew_out.append({"item_id": String(r.get("item_id", "")), "qty": maxi(1, int(r.get("qty", 1))), "is_cosmetic": bool(r.get("is_cosmetic", false)), "title": String(r.get("title", ""))})

	var out: Dictionary[String, Variant] = {
		"subscribers": subscribers,
		"total_views": total_views,
		"total_revenue_earned": total_revenue_earned,
		"published_count": published_videos.size(),
		"next_video_seq": _next_video_seq,
		"next_clip_seq": next_clip_seq,
		"last_payout_day": _last_payout_day,
		"trends_seed": trends.base_seed,
		"visited_spots_featured": spot_arr,
		"clips": clip_arr,
		"videos": vid_arr,
		"milestones": milestones.to_dict(),
		"daily_history": hist_arr,
		"pending_morning_summary": pending_morning_summary.duplicate(true),
		"fulfilled_request_days": req_days_out,
		"pending_item_rewards": rew_out,
	}
	return out


func from_dict(data: Dictionary) -> void:
	subscribers = maxi(0, int(data.get("subscribers", 0)))
	total_views = maxi(0, int(data.get("total_views", 0)))
	total_revenue_earned = maxi(0, int(data.get("total_revenue_earned", 0)))
	_next_video_seq = maxi(1, int(data.get("next_video_seq", 1)))
	next_clip_seq = maxi(1, int(data.get("next_clip_seq", 1)))
	_last_payout_day = maxi(0, int(data.get("last_payout_day", 0)))
	if data.has("trends_seed"):
		trends.set_seed(maxi(1, int(data.get("trends_seed", VibeTubeTrends.DEFAULT_SEED))))

	clips.clear()
	published_videos.clear()
	visited_spots_featured.clear()
	daily_history.clear()
	fulfilled_request_days.clear()
	pending_item_rewards.clear()
	pending_morning_summary.clear()

	var raw_spots: Variant = data.get("visited_spots_featured", [])
	if raw_spots is Array:
		for s: Variant in (raw_spots as Array):
			if s is String:
				visited_spots_featured.append(StringName(String(s)))

	var max_clip_num: int = 0
	var raw_clips: Variant = data.get("clips", [])
	if raw_clips is Array:
		for item: Variant in (raw_clips as Array):
			if item is Dictionary:
				var c: ClipData = ClipData.from_dict(item as Dictionary)
				clips.append(c)
				var cid_str: String = String(c.clip_id)
				if cid_str.begins_with("clip_"):
					var num: int = cid_str.substr(5).to_int()
					max_clip_num = maxi(max_clip_num, num)
	next_clip_seq = maxi(next_clip_seq, max_clip_num + 1)

	var raw_vids: Variant = data.get("videos", [])
	if raw_vids is Array:
		for item: Variant in (raw_vids as Array):
			if item is Dictionary:
				published_videos.append(VideoData.from_dict(item as Dictionary))

	var raw_ms: Variant = data.get("milestones", null)
	if raw_ms is Dictionary:
		milestones.from_dict(raw_ms as Dictionary)
	else:
		milestones.reset()
	milestones.sync_subscribers(subscribers)

	var raw_hist: Variant = data.get("daily_history", [])
	if raw_hist is Array:
		for item: Variant in (raw_hist as Array):
			if item is Dictionary:
				var hd: Dictionary = item as Dictionary
				daily_history.append({
					"day": maxi(1, int(hd.get("day", 1))),
					"views": maxi(0, int(hd.get("views", 0))),
					"subscribers": maxi(0, int(hd.get("subscribers", 0))),
					"revenue": maxi(0, int(hd.get("revenue", 0))),
				})

	var raw_sum: Variant = data.get("pending_morning_summary", null)
	if raw_sum is Dictionary and not (raw_sum as Dictionary).is_empty():
		pending_morning_summary = _sanitize_summary_dict(raw_sum as Dictionary)

	var raw_req_days: Variant = data.get("fulfilled_request_days", [])
	if raw_req_days is Array:
		for d_val: Variant in (raw_req_days as Array):
			var d_int: int = int(d_val)
			if d_int >= 1 and not fulfilled_request_days.has(d_int):
				fulfilled_request_days.append(d_int)

	var raw_rews: Variant = data.get("pending_item_rewards", [])
	if raw_rews is Array:
		for item: Variant in (raw_rews as Array):
			if item is Dictionary:
				var rd: Dictionary = item as Dictionary
				var iid: StringName = StringName(String(rd.get("item_id", "")))
				if not iid.is_empty():
					pending_item_rewards.append({"item_id": iid, "qty": maxi(1, int(rd.get("qty", 1))), "is_cosmetic": bool(rd.get("is_cosmetic", false)), "title": String(rd.get("title", ""))})


func _sanitize_summary_dict(sd: Dictionary) -> Dictionary:
	return {
		"day": maxi(1, int(sd.get("day", 1))),
		"views_gained": maxi(0, int(sd.get("views_gained", 0))),
		"subs_gained": maxi(0, int(sd.get("subs_gained", 0))),
		"revenue_gained": maxi(0, int(sd.get("revenue_gained", 0))),
		"highlight_video_title": String(sd.get("highlight_video_title", "")),
		"highlight_went_viral": bool(sd.get("highlight_went_viral", false)),
		"highlight_comment_author": String(sd.get("highlight_comment_author", "")),
		"highlight_comment_text": String(sd.get("highlight_comment_text", "")),
		"unseen": bool(sd.get("unseen", false)),
	}


func _record_daily_history(day_num: int, views_val: int, subs_val: int, rev_val: int) -> void:
	if not daily_history.is_empty():
		var last_idx: int = daily_history.size() - 1
		if int(daily_history[last_idx].get("day", 0)) == day_num:
			daily_history[last_idx]["views"] = int(daily_history[last_idx]["views"]) + views_val
			daily_history[last_idx]["subscribers"] = int(daily_history[last_idx]["subscribers"]) + subs_val
			daily_history[last_idx]["revenue"] = int(daily_history[last_idx]["revenue"]) + rev_val
			return
	daily_history.append({
		"day": day_num,
		"views": views_val,
		"subscribers": subs_val,
		"revenue": rev_val,
	})
	while daily_history.size() > MAX_HISTORY_DAYS:
		daily_history.pop_front()
