class_name ResourceAmount
extends HBoxContainer

const BUDGET := preload("res://assets/icons/budget.svg")
const POLITICAL := preload("res://assets/icons/political.svg")

var _flash: Tween
var _preview: Label


func preview_change(delta: int) -> void:
	if _preview == null:
		_preview = Label.new()
		_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_preview.custom_minimum_size.x = 36
		_preview.add_theme_font_override("font", ImpactText.NUMBER_FONT)
		add_child(_preview)
	_preview.text = TextFormatter.signed(delta) if delta != 0 else ""
	_preview.add_theme_color_override("font_color", UiTheme.POSITIVE if delta > 0 else UiTheme.NEGATIVE)


static func create(resource: StringName, value: String, color: Color = UiTheme.TEXT, emphasize: bool = false) -> ResourceAmount:
	var display := ResourceAmount.new()
	display.name = "BudgetAmount" if resource == &"budget" else "PoliticalAmount"
	display.alignment = BoxContainer.ALIGNMENT_CENTER
	display.add_theme_constant_override("separation", 4)
	display.tooltip_text = "预算" if resource == &"budget" else "政治行动点"
	display.set_meta("resource", resource)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = BUDGET if resource == &"budget" else POLITICAL
	icon.custom_minimum_size = Vector2(22, 22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(icon)
	var amount := Label.new()
	amount.name = "Amount"
	amount.text = value
	amount.add_theme_color_override("font_color", color)
	if emphasize:
		amount.add_theme_color_override("font_color", ImpactText.GOLD)
		amount.add_theme_font_override("font", ImpactText.NUMBER_FONT)
	amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(amount)
	return display


func _make_custom_tooltip(for_text: String) -> Object:
	return ImpactText.tooltip(for_text)


## Tint the whole amount for a moment: gains read green, spending reads warm.
func flash(color: Color) -> void:
	if not is_inside_tree():
		return
	if _flash != null and _flash.is_valid():
		_flash.kill()
	modulate = color
	_flash = create_tween()
	_flash.tween_property(self, "modulate", Color.WHITE, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
