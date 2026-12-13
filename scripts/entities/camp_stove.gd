class_name CampStove
extends Node3D
## Wrapper do Fogareiro / Fogueira de Acampamento (pivô y = 0, luz quente, fumaça e cozinha).

signal interaction_requested(stove: CampStove, actor: Node)

const FOOTPRINT_SIZE: Vector3 = Vector3(1.1, 0.70, 1.1)

var _sizzle_player: AudioStreamPlayer = null

@onready var visual_root: Node3D = %VisualRoot
@onready var fire_light: OmniLight3D = %FireLight
@onready var smoke_particles: CPUParticles3D = %SmokeParticles


func _ready() -> void:
	add_to_group(&"interactables")
	_ensure_visual()
	_setup_audio()


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.45, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Cozinhar no fogareiro / Recolher"


func can_interact(_actor: Node) -> bool:
	return true


func interact(actor: Node) -> void:
	interaction_requested.emit(self, actor)


## Dispara feedback visual (fumaça reforçada) e sonoro curto de preparo de refeição.
func play_cooking_feedback() -> void:
	if smoke_particles != null:
		smoke_particles.emitting = true
	if _sizzle_player != null and DisplayServer.get_name() != "headless":
		_sizzle_player.play()


func _ensure_visual() -> void:
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "CampStoveMesh"
		mi.mesh = CampMeshes.get_camp_stove_mesh()
		visual_root.add_child(mi)


func _setup_audio() -> void:
	# Gera um chiado quente procedural curto em RAM para feedback sonoro sem depender de .wav externo
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 11025
	wav.stereo = false
	var sample_count: int = 5500
	var bytes := PackedByteArray()
	bytes.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40401
	for i: int in sample_count:
		var t: float = float(i) / float(sample_count)
		var env: float = sin(t * PI) * 0.35
		var noise: float = rng.randf_range(-1.0, 1.0) * env
		var val: int = clampi(int(noise * 127.0), -127, 127)
		bytes[i] = val & 0xFF
	wav.data = bytes

	_sizzle_player = AudioStreamPlayer.new()
	_sizzle_player.bus = &"SFX"
	_sizzle_player.volume_db = -10.0
	_sizzle_player.stream = wav
	add_child(_sizzle_player)
