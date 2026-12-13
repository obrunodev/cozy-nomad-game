class_name JobBoard
extends RefCounted
## Mural de bicos nômades (progresso lento Tier 0 -> Tier 1, testável headless).

var jobs: Array[JobData] = []
var active_job: JobData = null
var completed_count: int = 0
var completed_ids: Array[StringName] = []


func _init() -> void:
	jobs = [
		JobData.make(
			&"job_bridge_delivery",
			"Entrega na Ponte do Vale",
			"Leve uma caixa leve até o mirante da Ponte do Vale.",
			JobData.JobKind.DELIVERY,
			0,
			35,
			Vector2(-58.0, 82.0),
			"Vista da Ponte do Vale"
		),
		JobData.make(
			&"job_pine_forage",
			"Coleta na Clareira dos Pinheiros",
			"Recolha amostras de ervas na Clareira dos Pinheiros.",
			JobData.JobKind.FORAGE,
			0,
			40,
			Vector2(-315.0, 295.0),
			"Clareira dos Pinheiros"
		),
		JobData.make(
			&"job_lake_photo",
			"Registro do Lago das Pinhas",
			"Vá até o Lago das Pinhas registrar a paisagem para o guia local.",
			JobData.JobKind.PHOTO,
			0,
			45,
			Vector2(88.0, -210.0),
			"Lago das Pinhas"
		),
		JobData.make(
			&"job_river_delivery",
			"Encomenda na Prainha do Rio",
			"Entregue mantimentos para pescadores na Prainha do Rio.",
			JobData.JobKind.DELIVERY,
			0,
			45,
			Vector2(96.0, 224.0),
			"Prainha do Rio"
		),
		JobData.make(
			&"job_overlook_cargo",
			"Suprimentos no Mirante (Carro)",
			"Carga pesada de antena até o topo do Mirante do Pinhal.",
			JobData.JobKind.DELIVERY,
			1,
			115,
			Vector2(315.0, -275.0),
			"Mirante do Pinhal"
		),
		JobData.make(
			&"job_valley_circuit",
			"Rota Norte do Vale (Carro)",
			"Entrega urgente de suprimentos na estrada norte atrás do lago.",
			JobData.JobKind.DELIVERY,
			1,
			130,
			Vector2(25.0, -335.0),
			"Estrada Norte do Lago"
		),
	]


func get_job(job_id: StringName) -> JobData:
	for j: JobData in jobs:
		if j.job_id == job_id:
			return j
	return null


func can_accept(job: JobData, max_vehicle_tier: int) -> bool:
	if job == null or active_job != null:
		return false
	return max_vehicle_tier >= job.min_vehicle_tier


func accept_job(job_id: StringName, max_vehicle_tier: int) -> bool:
	var j: JobData = get_job(job_id)
	if not can_accept(j, max_vehicle_tier):
		return false
	active_job = j
	return true


func cancel_active_job() -> void:
	active_job = null


func is_player_at_objective(world_pos: Vector3) -> bool:
	if active_job == null:
		return false
	return Vector2(world_pos.x, world_pos.z).distance_to(active_job.target_pos) <= active_job.target_radius


## Conclui o bico ativo se o jogador estiver na área do objetivo e paga a recompensa.
func try_complete_at_position(world_pos: Vector3, needs: NeedsSimulator) -> int:
	if active_job == null or needs == null:
		return 0
	if not is_player_at_objective(world_pos):
		return 0
	var reward: int = active_job.reward_money
	var done_id: StringName = active_job.job_id
	active_job = null
	completed_count += 1
	if not completed_ids.has(done_id):
		completed_ids.append(done_id)
	needs.add_money(reward)
	return reward


func to_dict() -> Dictionary[String, Variant]:
	var done_list: Array[String] = []
	for cid: StringName in completed_ids:
		done_list.append(String(cid))
	var out: Dictionary[String, Variant] = {
		"active_job_id": String(active_job.job_id) if active_job != null else "",
		"completed_count": completed_count,
		"completed_ids": done_list,
	}
	return out


func from_dict(data: Dictionary) -> void:
	completed_count = maxi(0, int(data.get("completed_count", 0)))
	completed_ids.clear()
	var raw_ids: Variant = data.get("completed_ids", [])
	if raw_ids is Array:
		var arr: Array = raw_ids
		for item: Variant in arr:
			if item is String:
				completed_ids.append(StringName(String(item)))
	var active_str: String = String(data.get("active_job_id", ""))
	active_job = get_job(StringName(active_str)) if not active_str.is_empty() else null
