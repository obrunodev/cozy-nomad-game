class_name JobBoard
extends RefCounted
## Mural de bicos do Camping Recanto do Pinhal (bicos físicos reais Tier 0 -> Tier 1, testável headless).

var jobs: Array[JobData] = []
var active_job: JobData = null
var active_progress: int = 0
var active_step_flags: Array[int] = []
var completed_count: int = 0
var completed_ids: Array[StringName] = []


func _init() -> void:
	jobs = [
		JobData.make(
			&"job_bridge_lanterns",
			"Lanternas da Ponte do Riacho",
			"Acenda os 3 lampiões da ponte de madeira para iluminar o riacho à noite.",
			JobData.JobKind.MAINTENANCE,
			0,
			40,
			Vector2(22.0, ValleyLayout.BRIDGE_Z),
			"Ponte do Riacho",
			3,
			true
		),
		JobData.make(
			&"job_pine_forage",
			"Coletar Lenha na Mata Funda",
			"Recolha os 4 feixes de lenha seca na Clareira da Mata Funda.",
			JobData.JobKind.FORAGE,
			0,
			45,
			Vector2(66.0, -14.0),
			"Clareira da Mata Funda",
			4,
			true
		),
		JobData.make(
			&"job_lake_photo",
			"Foto do Poço da Nascente",
			"Abra a câmera ([Tab]) e enquadre o Poço da Nascente para o guia do camping.",
			JobData.JobKind.PHOTO,
			0,
			45,
			Vector2(1.0, -54.0),
			"Poço da Nascente",
			1,
			true
		),
		JobData.make(
			&"job_river_delivery",
			"Suprimentos na Prainha",
			"Leve a caixa de suprimentos na bike até o caixote da Prainha do Riacho.",
			JobData.JobKind.DELIVERY,
			0,
			45,
			Vector2(43.5, 45.5),
			"Prainha do Riacho",
			1,
			true
		),
		JobData.make(
			&"job_overlook_cargo",
			"Antena do Mirante (Carro)",
			"Transporte de equipamento pesado até o Mirante da Serra (requer carro).",
			JobData.JobKind.DELIVERY,
			1,
			115,
			ValleyLayout.OVERLOOK_POS,
			"Mirante da Serra",
			1,
			false
		),
	]


func get_job(job_id: StringName) -> JobData:
	var lookup_id: StringName = &"job_bridge_lanterns" if job_id == &"job_bridge_delivery" else job_id
	for j: JobData in jobs:
		if j.job_id == lookup_id:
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
	active_progress = 0
	active_step_flags.clear()
	return true


func cancel_active_job() -> void:
	active_job = null
	active_progress = 0
	active_step_flags.clear()


func is_step_done(step_index: int) -> bool:
	if step_index < 0:
		return false
	if active_step_flags.has(step_index):
		return true
	return active_step_flags.is_empty() and step_index < active_progress


func is_player_at_objective(world_pos: Vector3) -> bool:
	if active_job == null:
		return false
	return Vector2(world_pos.x, world_pos.z).distance_to(active_job.target_pos) <= active_job.target_radius


func has_active_delivery_cargo() -> bool:
	return active_job != null and active_job.kind == JobData.JobKind.DELIVERY


func are_bridge_lanterns_permanently_lit() -> bool:
	return completed_ids.has(&"job_bridge_lanterns")


## Avança 1 passo físico do bico ativo; paga recompensa ao atingir required_steps.
func advance_progress(needs: NeedsSimulator, step_index: int = -1) -> Dictionary:
	if active_job == null or needs == null:
		return {"advanced": false, "completed": false, "progress": 0, "required": 0, "reward": 0}
	if step_index >= 0:
		if is_step_done(step_index):
			return {
				"advanced": false,
				"completed": false,
				"progress": active_progress,
				"required": active_job.required_steps,
				"reward": 0,
			}
		active_step_flags.append(step_index)

	var req: int = maxi(1, active_job.required_steps)
	active_progress = mini(req, active_progress + 1)
	if active_progress >= req:
		var reward: int = complete_active_job(needs)
		return {"advanced": true, "completed": true, "progress": req, "required": req, "reward": reward}
	return {
		"advanced": true,
		"completed": false,
		"progress": active_progress,
		"required": req,
		"reward": 0,
	}


## Conclui imediatamente o bico ativo (usado após validar ação física de Foto ou Entrega).
func complete_active_job(needs: NeedsSimulator) -> int:
	if active_job == null or needs == null:
		return 0
	var reward: int = active_job.reward_money
	var done_id: StringName = active_job.job_id
	active_job = null
	active_progress = 0
	active_step_flags.clear()
	completed_count += 1
	if not completed_ids.has(done_id):
		completed_ids.append(done_id)
	needs.add_money(reward)
	return reward


## Fallback apenas para bicos sem ação física exclusiva (ex.: Antena do Mirante Tier 1 no carro).
func try_complete_at_position(world_pos: Vector3, needs: NeedsSimulator) -> int:
	if active_job == null or needs == null or active_job.requires_physical_action:
		return 0
	if not is_player_at_objective(world_pos):
		return 0
	return complete_active_job(needs)


func get_hud_status_text() -> String:
	if active_job == null:
		return ""
	if active_job.required_steps > 1:
		return "%s (%s · %d/%d)" % [
			active_job.title, active_job.target_label, active_progress, active_job.required_steps
		]
	if active_job.kind == JobData.JobKind.PHOTO:
		return "%s (%s · [Tab] Câmera)" % [active_job.title, active_job.target_label]
	if active_job.kind == JobData.JobKind.DELIVERY:
		return "%s (%s · Entregar [E])" % [active_job.title, active_job.target_label]
	return "%s (%s)" % [active_job.title, active_job.target_label]


func to_dict() -> Dictionary[String, Variant]:
	var done_list: Array[String] = []
	for cid: StringName in completed_ids:
		done_list.append(String(cid))
	var flags_out: Array[int] = []
	for f: int in active_step_flags:
		flags_out.append(f)
	var out: Dictionary[String, Variant] = {
		"active_job_id": String(active_job.job_id) if active_job != null else "",
		"active_progress": active_progress,
		"active_step_flags": flags_out,
		"completed_count": completed_count,
		"completed_ids": done_list,
	}
	return out


func from_dict(data: Dictionary) -> void:
	completed_count = maxi(0, int(data.get("completed_count", 0)))
	completed_ids.clear()
	active_progress = 0
	active_step_flags.clear()
	var raw_ids: Variant = data.get("completed_ids", [])
	if raw_ids is Array:
		var arr: Array = raw_ids
		for item: Variant in arr:
			if item is String:
				var raw_id: StringName = StringName(String(item))
				var norm_id: StringName = &"job_bridge_lanterns" if raw_id == &"job_bridge_delivery" else raw_id
				if not norm_id.is_empty() and not completed_ids.has(norm_id):
					completed_ids.append(norm_id)
	var active_str: String = String(data.get("active_job_id", ""))
	active_job = get_job(StringName(active_str)) if not active_str.is_empty() else null
	if active_job != null:
		active_progress = clampi(int(data.get("active_progress", 0)), 0, active_job.required_steps)
		var raw_flags: Variant = data.get("active_step_flags", [])
		if raw_flags is Array:
			for f_val: Variant in (raw_flags as Array):
				if f_val is int or f_val is float:
					var idx: int = int(f_val)
					if idx >= 0 and idx < active_job.required_steps and not active_step_flags.has(idx):
						active_step_flags.append(idx)
		if active_step_flags.is_empty() and active_progress > 0:
			for i: int in active_progress:
				active_step_flags.append(i)
		active_progress = maxi(active_progress, active_step_flags.size())
