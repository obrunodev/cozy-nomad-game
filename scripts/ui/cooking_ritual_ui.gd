class_name CookingRitualUI
extends Control
## Mini-ritual tátil e acolhedor de cozinha (~3,5 s): acerto na zona dourada gera prato Caprichado ★,
## mas errar ou deixar acabar nunca queima nem desperdiça ingredientes (sai o prato normal).

signal ritual_finished(recipe_id: StringName, perfect: bool)

enum RitualPhase {
	IDLE = 0,
	COOKING = 1,
	RESULT_HOLD = 2,
}

const DEFAULT_DURATION: float = 3.5
const FIREPIT_DURATION: float = 2.8
const GOLDEN_START: float = 0.56
const GOLDEN_END: float = 0.78
const RESULT_HOLD_SEC: float = 0.65

var last_was_perfect: bool = false

var _camp: CampManager = null
var _recipe: RecipeData = null
var _phase: RitualPhase = RitualPhase.IDLE
var _elapsed: float = 0.0
var _duration: float = DEFAULT_DURATION
var _hold_timer: float = 0.0
var _on_done: Callable = Callable()

var _card: PanelContainer = null
var _title_lbl: Label = null
var _hint_lbl: Label = null
var _track: Control = null
var _fill_rect: ColorRect = null
var _golden_rect: ColorRect = null
var _cursor_rect: ColorRect = null
var _action_btn: Button = null
var _chime_sfx: AudioStreamPlayer = null


func _init() -> void:
	name = "CookingRitualUI"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_layout()
	_build_sfx()


func start_ritual(recipe: RecipeData, camp: CampManager, on_done: Callable = Callable()) -> void:
	if recipe == null or camp == null:
		return
	_recipe = recipe
	_camp = camp
	_on_done = on_done
	_duration = FIREPIT_DURATION if recipe.station_kind == &"firepit" else DEFAULT_DURATION
	_elapsed = 0.0
	_hold_timer = 0.0
	last_was_perfect = false
	_phase = RitualPhase.COOKING

	if _camp.active_stove != null and is_instance_valid(_camp.active_stove) and recipe.station_kind == &"stove":
		_camp.active_stove.play_cooking_feedback()

	_title_lbl.text = "🍲 Preparando: %s" % recipe.display_name
	_hint_lbl.text = "Aguarde ferver e aperte [Espaço / E] na zona dourada para Caprichar! (Nunca queima)"
	_hint_lbl.modulate = Color(0.92, 0.88, 0.78)
	_action_btn.disabled = false
	_action_btn.text = "✨ Temperar / Mexer [Espaço / E]"
	_update_bar_visuals()
	visible = true


func cancel_ritual() -> void:
	if _phase == RitualPhase.IDLE:
		return
	_phase = RitualPhase.IDLE
	visible = false
	var cb: Callable = _on_done
	_on_done = Callable()
	if cb.is_valid():
		cb.call()


func is_active() -> bool:
	return _phase != RitualPhase.IDLE


func get_progress() -> float:
	return clampf(_elapsed / maxf(_duration, 0.1), 0.0, 1.0)


func is_in_golden_zone() -> bool:
	var p: float = get_progress()
	return p >= GOLDEN_START and p <= GOLDEN_END


func trigger_action() -> bool:
	if _phase != RitualPhase.COOKING:
		return false
	var perfect: bool = is_in_golden_zone()
	_complete_cooking(perfect)
	return perfect


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if _phase == RitualPhase.IDLE or delta <= 0.0:
		return
	if _phase == RitualPhase.COOKING:
		_elapsed += delta
		_update_bar_visuals()
		if _elapsed >= _duration:
			_elapsed = _duration
			_complete_cooking(false)
	elif _phase == RitualPhase.RESULT_HOLD:
		_hold_timer -= delta
		if _hold_timer <= 0.0:
			_phase = RitualPhase.IDLE
			visible = false
			var cb: Callable = _on_done
			_on_done = Callable()
			if cb.is_valid():
				cb.call()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _phase == RitualPhase.IDLE:
		return
	if _phase == RitualPhase.COOKING:
		if event.is_action_pressed(&"jump") or event.is_action_pressed(&"interact"):
			trigger_action()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"cancel"):
			cancel_ritual()
			get_viewport().set_input_as_handled()
	elif _phase == RitualPhase.RESULT_HOLD and event.is_action_pressed(&"cancel"):
		_hold_timer = 0.0
		step(0.01)
		get_viewport().set_input_as_handled()


func _complete_cooking(perfect: bool) -> void:
	if _phase != RitualPhase.COOKING or _camp == null or _recipe == null:
		return
	var ok: bool = _camp.cook_recipe(_recipe.recipe_id, perfect)
	last_was_perfect = perfect and ok
	_phase = RitualPhase.RESULT_HOLD
	_hold_timer = RESULT_HOLD_SEC
	_action_btn.disabled = true

	if not ok:
		_hint_lbl.text = "Faltaram ingredientes!"
		_hint_lbl.modulate = Color(1.0, 0.56, 0.50)
	elif perfect:
		_hint_lbl.text = "★ CAPRICHADO! (+35% Conforto · buff Bem Alimentado · Clipe 15s)"
		_hint_lbl.modulate = Color(1.0, 0.90, 0.42)
		if _chime_sfx != null and DisplayServer.get_name() != "headless":
			_chime_sfx.play()
	else:
		_hint_lbl.text = "✔ Prato pronto! (Sabor Caseiro — nada foi desperdiçado)"
		_hint_lbl.modulate = Color(0.66, 0.94, 0.68)

	ritual_finished.emit(_recipe.recipe_id, last_was_perfect)


func _update_bar_visuals() -> void:
	var p: float = get_progress()
	if _fill_rect != null:
		_fill_rect.anchor_right = p
	if _cursor_rect != null:
		_cursor_rect.anchor_left = p
		_cursor_rect.anchor_right = p
		_cursor_rect.color = Color(1.0, 0.94, 0.48) if is_in_golden_zone() else Color(0.98, 0.97, 0.94)


func _build_sfx() -> void:
	_chime_sfx = AudioStreamPlayer.new()
	_chime_sfx.name = "RitualPerfectSFX"
	_chime_sfx.bus = &"UI"
	_chime_sfx.stream = ProceduralAudioBank.get_journal_chime_stream()
	_chime_sfx.volume_db = -5.0
	add_child(_chime_sfx)


func _build_layout() -> void:
	_card = PanelContainer.new()
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.offset_left = -230.0
	_card.offset_right = 230.0
	_card.offset_top = -188.0
	_card.offset_bottom = -46.0
	_card.add_theme_stylebox_override("panel", _panel_style())
	add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_card.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_title_lbl.modulate = Color(0.98, 0.90, 0.70)
	vbox.add_child(_title_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_hint_lbl)

	_track = Control.new()
	_track.custom_minimum_size = Vector2(396.0, 24.0)
	vbox.add_child(_track)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.18, 0.16, 0.15, 0.96)
	_track.add_child(bg)

	_fill_rect = ColorRect.new()
	_fill_rect.anchor_left = 0.0
	_fill_rect.anchor_right = 0.0
	_fill_rect.anchor_top = 0.0
	_fill_rect.anchor_bottom = 1.0
	_fill_rect.color = Color(0.42, 0.66, 0.44, 0.72)
	_track.add_child(_fill_rect)

	_golden_rect = ColorRect.new()
	_golden_rect.anchor_left = GOLDEN_START
	_golden_rect.anchor_right = GOLDEN_END
	_golden_rect.anchor_top = 0.0
	_golden_rect.anchor_bottom = 1.0
	_golden_rect.color = Color(0.98, 0.78, 0.24, 0.78)
	_track.add_child(_golden_rect)

	_cursor_rect = ColorRect.new()
	_cursor_rect.anchor_left = 0.0
	_cursor_rect.anchor_right = 0.0
	_cursor_rect.anchor_top = 0.0
	_cursor_rect.anchor_bottom = 1.0
	_cursor_rect.offset_left = -3.0
	_cursor_rect.offset_right = 3.0
	_cursor_rect.offset_top = -3.0
	_cursor_rect.offset_bottom = 3.0
	_cursor_rect.color = Color(0.98, 0.97, 0.94)
	_track.add_child(_cursor_rect)

	_action_btn = Button.new()
	_action_btn.text = "✨ Temperar / Mexer [Espaço / E]"
	_action_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_action_btn.pressed.connect(func() -> void: trigger_action())
	vbox.add_child(_action_btn)


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.09, 0.08, 0.92)
	s.border_color = Color(0.94, 0.78, 0.42, 0.72)
	s.set_border_width_all(2)
	s.set_corner_radius_all(12)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 10.0
	s.content_margin_bottom = 10.0
	return s
