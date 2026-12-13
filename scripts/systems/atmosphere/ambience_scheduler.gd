class_name AmbienceScheduler
extends RefCounted
## Lógica pura e determinística dos eventos noturnos raros (100% testável headless com seed).
## Mantém a vibe cozy e realista: cooldowns longos, trava global e posições fora do campo frontal.

const GLOBAL_MIN_GAP_SEC: float = 45.0

class EventRule:
	extends RefCounted
	var event_id: StringName
	var min_cooldown_sec: float
	var max_cooldown_sec: float
	var start_hour: float
	var end_hour: float
	var min_dist: float
	var max_dist: float
	var cooldown_remaining: float

	func _init(
		p_id: StringName,
		p_min_cd: float,
		p_max_cd: float,
		p_start_h: float,
		p_end_h: float,
		p_min_d: float,
		p_max_d: float
	) -> void:
		event_id = p_id
		min_cooldown_sec = p_min_cd
		max_cooldown_sec = p_max_cd
		start_hour = p_start_h
		end_hour = p_end_h
		min_dist = p_min_d
		max_dist = p_max_d
		cooldown_remaining = p_min_cd * 0.65

	func is_hour_valid(hour: float) -> bool:
		if start_hour > end_hour:
			return hour >= start_hour or hour <= end_hour
		return hour >= start_hour and hour <= end_hour


class TriggerResult:
	extends RefCounted
	var event_id: StringName = &""
	var world_position: Vector3 = Vector3.ZERO
	var distance: float = 0.0


var rules: Array[EventRule] = []
var global_lock_remaining: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 88421) -> void:
	_rng.seed = seed_value
	rules = [
		EventRule.new(&"owl_call", 95.0, 210.0, 21.0, 5.0, 24.0, 52.0),
		EventRule.new(&"distant_animal", 150.0, 320.0, 21.5, 4.5, 20.0, 46.0),
		EventRule.new(&"branch_snap", 180.0, 360.0, 22.0, 4.5, 16.0, 36.0),
		EventRule.new(&"subtle_footsteps", 240.0, 420.0, 22.0, 4.5, 15.0, 32.0),
	]
	reset_cooldowns()


func reset_cooldowns() -> void:
	global_lock_remaining = 15.0
	for r: EventRule in rules:
		r.cooldown_remaining = _rng.randf_range(r.min_cooldown_sec * 0.5, r.max_cooldown_sec * 0.85)


## Avança cooldowns e retorna no máximo 1 evento raro elegível (ou null).
func step(
	delta: float,
	hour: float,
	in_forest: bool,
	engine_running: bool,
	listener_pos: Vector3,
	listener_forward: Vector3
) -> TriggerResult:
	if delta <= 0.0:
		return null

	global_lock_remaining = maxf(0.0, global_lock_remaining - delta)
	for r: EventRule in rules:
		r.cooldown_remaining = maxf(0.0, r.cooldown_remaining - delta)

	# Regras rígidas de elegibilidade: floresta, motor desligado e sem trava global
	if not in_forest or engine_running or global_lock_remaining > 0.0:
		return null

	var ready_rules: Array[EventRule] = []
	for r: EventRule in rules:
		if r.cooldown_remaining <= 0.0 and r.is_hour_valid(hour):
			ready_rules.append(r)

	if ready_rules.is_empty():
		return null

	var chosen: EventRule = ready_rules[_rng.randi_range(0, ready_rules.size() - 1)]
	chosen.cooldown_remaining = _rng.randf_range(chosen.min_cooldown_sec, chosen.max_cooldown_sec)
	global_lock_remaining = GLOBAL_MIN_GAP_SEC

	var out := TriggerResult.new()
	out.event_id = chosen.event_id
	out.distance = _rng.randf_range(chosen.min_dist, chosen.max_dist)
	out.world_position = _pick_behind_or_side_position(listener_pos, listener_forward, out.distance)
	return out


func _pick_behind_or_side_position(origin: Vector3, forward: Vector3, dist: float) -> Vector3:
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	flat_fwd = flat_fwd.normalized()

	# Escolhe ângulo fora do cone frontal de visão (entre 105° e 255° da direção frontal)
	var angle: float = deg_to_rad(_rng.randf_range(105.0, 255.0))
	var dir: Vector3 = flat_fwd.rotated(Vector3.UP, angle)
	return origin + dir * dist
