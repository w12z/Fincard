class_name NarrativeText
extends Label
## Story prose only. Costs, effects and controls retain the UI/numeric fonts.

const FONT := preload("res://assets/fonts/SourceHanSerifCN-Regular.otf")


static func create(value: String, color: Color = UiTheme.TEXT, font_size: int = 18) -> NarrativeText:
	var label := NarrativeText.new()
	label.name = "Narrative"
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 5)
	return label


static func add_sections(parent: Control, prose: String, rules: String, width: float = 340) -> void:
	if not prose.is_empty():
		var story := create(prose, UiTheme.TEXT, 16)
		story.custom_minimum_size.x = width
		parent.add_child(story)
	if rules.is_empty():
		return
	if not prose.is_empty():
		parent.add_child(HSeparator.new())
	var label := ImpactText.create(rules)
	label.name = "Description"
	label.custom_minimum_size.x = width
	parent.add_child(label)
