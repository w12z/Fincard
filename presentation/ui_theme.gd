class_name UiTheme
extends RefCounted

const BG_TOP := Color("eaf3ff")
const BG_BOTTOM := Color("fff6e9")
const TEXT := Color("1f2a37")
const MUTED := Color("64748b")
const ACCENT := Color("2f6fed")
const ACCENT_DARK := Color("1e4fc4")
const POSITIVE := Color("1a9e6a")
const NEGATIVE := Color("e5484d")
const WARNING := Color("e08a00")
const PANEL_BG := Color("ffffff")
const PANEL_BORDER := Color("d6e4f0")
const CARD_BORDER := Color("9ec2f5")
const EVENT_BG := Color("fff8ed")
const EVENT_BORDER := Color("d9ba86")
const EVENT_ACCENT := Color("936329")

const TYPE_INVESTMENT := Color("2563b8")
const TYPE_POLICY := Color("0e7d7a")
const TYPE_REFORM := Color("7a3fb0")

const TYPE_COLORS := {
	"investment": TYPE_INVESTMENT,
	"policy": TYPE_POLICY,
	"reform": TYPE_REFORM,
}


static func card_type_color(type_id: StringName) -> Color:
	return TYPE_COLORS.get(String(type_id), TYPE_INVESTMENT)


static func rarity_color(rarity: StringName) -> Color:
	return {&"common": Color("737373"), &"rare": Color("2563b8"), &"legendary": Color("b58112"), &"special": Color("d9363e")}.get(rarity, Color("737373"))


static func modifier_color(index: int) -> Color:
	# Nearby cool hues, staggered by position rather than effect category.
	const HUES := [0.60, 0.66, 0.56, 0.63, 0.69, 0.58, 0.65]
	return Color.from_hsv(HUES[index % HUES.size()], 0.48, 0.68)


static func style_modifier_badge(badge: Button, index: int) -> void:
	var color := modifier_color(index)
	for state in ["normal", "hover", "pressed", "focus"]:
		var background := Color.WHITE.lerp(color, 0.10 if state == "normal" else 0.20)
		badge.add_theme_stylebox_override(state, button_style(background, Color.WHITE.lerp(color, 0.55), 9, 6, 6))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		badge.add_theme_color_override(state, color)


static func style_recent_modifier_badge(badge: Button, current_turn: bool) -> void:
	var border := Color("0fb4c5") if current_turn else Color("dca52d")
	var background := Color("d8faff") if current_turn else Color("fff3c4")
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := button_style(background if state == "normal" else background.darkened(0.035), border, 6, 3, 3)
		style.set_border_width_all(2)
		badge.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		badge.add_theme_color_override(state, border.darkened(0.15))


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14

	theme.set_stylebox("panel", "PanelContainer", panel_style(PANEL_BG, PANEL_BORDER, 12, 1, 10))
	theme.set_stylebox("panel", "Panel", panel_style(PANEL_BG, PANEL_BORDER, 12, 1, 10))
	theme.set_type_variation("EventPanel", "PanelContainer")
	theme.set_stylebox("panel", "EventPanel", panel_style(EVENT_BG, EVENT_BORDER, 12, 2, 10))
	theme.set_type_variation("EventChoice", "Button")
	theme.set_stylebox("normal", "EventChoice", button_style(Color("fffdf8"), EVENT_BORDER, 8, 12, 10))
	theme.set_stylebox("hover", "EventChoice", button_style(Color("fff0d6"), EVENT_ACCENT, 8, 12, 10))
	theme.set_stylebox("pressed", "EventChoice", button_style(Color("f4e3c5"), EVENT_ACCENT, 8, 12, 10))
	theme.set_stylebox("focus", "EventChoice", panel_style(Color.TRANSPARENT, EVENT_ACCENT, 8, 2, 0))
	theme.set_stylebox("disabled", "EventChoice", button_style(Color("f2eee7"), Color("ded5c7"), 8, 12, 10))
	theme.set_color("font_hover_color", "EventChoice", EVENT_ACCENT)
	theme.set_color("font_pressed_color", "EventChoice", EVENT_ACCENT)
	theme.set_color("font_focus_color", "EventChoice", EVENT_ACCENT)

	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("default_color", "RichTextLabel", TEXT)
	theme.set_constant("line_separation", "RichTextLabel", 3)

	theme.set_stylebox("normal", "Button", button_style(Color("ffffff"), Color("c7d7ea"), 8, 12, 6))
	theme.set_stylebox("hover", "Button", button_style(Color("eaf1fd"), ACCENT, 8, 12, 6))
	theme.set_stylebox("pressed", "Button", button_style(Color("d7e6fb"), ACCENT_DARK, 8, 12, 6))
	theme.set_stylebox("disabled", "Button", button_style(Color("f1f3f6"), Color("e2e8f0"), 8, 12, 6))
	theme.set_stylebox("focus", "Button", button_style(Color("eaf1fd"), ACCENT, 8, 12, 6))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", ACCENT_DARK)
	theme.set_color("font_pressed_color", "Button", ACCENT_DARK)
	theme.set_color("font_focus_color", "Button", ACCENT_DARK)
	theme.set_color("font_disabled_color", "Button", MUTED)
	theme.set_stylebox("panel", "TooltipPanel", panel_style(Color.WHITE, Color("64748b"), 8, 1, 12))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)
	theme.set_font_size("font_size", "TooltipLabel", 14)

	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_stylebox("normal", "PrimaryButton", button_style(ACCENT, ACCENT, 8, 16, 8))
	theme.set_stylebox("hover", "PrimaryButton", button_style(ACCENT_DARK, ACCENT_DARK, 8, 16, 8))
	theme.set_stylebox("pressed", "PrimaryButton", button_style(ACCENT_DARK, ACCENT_DARK, 8, 16, 8))
	theme.set_stylebox("disabled", "PrimaryButton", button_style(Color("b9c9e6"), Color("b9c9e6"), 8, 16, 8))
	theme.set_stylebox("focus", "PrimaryButton", button_style(ACCENT_DARK, ACCENT_DARK, 8, 16, 8))
	theme.set_color("font_color", "PrimaryButton", Color("ffffff"))
	theme.set_color("font_hover_color", "PrimaryButton", Color("ffffff"))
	theme.set_color("font_pressed_color", "PrimaryButton", Color("ffffff"))
	theme.set_color("font_focus_color", "PrimaryButton", Color("ffffff"))
	theme.set_color("font_disabled_color", "PrimaryButton", Color("eef3fb"))

	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_color("font_hover_color", "CheckBox", ACCENT_DARK)
	theme.set_color("font_pressed_color", "CheckBox", ACCENT_DARK)

	theme.set_type_variation("CountryButton", "Button")
	theme.set_stylebox("normal", "CountryButton", panel_style(PANEL_BG, PANEL_BORDER, 18, 1, 0))
	theme.set_stylebox("hover", "CountryButton", panel_style(Color("f5f9ff"), ACCENT, 18, 2, 0))
	theme.set_stylebox("pressed", "CountryButton", panel_style(Color("e8f0fc"), ACCENT_DARK, 18, 2, 0))
	theme.set_stylebox("focus", "CountryButton", panel_style(Color(0, 0, 0, 0), ACCENT, 18, 2, 0))
	theme.set_type_variation("CountryPanel", "PanelContainer")
	theme.set_stylebox("panel", "CountryPanel", panel_style(PANEL_BG, PANEL_BORDER, 18, 1, 24))
	theme.set_type_variation("CabinetPortrait", "Button")
	theme.set_stylebox("normal", "CabinetPortrait", panel_style(Color("233348"), Color("bfa777"), 9, 2, 0))
	theme.set_stylebox("hover", "CabinetPortrait", panel_style(Color("304560"), Color("efcf8c"), 9, 3, 0))
	theme.set_stylebox("pressed", "CabinetPortrait", panel_style(Color("304560"), ACCENT, 9, 3, 0))
	theme.set_stylebox("focus", "CabinetPortrait", panel_style(Color(0, 0, 0, 0), ACCENT, 9, 3, 0))
	theme.set_type_variation("AidButton", "Button")
	theme.set_stylebox("normal", "AidButton", button_style(Color("fff4df"), Color("d6ad61"), 10, 8, 8))
	theme.set_stylebox("hover", "AidButton", button_style(Color("ffebc4"), WARNING, 10, 8, 8))

	return theme


static func gradient_background() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([BG_TOP, BG_BOTTOM])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 256
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 1.0)
	return texture


static func panel_style(bg: Color, border: Color, radius: int, border_width: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	style.shadow_color = Color(0.1, 0.2, 0.35, 0.08)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	return style


static func button_style(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


static func ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			ignore_mouse(child)


static func clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
