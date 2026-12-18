class_name CardPreview
extends RefCounted


static func name_label(card: CardDef) -> Label:
	var label := Label.new()
	label.name = "CardName"
	label.text = card.display_name
	label.add_theme_font_override("font", UiTheme.card_title_font())
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", UiTheme.card_type_color(card.card_type))
	return label


static func build(details: String, budget: String, political: String, card: CardDef = null, labels: Dictionary = {}, aid: bool = false, show_art: bool = true) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.asymmetric_panel_style(Color("fdfaf3"), UiTheme.rarity_color(card.rarity) if card != null else UiTheme.PANEL_BORDER, 3 if card != null else 1, 14, 10))
	var content := VBoxContainer.new()
	panel.add_child(content)
	content.add_theme_constant_override("separation", 8)
	if not aid:
		var costs := HBoxContainer.new()
		costs.add_theme_constant_override("separation", 16)
		costs.add_child(ResourceAmount.create(&"budget", budget, UiTheme.TEXT, true))
		costs.add_child(ResourceAmount.create(&"political", political, UiTheme.TEXT, true))
		content.add_child(costs)
	if card != null:
		content.add_child(name_label(card))
		if show_art:
			content.add_child(ArtAssets.card_picture(card.art_id if card.art_id != &"" else card.id, 150))
		var type_label := Label.new()
		type_label.text = "外援" if aid else TextFormatter.card_type_name(labels, card.card_type)
		if card.is_project:
			type_label.text += " · 工程"
		if card.once_per_run:
			type_label.text += " · 一次性"
		type_label.add_theme_color_override("font_color", UiTheme.TEXT)
		content.add_child(type_label)
	var lines := details.split("\n")
	if card != null:
		var cleaned := PackedStringArray()
		for line in lines:
			if line == card.display_name or line.ends_with(". " + card.display_name):
				continue
			cleaned.append(line)
		lines = cleaned
	var description := TextFormatter.compact_indicators("\n".join(lines), labels)
	if card != null and card.once_per_run:
		description += "\n打出后移除所有同名牌，仍可自动重打。"
	NarrativeText.add_sections(content, card.description if card != null else "", description)
	return panel
