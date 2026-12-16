class_name ImpactButton
extends Button


var prose := ""


func _make_custom_tooltip(for_text: String) -> Object:
	if prose == "":
		return ImpactText.tooltip(for_text)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_style(Color.WHITE, UiTheme.PANEL_BORDER, 8, 1, 14))
	var content := VBoxContainer.new()
	panel.add_child(content)
	NarrativeText.add_sections(content, prose, for_text)
	return panel
