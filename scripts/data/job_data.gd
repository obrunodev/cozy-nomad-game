class_name JobData
extends Resource
## Definição de bico nômade no mural do vilarejo (Tier 0 bike/a pé; Tier 1 exige 1º carro).

enum JobKind {
	DELIVERY = 0,
	FORAGE = 1,
	PHOTO = 2,
	MAINTENANCE = 3,
}

@export var job_id: StringName = &""
@export var title: String = ""
@export var description: String = ""
@export var kind: JobKind = JobKind.DELIVERY
@export var min_vehicle_tier: int = 0
@export var reward_money: int = 35
@export var target_pos: Vector2 = Vector2.ZERO
@export var target_label: String = ""
@export var target_radius: float = 14.0
@export var required_steps: int = 1
@export var requires_physical_action: bool = true


static func make(
	p_id: StringName,
	p_title: String,
	p_desc: String,
	p_kind: JobKind,
	p_tier: int,
	p_reward: int,
	p_pos: Vector2,
	p_label: String,
	p_required_steps: int = 1,
	p_requires_physical_action: bool = true
) -> JobData:
	var j := JobData.new()
	j.job_id = p_id
	j.title = p_title
	j.description = p_desc
	j.kind = p_kind
	j.min_vehicle_tier = p_tier
	j.reward_money = p_reward
	j.target_pos = p_pos
	j.target_label = p_label
	j.required_steps = maxi(1, p_required_steps)
	j.requires_physical_action = p_requires_physical_action
	return j
