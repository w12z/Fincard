class_name CardTable
extends Control

const CARD_SIZE := Vector2(200, 260)
const MIN_STEP := 44.0
const MAX_STEP := 196.0
var _cards: Array[Button] = []
var _reveal_pending: bool = false
var _history_signature: String = ""
var _signature_ready: bool = false


func _ready() -> void:
	resized.connect(_layout_cards)


func render(history: Array[StringName], definitions: Dictionary, labels: Dictionary, automatic_orders: Array = []) -> void:
	var minimum := Vector2(0 if history.is_empty() else CARD_SIZE.x + MIN_STEP * (history.size() - 1), CARD_SIZE.y + 34)
	if custom_minimum_size != minimum:
		custom_minimum_size = minimum
	var ids := PackedStringArray()
	for card_id in history:
		ids.append(String(card_id))
	var signature := "|".join(ids) + ":" + var_to_str(automatic_orders)
	if _signature_ready and signature == _history_signature:
		return
	_history_signature = signature
	_signature_ready = true
	var previous_count := _cards.size()
	UiTheme.clear_children(self)
	_cards.clear()
	for index in history.size():
		var card: CardDef = definitions.get(history[index])
		if card == null:
			continue
		var button := CardButton.new()
		button.preview_card = card
		button.preview_labels = labels
		button.preview_budget = str(card.cost)
		button.preview_political = str(card.political_cost)
		button.custom_minimum_size = CARD_SIZE
		button.size = CARD_SIZE
		button.clip_contents = false
		button.mouse_default_cursor_shape = Control.CURSOR_HELP
		CardFace.style(button, card.rarity)
		button.set_meta("card_id", card.id)
		button.set_meta("play_order", index + 1)
		button.tooltip_text = "%d. %s\n%s\n%s" % [index + 1, card.display_name, card.description, TextFormatter.effects_text(labels, card.effects, card.card_type)]
		var automatic := automatic_orders.has(index + 1)
		if automatic:
			button.tooltip_text = "自动打出（免费）\n" + button.tooltip_text
		add_child(button)
		var face := CardFace.fill(button, card, labels, str(card.cost), str(card.political_cost), {"compact": true, "order": index + 1, "automatic": automatic})
		button.attach_face(face)
		_cards.append(button)
		button.mouse_entered.connect(func() -> void: button.z_index = _cards.size() + 10)
		button.mouse_exited.connect(func() -> void: button.z_index = button.rest_z)
	_layout_cards()
	if _cards.size() != previous_count and not _cards.is_empty() and get_parent() is ScrollContainer:
		call_deferred("_reveal_latest")


func _reveal_latest() -> void:
	if _reveal_pending:
		return
	_reveal_pending = true
	# Wait for container minimum sizes and scrollbar ranges to settle.
	await get_tree().process_frame
	await get_tree().process_frame
	_reveal_pending = false
	if not _cards.is_empty() and get_parent() is ScrollContainer:
		get_parent().ensure_control_visible(_cards.back())


func _layout_cards() -> void:
	if _cards.is_empty():
		return
	const TABLE_ANGLES := [-0.036, 0.026, -0.018, 0.034, -0.028, 0.020]
	var step := minf(MAX_STEP, maxf(MIN_STEP, (size.x - CARD_SIZE.x) / maxf(1, _cards.size() - 1)))
	var start := maxf(0, (size.x - CARD_SIZE.x - step * (_cards.size() - 1)) / 2)
	for index in _cards.size():
		var card: CardButton = _cards[index]
		card.position = Vector2(start + index * step, maxf(14, (size.y - CARD_SIZE.y) * 0.4) + float((index * 5) % 4) * 3.5).round()
		card.set_rest_pose(TABLE_ANGLES[index % TABLE_ANGLES.size()], index + 1)
