class_name NeedsSimulator
extends RefCounted
## Lógica pura de necessidades (cozy-survival leve: sem morte nem game over, 100% testável headless).

const MIN_VALUE: float = 0.0
const MAX_VALUE: float = 100.0
const MIN_ENERGY_FOR_EDITING: float = 15.0

var hunger: float = 100.0
var energy: float = 100.0
var comfort: float = 85.0
var money: int = 60
var buffs: CookingBuffs = CookingBuffs.new()


## Avança as necessidades dado o tempo decorrido em horas de jogo.
func step(
	delta_game_hours: float,
	activity: StringName = &"idle",
	sheltered: bool = false,
	raining: bool = false,
	near_campfire: bool = false,
	rain_protection: float = 0.0
) -> void:
	if delta_game_hours <= 0.0 or is_nan(delta_game_hours) or is_inf(delta_game_hours):
		return

	var hunger_rate: float = 3.2
	var energy_rate: float = 3.6
	var comfort_delta: float = 0.0

	match activity:
		&"walking":
			hunger_rate = 4.2
			energy_rate = 4.6
		&"cycling":
			hunger_rate = 5.6
			energy_rate = 6.2
		&"driving":
			hunger_rate = 3.4
			energy_rate = 4.0
		&"resting":
			hunger_rate = 2.0
			energy_rate = -2.5

	if raining and not sheltered:
		var prot: float = clampf(rain_protection, 0.0, 0.8)
		comfort_delta -= 11.0 * (1.0 - prot)
	elif sheltered and raining:
		comfort_delta += 5.5
	elif sheltered:
		comfort_delta += 2.5

	if near_campfire:
		comfort_delta += 6.5

	if hunger < 25.0:
		comfort_delta -= 3.5

	buffs.step(delta_game_hours)
	if energy_rate > 0.0:
		energy_rate *= buffs.energy_drain_mult()

	hunger = clampf(hunger - hunger_rate * delta_game_hours, MIN_VALUE, MAX_VALUE)
	energy = clampf(energy - energy_rate * delta_game_hours, MIN_VALUE, MAX_VALUE)
	comfort = clampf(comfort + comfort_delta * delta_game_hours, MIN_VALUE, MAX_VALUE)


func apply_meal(hunger_gain: float, comfort_gain: float, energy_gain: float = 0.0) -> void:
	hunger = clampf(hunger + maxf(hunger_gain, 0.0), MIN_VALUE, MAX_VALUE)
	comfort = clampf(comfort + comfort_gain, MIN_VALUE, MAX_VALUE)
	energy = clampf(energy + maxf(energy_gain, 0.0), MIN_VALUE, MAX_VALUE)


func apply_sleep(hours_slept: float, shelter_quality: float = 1.0) -> void:
	var h: float = clampf(hours_slept, 0.5, 14.0)
	var q: float = clampf(shelter_quality, 0.5, 1.6)
	energy = clampf(energy + h * 13.5 * q, MIN_VALUE, MAX_VALUE)
	comfort = clampf(comfort + h * 4.0 * q, MIN_VALUE, MAX_VALUE)
	hunger = clampf(hunger - h * 1.4, MIN_VALUE, MAX_VALUE)


## Avança 1 hora de descanso relaxado (banco/rede), recuperando energia e conforto.
func apply_relax_hour(comfort_rate: float = 8.0, warm: bool = false) -> void:
	var energy_gain: float = 14.0 + (4.0 if warm else 0.0)
	var comfort_gain: float = clampf(comfort_rate * 2.4 + (7.5 if warm else 0.0), 8.0, 42.0)
	energy = clampf(energy + energy_gain, MIN_VALUE, MAX_VALUE)
	comfort = clampf(comfort + comfort_gain, MIN_VALUE, MAX_VALUE)
	hunger = clampf(hunger - 2.2, MIN_VALUE, MAX_VALUE)


func spend_energy(amount: float) -> void:
	energy = clampf(energy - maxf(amount, 0.0), MIN_VALUE, MAX_VALUE)


func add_money(amount: int) -> void:
	money = maxi(0, money + amount)


func try_spend_money(cost: int) -> bool:
	if cost < 0 or money < cost:
		return false
	money -= cost
	return true


## Penalidade leve e acolhedora quando fome/energia estão baixas (nunca trava o jogador).
func movement_speed_multiplier() -> float:
	var mult: float = 1.0
	if hunger < 20.0:
		mult *= 0.88
	if energy < 15.0:
		mult *= 0.85
	mult *= buffs.speed_mult()
	return mult


func can_edit_video() -> bool:
	return energy >= MIN_ENERGY_FOR_EDITING


## Fator de carisma/disposição aplicado na pontuação de vídeos do VibeTube.
func video_presentation_bonus() -> float:
	return lerpf(0.85, 1.20, comfort / MAX_VALUE)


func to_dict() -> Dictionary[String, Variant]:
	var d: Dictionary[String, Variant] = {
		"hunger": hunger,
		"energy": energy,
		"comfort": comfort,
		"money": money,
		"buffs": buffs.to_dict(),
	}
	return d


func from_dict(data: Dictionary) -> void:
	hunger = clampf(float(data.get("hunger", hunger)), MIN_VALUE, MAX_VALUE)
	energy = clampf(float(data.get("energy", energy)), MIN_VALUE, MAX_VALUE)
	comfort = clampf(float(data.get("comfort", comfort)), MIN_VALUE, MAX_VALUE)
	if data.has("money"):
		money = maxi(0, int(data.get("money", money)))
	var raw_buffs: Variant = data.get("buffs", null)
	if raw_buffs is Dictionary:
		buffs.from_dict(raw_buffs as Dictionary)
	else:
		buffs.clear()
