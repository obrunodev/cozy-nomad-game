class_name CampLights
extends Node3D
## Varal de luzinhas retrô: no máximo 1 OmniLight3D central + bolinhas emissivas UNSHADED.

signal status_message(text: String)

var _current_hour: float = 12.0
var _override_mode: int = -1 # -1 = automático à noite, 0 = desligado, 1 = ligado
var _bulb_meshes: Array[MeshInstance3D] = []
var _mat_lit: StandardMaterial3D = null
var _mat_unlit: StandardMaterial3D = null

@onready var visual_root: Node3D = %VisualRoot
@onready var string_light_omni: OmniLight3D = %StringLightOmni


func _ready() -> void:
	add_to_group(&"interactables")
	_build_visuals()
	if not Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.connect(_on_time_changed)
	_refresh_state()


func _exit_tree() -> void:
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)


func sync_time(hour: float) -> void:
	_current_hour = fposmod(hour, 24.0)
	_refresh_state()


func is_lit() -> bool:
	return string_light_omni != null and string_light_omni.visible


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 1.05, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Apagar Varal de Luzinhas" if is_lit() else "[E] Acender Varal de Luzinhas"


func can_interact(_actor: Node) -> bool:
	return true


func interact(_actor: Node) -> void:
	_override_mode = 0 if is_lit() else 1
	_refresh_state()
	status_message.emit("Varal de Luzinhas aceso!" if is_lit() else "Varal de Luzinhas apagado.")


func _on_time_changed(_day: int, hour: float) -> void:
	_current_hour = hour
	_refresh_state()


func _refresh_state() -> void:
	var auto_night: bool = _current_hour >= 17.5 or _current_hour <= 6.5
	var lit: bool = auto_night if _override_mode == -1 else (_override_mode == 1)
	if string_light_omni != null:
		string_light_omni.visible = lit
	var mat: StandardMaterial3D = _mat_lit if lit else _mat_unlit
	for b: MeshInstance3D in _bulb_meshes:
		if is_instance_valid(b):
			b.material_override = mat


func _build_visuals() -> void:
	if visual_root == null:
		return
	if visual_root.get_child_count() == 0:
		var frame_mi := MeshInstance3D.new()
		frame_mi.name = "LightsFrameMesh"
		frame_mi.mesh = CampExtraMeshes.get_camp_lights_mesh(false)
		visual_root.add_child(frame_mi)

		_mat_lit = StandardMaterial3D.new()
		_mat_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_lit.albedo_color = Color(1.0, 0.92, 0.58)
		_mat_lit.disable_fog = true

		_mat_unlit = StandardMaterial3D.new()
		_mat_unlit.albedo_color = Color(0.86, 0.82, 0.72)
		_mat_unlit.roughness = 0.35

		var bulb_box := BoxMesh.new()
		bulb_box.size = Vector3(0.095, 0.105, 0.095)
		var pa := Vector3(-1.08, 2.03, 0.0)
		var pb := Vector3(1.08, 2.03, 0.0)
		var segs: int = 6
		for i: int in range(1, segs):
			var t: float = float(i) / float(segs)
			var pt: Vector3 = pa.lerp(pb, t)
			pt.y -= sin(t * PI) * 0.28
			var bulb := MeshInstance3D.new()
			bulb.name = "Bulb_%d" % i
			bulb.mesh = bulb_box
			bulb.position = pt + Vector3(0.0, -0.105, 0.0)
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bulb.material_override = _mat_unlit
			visual_root.add_child(bulb)
			_bulb_meshes.append(bulb)
