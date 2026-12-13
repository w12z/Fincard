class_name ForecastChangePanel
extends PanelContainer

var data: Dictionary = {}
var _content: VBoxContainer
var _preview: VBoxContainer
var _pulse: Tween


func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.99, 0.95, 0.85, 0.56)
	style.border_color = UiTheme.BRASS
	style.set_border_width_all(0)
	style.border_width_left = 3
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	add_theme_stylebox_override("panel", style)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 8)
	add_child(_content)
	_preview = VBoxContainer.new()
	_preview.add_theme_constant_override("separation", 8)
	add_child(_preview)
	_preview.hide()
	hide()


func clear() -> void:
	data = {}
	UiTheme.clear_children(_content)
	end_preview()
	if _pulse != null:
		_pulse.kill()
	_content.modulate = Color.WHITE
	hide()


func show_pending(card_name: String) -> void:
	data = {}
	UiTheme.clear_children(_content)
	_content.add_child(ImpactText.create(card_name + " · 待选牌", UiTheme.ACCENT_DARK, 16))
	show()


func preview(card_name: String, sim: Simulation, baseline: GameState, projected: GameState) -> void:
	_content.hide()
	UiTheme.clear_children(_preview)
	if projected == null or baseline == null:
		_preview.add_child(ImpactText.create(card_name + " · 待选择", UiTheme.MUTED, 16))
	else:
		var changes: Array[Dictionary] = []
		for id in ForecastChange.INDICATORS:
			var before := sim.economy.value(baseline, id)
			var after := sim.economy.value(projected, id)
			if not is_equal_approx(before, after):
				changes.append({"id": id, "before": before, "after": after})
		_build(_preview, "单牌预览", card_name, changes, sim)
	_preview.show()
	show()


func end_preview() -> void:
	_preview.hide()
	_content.show()
	visible = not data.is_empty() or _content.get_child_count() > 0


func render(value: Dictionary, sim: Simulation, _labels: Dictionary) -> void:
	data = value
	UiTheme.clear_children(_content)
	if data.is_empty():
		hide()
		return
	_build(_content, "本牌影响", data["name"], data["rows"], sim)
	var drivers := PackedStringArray()
	for driver: Dictionary in data["drivers"]:
		drivers.append("%s  %s" % [driver["name"], TextFormatter.signed(driver["delta"])])
	_content.tooltip_text = "\n".join(drivers)
	show()
	if _pulse != null:
		_pulse.kill()
	_pulse = create_tween()
	_pulse.tween_property(_content, "modulate:a", 1.0, 0.24).from(0.35)


func _build(host: VBoxContainer, state: String, card_name: String, rows: Array, sim: Simulation) -> void:
	host.add_child(ImpactText.create("%s · %s" % [state, card_name], UiTheme.INK, 17))
	if rows.is_empty():
		host.add_child(ImpactText.create("经济预测不变", UiTheme.MUTED, 15))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 2)
	host.add_child(grid)
	for row: Dictionary in rows:
		var id: StringName = row["id"]
		var before := float(row["before"])
		var after := float(row["after"])
		var cue := TextFormatter.trend_cue(sim, id, before, after)
		var label := Label.new()
		var title := EconomyCalculation.short_name(id)
		label.text = title + " " + str(cue["text"])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", cue["color"])
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.tooltip_text = "%s预测  %s → %s\n%s %s" % [title, TextFormatter.fmt(before), TextFormatter.fmt(after), TextFormatter.signed(after - before), EconomyCalculation.unit(String(id))]
		grid.add_child(label)
