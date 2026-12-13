class_name VibeTubeSimulator
extends RefCounted
## Motor probabilístico puro do VibeTube (100% testável headless com seed fixa).
## Modela VideoScore, probabilidade realista de viralizar, conversão variável views->inscritos e RPM gradual.

const MIN_CLIPS_PER_VIDEO: int = 2
const MAX_CLIPS_PER_VIDEO: int = 4
const EDIT_ENERGY_COST: float = 15.0
const PAYOUT_CURVE: Array[float] = [0.42, 0.26, 0.15, 0.10, 0.07]

var subscribers: int = 0
var total_views: int = 0
var total_revenue_earned: int = 0
var clips: Array[ClipData] = []
var published_videos: Array[VideoData] = []
var visited_spots_featured: Array[StringName] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_video_seq: int = 1


func _init(seed_value: int = 202607) -> void:
	_rng.seed = seed_value


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func add_clip(clip: ClipData) -> void:
	if clip != null:
		clips.append(clip)


func get_unused_clips() -> Array[ClipData]:
	var out: Array[ClipData] = []
	for c: ClipData in clips:
		if not c.used_in_video:
			out.append(c)
	return out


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


## Simula um vídeo com base nos clipes selecionados e registra como publicado.
func publish_video(
	title: String,
	selected_clips: Array[ClipData],
	day_published: int,
	has_signal: bool,
	needs: NeedsSimulator = null
) -> VideoData:
	if not has_signal:
		return null
	if selected_clips.size() < MIN_CLIPS_PER_VIDEO or selected_clips.size() > MAX_CLIPS_PER_VIDEO:
		return null
	if needs != null and not needs.can_edit_video():
		return null

	var pres_bonus: float = needs.video_presentation_bonus() if needs != null else 1.0
	var score: float = compute_video_score(selected_clips, pres_bonus)
	var video: VideoData = simulate_video_metrics(title, selected_clips, score, day_published)

	for c: ClipData in selected_clips:
		c.used_in_video = true
		if not c.scenic_spot_id.is_empty() and not visited_spots_featured.has(c.scenic_spot_id):
			visited_spots_featured.append(c.scenic_spot_id)

	if needs != null:
		needs.spend_energy(EDIT_ENERGY_COST)

	published_videos.append(video)
	Events.video_published.emit(video.video_id)
	return video


## Fórmula probabilística pura de views, viralização, conversão variável views->inscritos e RPM.
func simulate_video_metrics(
	title: String,
	selected_clips: Array[ClipData],
	video_score: float,
	day_published: int
) -> VideoData:
	var v := VideoData.new()
	v.video_id = StringName("vid_%d" % _next_video_seq)
	_next_video_seq += 1
	v.title = title if not title.strip_edges().is_empty() else "Diário Nômade #%d" % (_next_video_seq - 1)
	v.day_published = day_published
	v.clip_count = selected_clips.size()
	v.video_score = video_score
	for c: ClipData in selected_clips:
		for t: StringName in c.tags:
			if not v.tags.has(t):
				v.tags.append(t)

	var v_prob: float = viral_probability(video_score)
	v.went_viral = _rng.randf() < v_prob

	var sub_base: float = float(subscribers) * _rng.randf_range(0.45, 1.35)
	if v.went_viral:
		# Cauda longa realista de viralização (ex.: 14k .. 150k+)
		var log_factor: float = exp(_rng.randf_range(0.0, 2.35))
		var viral_views: float = (12000.0 + video_score * 160.0) * log_factor + sub_base
		v.target_views = maxi(10000, int(roundf(viral_views)))
	else:
		# Crescimento orgânico modesto no início (progresso lento e cadenciado)
		var organic: float = (90.0 + video_score * 11.5) * _rng.randf_range(0.55, 1.85) + sub_base
		v.target_views = maxi(60, int(roundf(organic)))

	# Taxa de conversão variável e realista:
	# Vídeos virais amplos frequentemente convertem baixo (0.08%..0.6%), enquanto vídeos íntimos/nichados podem bater 3%..6.5%!
	var affinity_roll: float = _rng.randf()
	var conv: float = 0.008
	if v.went_viral:
		if affinity_roll < 0.45:
			# Viral amplo (muitas views curiosas, poucos inscritos: ex. 100k -> ~100-300 inscritos)
			conv = _rng.randf_range(0.0008, 0.0032)
		elif affinity_roll < 0.80:
			# Viral moderado de nicho (0.5%..1.8%)
			conv = _rng.randf_range(0.0050, 0.0180)
		else:
			# Viral super conectado com a audiência (2.5%..5.8%: ex. 20k -> ~1k inscritos)
			conv = _rng.randf_range(0.0250, 0.0580)
	else:
		if affinity_roll < 0.35:
			conv = _rng.randf_range(0.0020, 0.0090)
		elif affinity_roll < 0.78:
			conv = _rng.randf_range(0.0100, 0.0280)
		else:
			conv = _rng.randf_range(0.0300, 0.0620)

	v.conversion_rate = clampf(conv, 0.0008, 0.0650)
	v.target_subscribers = maxi(1, int(roundf(float(v.target_views) * v.conversion_rate)))
	# RPM modesto no início, subindo suavemente com o tamanho do canal
	var channel_tier_rpm: float = clampf(1.8 + float(subscribers) / 25000.0, 1.8, 4.2)
	v.rpm_per_1k = channel_tier_rpm * _rng.randf_range(0.85, 1.20)
	return v


## Processa o avanço de 1 dia de monetização gradual nos vídeos ativos, retornando a receita paga hoje.
func process_daily_payout(needs: NeedsSimulator = null) -> int:
	var paid_today: int = 0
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

		var expected_total_rev: int = int(floorf((float(v.current_views) / 1000.0) * v.rpm_per_1k))
		# Garante ao menos $1 em vídeos orgânicos pequenos para sensação de primeiro progresso
		if v.current_views >= 250 and expected_total_rev < 1:
			expected_total_rev = 1
		var delta_rev: int = maxi(0, expected_total_rev - v.total_revenue_paid)
		if delta_rev > 0:
			v.total_revenue_paid += delta_rev
			total_revenue_earned += delta_rev
			paid_today += delta_rev

	if paid_today > 0 and needs != null:
		needs.add_money(paid_today)
	return paid_today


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
	var out: Dictionary[String, Variant] = {
		"subscribers": subscribers,
		"total_views": total_views,
		"total_revenue_earned": total_revenue_earned,
		"published_count": published_videos.size(),
		"next_video_seq": _next_video_seq,
		"visited_spots_featured": spot_arr,
		"clips": clip_arr,
		"videos": vid_arr,
	}
	return out


func from_dict(data: Dictionary) -> void:
	subscribers = maxi(0, int(data.get("subscribers", 0)))
	total_views = maxi(0, int(data.get("total_views", 0)))
	total_revenue_earned = maxi(0, int(data.get("total_revenue_earned", 0)))
	_next_video_seq = maxi(1, int(data.get("next_video_seq", 1)))
	clips.clear()
	published_videos.clear()
	visited_spots_featured.clear()

	var raw_spots: Variant = data.get("visited_spots_featured", [])
	if raw_spots is Array:
		for s: Variant in (raw_spots as Array):
			if s is String:
				visited_spots_featured.append(StringName(String(s)))

	var raw_clips: Variant = data.get("clips", [])
	if raw_clips is Array:
		for item: Variant in (raw_clips as Array):
			if item is Dictionary:
				clips.append(ClipData.from_dict(item as Dictionary))

	var raw_vids: Variant = data.get("videos", [])
	if raw_vids is Array:
		for item: Variant in (raw_vids as Array):
			if item is Dictionary:
				published_videos.append(VideoData.from_dict(item as Dictionary))
