class_name CampRadio
extends Node3D
## Rádio portátil do acampamento no barramento Ambience (herda LowPassFilter dentro da barraca!).

signal station_changed(station_idx: int, label: String)

const MAX_DISTANCE_M: float = 22.0
const VOLUME_DB: float = -14.0

var active_station: int = -1 # -1 = desligado, 0 = Violão Lo-Fi, 1 = Acústico da Serra

@onready var visual_root: Node3D = %VisualRoot
@onready var audio_player: AudioStreamPlayer3D = %RadioAudio


func _ready() -> void:
	add_to_group(&"interactables")
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "CampRadioMesh"
		mi.mesh = CampExtraMeshes.get_camp_radio_mesh()
		visual_root.add_child(mi)
	if audio_player != null:
		audio_player.bus = &"Ambience"
		audio_player.max_distance = MAX_DISTANCE_M
		audio_player.unit_size = 6.0
		audio_player.volume_db = VOLUME_DB


func _exit_tree() -> void:
	if audio_player != null and audio_player.playing:
		audio_player.stop()


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.24, 0.0)


func get_interaction_prompt() -> String:
	if active_station < 0:
		return "[E] Ligar Rádio Portátil"
	var next_label: String = "Acústico da Serra" if active_station == 0 else "Desligar"
	return "[E] Rádio (%s) · Próximo: %s" % [get_station_label(), next_label]


func can_interact(_actor: Node) -> bool:
	return true


func interact(_actor: Node) -> void:
	cycle_station()


func get_station_label() -> String:
	if active_station < 0:
		return "Desligado"
	return RadioAudioBank.get_station_name(active_station)


func is_playing_radio() -> bool:
	return active_station >= 0


func set_station(station_idx: int) -> void:
	if station_idx < 0:
		active_station = -1
		if audio_player != null and audio_player.playing:
			audio_player.stop()
		station_changed.emit(-1, "Rádio portátil desligado.")
		return

	active_station = 1 if station_idx == 1 else 0
	if audio_player != null:
		audio_player.bus = &"Ambience"
		audio_player.max_distance = MAX_DISTANCE_M
		audio_player.volume_db = VOLUME_DB
		audio_player.stream = ProceduralAudioBank.get_radio_station_stream(active_station)
		audio_player.play()
	station_changed.emit(active_station, "Rádio: ♪ %s" % get_station_label())


func cycle_station() -> void:
	if active_station < 0:
		set_station(0)
	elif active_station == 0:
		set_station(1)
	else:
		set_station(-1)
