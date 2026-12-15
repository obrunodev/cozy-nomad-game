class_name JournalPanel
extends VBoxContainer
## Painel modular exibindo Previsão do Tempo, Agenda da Semana e Diário do Nômade dentro do celular.

var _weather_title_lbl: Label = null
var _blocks_row: HBoxContainer = null
var _tomorrow_lbl: Label = null
var _schedule_box: VBoxContainer = null
var _journal_hdr_lbl: Label = null
var _journal_bar: ProgressBar = null
var _milestone_lbl: Label = null
var _spots_box: VBoxContainer = null
var _sounds_lbl: Label = null
var _recipes_lbl: Label = null
var _lots_lbl: Label = null
var _fish_lbl: Label = null


func _init() -> void:
	name = "JournalPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_layout()


func refresh(journal: NomadJournal, forecast: WeatherForecast, current_day: int, current_hour: float) -> void:
	var day_num: int = maxi(1, current_day)
	var active_forecast: WeatherForecast = forecast if forecast != null else WeatherForecast.new()

	# 1) Previsão do Tempo
	_weather_title_lbl.text = "Hoje (Dia %d) · %s" % [day_num, active_forecast.format_summary(day_num)]
	_rebuild_weather_blocks(active_forecast, day_num, current_hour)

	var tomorrow_txt: String = active_forecast.format_tomorrow_alert(day_num)
	_tomorrow_lbl.text = tomorrow_txt
	if active_forecast.has_rain_on_day(day_num + 1):
		_tomorrow_lbl.modulate = Color(0.62, 0.84, 1.0)
	elif active_forecast.is_all_clear_on_day(day_num + 1):
		_tomorrow_lbl.modulate = Color(0.98, 0.88, 0.54)
	else:
		_tomorrow_lbl.modulate = Color(0.84, 0.84, 0.80)

	# 2) Agenda Semanal do Camping
	for ch: Node in _schedule_box.get_children():
		ch.queue_free()

	var today_ev: StringName = CampingSchedule.get_event_for_day(day_num)
	if not today_ev.is_empty():
		var today_banner := Label.new()
		today_banner.text = "★ HOJE: %s — %s" % [
			CampingSchedule.get_event_title(today_ev),
			CampingSchedule.get_event_description(today_ev),
		]
		today_banner.add_theme_font_size_override("font_size", 12)
		today_banner.modulate = Color(1.0, 0.90, 0.46)
		today_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_schedule_box.add_child(today_banner)

	var upcoming: Array[Dictionary] = CampingSchedule.get_upcoming_schedule(day_num, 7)
	for entry: Dictionary in upcoming:
		var ev_id: StringName = entry["event_id"] as StringName
		var ev_day: int = int(entry["day"])
		if ev_id.is_empty() and ev_day != day_num:
			continue
		var row := Label.new()
		var prefix: String = "[HOJE] " if ev_day == day_num else "• "
		if ev_id.is_empty():
			row.text = "%sDia %d: Dia tranquilo no camping" % [prefix, ev_day]
			row.modulate = Color(0.76, 0.76, 0.72)
		else:
			row.text = "%sDia %d: %s (%s)" % [
				prefix,
				ev_day,
				String(entry["title"]),
				String(entry["hours"]),
			]
			row.modulate = Color(0.98, 0.88, 0.56) if ev_day == day_num else Color(0.90, 0.90, 0.86)
		row.add_theme_font_size_override("font_size", 12)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_schedule_box.add_child(row)

	# 3) Diário do Nômade
	var active_journal: NomadJournal = journal if journal != null else NomadJournal.new()
	var counts: Dictionary = active_journal.get_progress_counts()
	var pct: float = active_journal.completion_ratio() * 100.0
	_journal_hdr_lbl.text = "Diário do Nômade — %.0f%% (%d/%d selos)" % [
		pct, int(counts["total_unlocked"]), int(counts["total_possible"])
	]
	_journal_bar.value = pct

	var has_road_badge: bool = active_journal.milestones.has(NomadJournal.PHASE1_GOAL_MILESTONE_ID)
	_milestone_lbl.visible = has_road_badge
	if has_road_badge:
		_milestone_lbl.text = "★ Selo Especial: Pronto para a Estrada! (Meta da Fase 1 concluída)"

	_rebuild_spots_rows(active_journal, counts)
	_sounds_lbl.text = _format_checklist_section(
		"Caça Sonora Noturna (%d/%d)" % [int(counts["night_sounds_done"]), int(counts["night_sounds_total"])],
		NomadJournal.NIGHT_SOUND_IDS,
		NomadJournal.NIGHT_SOUND_NAMES,
		active_journal.night_sounds_heard,
		[]
	)
	_recipes_lbl.text = _format_checklist_section(
		"Caderno de Receitas (%d/%d)" % [int(counts["recipes_done"]), int(counts["recipes_total"])],
		NomadJournal.RECIPE_IDS,
		NomadJournal.RECIPE_NAMES,
		active_journal.recipes_cooked,
		active_journal.recipes_mastered
	)
	_lots_lbl.text = _format_checklist_section(
		"Lotes Acampados (%d/%d)" % [int(counts["lots_done"]), int(counts["lots_total"])],
		NomadJournal.LOT_IDS,
		NomadJournal.LOT_NAMES,
		active_journal.lots_slept,
		[]
	)
	var fish_lines: PackedStringArray = PackedStringArray([
		"Peixes do Riacho (%d/%d):" % [int(counts["fish_done"]), int(counts["fish_total"])]
	])
	for fid: StringName in NomadJournal.FISH_IDS:
		var caught: bool = active_journal.fish_caught.has(fid)
		var best_cm: float = active_journal.get_fish_best_cm(fid)
		var cm_txt: String = " (%.1f cm)" % best_cm if (caught and best_cm > 0.0) else ""
		fish_lines.append("  %s %s%s" % ["✔" if caught else "○", NomadJournal.get_fish_name(fid), cm_txt])
	_fish_lbl.text = "\n".join(fish_lines)
	_fish_lbl.modulate = Color(0.76, 0.94, 0.88) if int(counts["fish_done"]) > 0 else Color(0.84, 0.84, 0.80)


func _rebuild_weather_blocks(forecast: WeatherForecast, day_num: int, current_hour: float) -> void:
	for ch: Node in _blocks_row.get_children():
		ch.queue_free()
	var plan: Dictionary = forecast.get_day_plan(day_num)
	var active_block: int = WeatherForecast.block_for_hour(current_hour)
	var specs: Array[Array] = [
		[WeatherForecast.BLOCK_MORNING, "Manhã (06–12)", int(plan["morning"])],
		[WeatherForecast.BLOCK_AFTERNOON, "Tarde (12–18)", int(plan["afternoon"])],
		[WeatherForecast.BLOCK_NIGHT, "Noite (18–06)", int(plan["night"])],
	]
	for sp: Array in specs:
		var blk_idx: int = int(sp[0])
		var blk_label: String = String(sp[1])
		var kind: WeatherSystem.WeatherKind = int(sp[2]) as WeatherSystem.WeatherKind
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_stylebox_override("panel", _chip_style(kind, blk_idx == active_block))
		_blocks_row.add_child(chip)

		var lbl := Label.new()
		var now_tag: String = " •" if blk_idx == active_block else ""
		lbl.text = "%s%s\n%s" % [blk_label, now_tag, WeatherForecast.weather_short_name(kind)]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = _weather_text_color(kind)
		chip.add_child(lbl)


func _rebuild_spots_rows(journal: NomadJournal, counts: Dictionary) -> void:
	for ch: Node in _spots_box.get_children():
		ch.queue_free()

	var hdr := Label.new()
	hdr.text = "Pontos Cênicos (%d/%d descobertos · %d/%d selos de clipe):" % [
		int(counts["spots_discovered"]),
		int(counts["spots_total"]),
		int(counts["spots_conditions_done"]),
		int(counts["spots_conditions_total"]),
	]
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.modulate = Color(0.95, 0.86, 0.66)
	_spots_box.add_child(hdr)

	for sid: StringName in NomadJournal.SPOT_IDS:
		var discovered: bool = journal.is_spot_discovered(sid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_spots_box.add_child(row)

		var name_lbl := Label.new()
		name_lbl.text = "%s %s" % ["✔" if discovered else "○", NomadJournal.get_scenic_spot_name(sid)]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.modulate = Color(0.94, 0.92, 0.88) if discovered else Color(0.62, 0.62, 0.60)
		row.add_child(name_lbl)

		for cid: StringName in NomadJournal.SPOT_CONDITION_IDS:
			var has_c: bool = journal.has_spot_condition(sid, cid)
			var badge := Label.new()
			badge.text = "[%s]" % String(NomadJournal.SPOT_CONDITION_NAMES[cid])
			badge.add_theme_font_size_override("font_size", 11)
			badge.modulate = _condition_color(cid) if has_c else Color(0.45, 0.45, 0.45)
			row.add_child(badge)


func _format_checklist_section(
	header: String,
	ids: Array[StringName],
	names_map: Dictionary[StringName, String],
	unlocked_list: Array[StringName],
	mastered_list: Array[StringName]
) -> String:
	var lines: PackedStringArray = PackedStringArray([header + ":"])
	for item_id: StringName in ids:
		var has_it: bool = unlocked_list.has(item_id)
		var star: String = " ★" if mastered_list.has(item_id) else ""
		var label_str: String = String(names_map.get(item_id, String(item_id)))
		lines.append("  %s %s%s" % ["✔" if has_it else "○", label_str, star])
	return "\n".join(lines)


func _build_layout() -> void:
	var weather_hdr := _make_section_title("☀ PREVISÃO DO TEMPO")
	add_child(weather_hdr)

	var weather_card := PanelContainer.new()
	weather_card.add_theme_stylebox_override("panel", _card_style())
	add_child(weather_card)

	var w_vbox := VBoxContainer.new()
	w_vbox.add_theme_constant_override("separation", 6)
	weather_card.add_child(w_vbox)

	_weather_title_lbl = Label.new()
	_weather_title_lbl.add_theme_font_size_override("font_size", 12)
	_weather_title_lbl.modulate = Color(0.98, 0.94, 0.86)
	_weather_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w_vbox.add_child(_weather_title_lbl)

	_blocks_row = HBoxContainer.new()
	_blocks_row.add_theme_constant_override("separation", 6)
	w_vbox.add_child(_blocks_row)

	_tomorrow_lbl = Label.new()
	_tomorrow_lbl.add_theme_font_size_override("font_size", 11)
	_tomorrow_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w_vbox.add_child(_tomorrow_lbl)

	var sched_hdr := _make_section_title("📅 AGENDA SEMANAL DO CAMPING")
	add_child(sched_hdr)

	var sched_card := PanelContainer.new()
	sched_card.add_theme_stylebox_override("panel", _card_style())
	add_child(sched_card)

	_schedule_box = VBoxContainer.new()
	_schedule_box.add_theme_constant_override("separation", 4)
	sched_card.add_child(_schedule_box)

	_journal_hdr_lbl = _make_section_title("📓 DIÁRIO DO NÔMADE")
	add_child(_journal_hdr_lbl)

	_journal_bar = ProgressBar.new()
	_journal_bar.min_value = 0.0
	_journal_bar.max_value = 100.0
	_journal_bar.show_percentage = false
	_journal_bar.custom_minimum_size = Vector2(0.0, 10.0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.18, 0.17, 0.16, 0.95)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.94, 0.76, 0.38, 1.0)
	fg.set_corner_radius_all(4)
	_journal_bar.add_theme_stylebox_override("background", bg)
	_journal_bar.add_theme_stylebox_override("fill", fg)
	add_child(_journal_bar)

	_milestone_lbl = Label.new()
	_milestone_lbl.visible = false
	_milestone_lbl.add_theme_font_size_override("font_size", 12)
	_milestone_lbl.modulate = Color(1.0, 0.90, 0.44)
	add_child(_milestone_lbl)

	var journal_card := PanelContainer.new()
	journal_card.add_theme_stylebox_override("panel", _card_style())
	add_child(journal_card)

	var j_vbox := VBoxContainer.new()
	j_vbox.add_theme_constant_override("separation", 8)
	journal_card.add_child(j_vbox)

	_spots_box = VBoxContainer.new()
	_spots_box.add_theme_constant_override("separation", 3)
	j_vbox.add_child(_spots_box)

	_sounds_lbl = _make_body_label()
	j_vbox.add_child(_sounds_lbl)

	_recipes_lbl = _make_body_label()
	j_vbox.add_child(_recipes_lbl)

	_lots_lbl = _make_body_label()
	j_vbox.add_child(_lots_lbl)

	_fish_lbl = _make_body_label()
	j_vbox.add_child(_fish_lbl)


func _make_section_title(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.98, 0.84, 0.56)
	return lbl


func _make_body_label() -> Label:
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = Color(0.88, 0.86, 0.82)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


func _card_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.14, 0.13, 0.12, 0.92)
	s.border_color = Color(0.76, 0.66, 0.52, 0.25)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s


func _chip_style(kind: WeatherSystem.WeatherKind, is_now: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	match kind:
		WeatherSystem.WeatherKind.RAIN:
			s.bg_color = Color(0.14, 0.22, 0.34, 0.92)
		WeatherSystem.WeatherKind.CLOUDY:
			s.bg_color = Color(0.20, 0.22, 0.26, 0.92)
		_:
			s.bg_color = Color(0.26, 0.21, 0.12, 0.92)
	s.border_color = Color(1.0, 0.92, 0.60, 0.85) if is_now else Color(0.55, 0.52, 0.48, 0.35)
	s.set_border_width_all(2 if is_now else 1)
	s.set_corner_radius_all(6)
	s.content_margin_left = 6.0
	s.content_margin_right = 6.0
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	return s


func _weather_text_color(kind: WeatherSystem.WeatherKind) -> Color:
	match kind:
		WeatherSystem.WeatherKind.RAIN:
			return Color(0.72, 0.88, 1.0)
		WeatherSystem.WeatherKind.CLOUDY:
			return Color(0.84, 0.88, 0.94)
		_:
			return Color(1.0, 0.92, 0.64)


func _condition_color(cid: StringName) -> Color:
	match cid:
		&"rain":
			return Color(0.58, 0.84, 1.0)
		&"night":
			return Color(0.78, 0.72, 1.0)
		_:
			return Color(1.0, 0.88, 0.44)
