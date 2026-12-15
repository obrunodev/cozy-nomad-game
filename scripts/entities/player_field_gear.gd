class_name PlayerFieldGear
extends RefCounted
## Gerencia lanterna de bolso (SpotLight3D na câmera) e áudio de passos/aterrissagem do jogador.

var flashlight: SpotLight3D = null
var footstep_player: AudioStreamPlayer3D = null
var land_player: AudioStreamPlayer3D = null


func setup(player: CharacterBody3D, camera_pivot: Node3D) -> void:
	footstep_player = _make_sfx_player(player, "FootstepAudio", null)
	land_player = _make_sfx_player(player, "LandAudio", ProceduralAudioBank.get_hop_land_stream())

	if camera_pivot != null and flashlight == null:
		flashlight = SpotLight3D.new()
		flashlight.name = "PocketFlashlight"
		flashlight.position = Vector3(0.14, -0.14, -0.08)
		flashlight.light_color = Color(1.0, 0.93, 0.78)
		flashlight.light_energy = 2.8
		flashlight.spot_range = 24.0
		flashlight.spot_angle = 38.0
		flashlight.shadow_enabled = false
		flashlight.distance_fade_enabled = true
		flashlight.distance_fade_begin = 40.0
		flashlight.visible = false
		camera_pivot.add_child(flashlight)


func toggle_flashlight() -> bool:
	if flashlight == null:
		return false
	flashlight.visible = not flashlight.visible
	return flashlight.visible


func set_flashlight_enabled(enabled: bool) -> void:
	if flashlight != null:
		flashlight.visible = enabled


func is_flashlight_on() -> bool:
	return flashlight != null and is_instance_valid(flashlight) and flashlight.visible


func play_footstep(world_3d: World3D, world_pos: Vector3, surface_mask: SurfaceMask, speed_ratio: float) -> void:
	if footstep_player == null:
		return
	var surf_key: StringName = ProceduralAudioBank.resolve_surface_sound_key(world_3d, world_pos, surface_mask)
	footstep_player.stream = ProceduralAudioBank.get_footstep_randomizer(surf_key)
	footstep_player.volume_db = lerpf(-18.0, -9.5, speed_ratio)
	footstep_player.play()


func play_landing(impact_vy: float) -> void:
	if land_player != null and impact_vy < -2.4:
		land_player.volume_db = lerpf(-18.0, -9.0, clampf(-impact_vy / 10.0, 0.0, 1.0))
		land_player.play()


func _make_sfx_player(parent: Node, node_name: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"SFX"
	p.stream = stream
	p.unit_size = 5.0
	p.max_distance = 18.0
	parent.add_child(p)
	return p
