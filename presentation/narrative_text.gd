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


static func add_mixed(parent: Control, text: String, prose: String, width: float = 340) -> void:
	# Separate the exact authored prose, never infer it from digits or line
	# positions: surrounding mechanics may also contain ordinary Chinese text.
	var index := text.find(prose) if not prose.is_empty() else -1
	if index < 0:
		_add_rules(parent, text, width)
		return
	_add_rules(parent, text.substr(0, index).strip_edges(), width)
	var story := create(prose, UiTheme.TEXT, 16)
	story.custom_minimum_size.x = width
	parent.add_child(story)
	_add_rules(parent, text.substr(index + prose.length()).strip_edges(), width)


static func _add_rules(parent: Control, text: String, width: float) -> void:
	if text.is_empty():
		return
	var label := ImpactText.create(text)
	label.name = "Description"
	label.custom_minimum_size.x = width
	parent.add_child(label)
