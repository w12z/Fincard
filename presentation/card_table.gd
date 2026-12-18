class_name CardTable
extends Control

const CARD_SIZE := Vector2(200, 160)
const MAX_WIDTH := 246.0
## 牌面右侧留白。下一张牌从文字区右缘开始，印刷规则永远不会被遮住。
const TEXT_INSET := 11.0
var _cards: Array[Button] = []
var _reveal_pending: bool = false
var _history_signature: String = ""
var _signature_ready: bool = false
var _hovered_index: int = -1
var _part_tweens: Array[Tween] = []
var _current_overlap: float = 0.0


class Pin extends Control:
	func _draw() -> void:
		draw_circle(Vector2(1, 3), 5.5, Color(0.17, 0.19, 0.20, 0.2), true, -1, true)
		draw_circle(Vector2.ZERO, 5.5, Color("826349"), true, -1, true)
		draw_circle(Vector2.ZERO, 4.5, Color("cda879"), true, -1, true)
		draw_circle(Vector2(-1, -1), 2.2, Color("fff3d2"), true, -1, true)


func _ready() -> void:
	resized.connect(_layout_cards)


func render(history: Array[StringName], definitions: Dictionary, labels: Dictionary, automatic_orders: Array = []) -> void:
	# Reserve a readable step. A crowded board scrolls instead of masking text.
	var minimum := Vector2(0 if history.is_empty() else CARD_SIZE.x + (CARD_SIZE.x - TEXT_INSET) * (history.size() - 1), 0.0)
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
	_clear_part_tweens()
	_hovered_index = -1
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
		button.tooltip_text = "%d. %s\n%s" % [index + 1, card.display_name, TextFormatter.effects_text(labels, card.effects, card.card_type)]
		var automatic := automatic_orders.has(index + 1)
		button.set_meta("automatic", automatic)
		if automatic:
			button.tooltip_text = "自动打出（免费）\n" + button.tooltip_text
		add_child(button)
		var face := CardFace.fill(button, card, labels, str(card.cost), str(card.political_cost), {"compact": true, "order": index + 1, "automatic": automatic})
		button.attach_face(face)
		var pin := Pin.new()
		pin.name = "DecreePin"
		pin.position = Vector2(CARD_SIZE.x / 2, 2)
		pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(pin)
		_cards.append(button)
		var card_index := _cards.size() - 1
		button.mouse_entered.connect(func() -> void:
			button.z_index = _cards.size() + 10
			_part_neighbors(card_index)
		)
		button.mouse_exited.connect(func() -> void:
			button.z_index = button.rest_z
			if _hovered_index == card_index:
				_part_neighbors(-1)
		)
	_layout_cards()
	if _cards.size() != previous_count and not _cards.is_empty() and get_parent() is ScrollContainer:
		call_deferred("_reveal_latest")


func _reveal_latest() -> void:
	if _reveal_pending:
		return
	_reveal_pending = true
	# Wait for container minimum sizes and scrollbar ranges to settle.
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	_reveal_pending = false
	if not _cards.is_empty() and get_parent() is ScrollContainer:
		get_parent().ensure_control_visible(_cards.back())


func _layout_cards() -> void:
	if _cards.is_empty():
		return
	const TABLE_ANGLES := [-0.036, 0.026, -0.018, 0.034, -0.028, 0.020]
	# Reflow at the native font size. Short boards use a wide decree slip;
	# taller boards give spare height to the illustration.
	var width := clampf(floorf(size.x / _cards.size()), CARD_SIZE.x, MAX_WIDTH)
	var extent := Vector2(width, clampf(floorf(size.y) - 21, CARD_SIZE.y, 240.0))
	var step := clampf((size.x - width) / maxf(1, _cards.size() - 1), width - TEXT_INSET, width - 2)
	_current_overlap = maxf(0.0, width - step)
	var start := maxf(0, (size.x - width - step * (_cards.size() - 1)) / 2)
	for index in _cards.size():
		var card: CardButton = _cards[index]
		card.size = extent
		card.get_node("DecreePin").position.x = width / 2
		card.position = Vector2(start + index * step, maxf(9, (size.y - extent.y) * 0.46) + float(index % 3) * 1.5).round()
		card.set_rest_pose(TABLE_ANGLES[index % TABLE_ANGLES.size()] * 0.62, index + 1)


func _clear_part_tweens() -> void:
	for tween in _part_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_part_tweens.clear()


func _part_neighbors(hovered_idx: int) -> void:
	_hovered_index = hovered_idx
	_clear_part_tweens()
	if not is_inside_tree():
		return
	var push := 0.0
	if hovered_idx >= 0 and hovered_idx < _cards.size() - 1 and _current_overlap > 12.0:
		push = minf(_current_overlap * 0.55, 56.0)
	for idx in _cards.size():
		var card := _cards[idx] as CardButton
		if not is_instance_valid(card) or not is_instance_valid(card._face):
			continue
		var target_offset := push if (push > 0.0 and idx > hovered_idx) else 0.0
		if UiTheme.reduced_motion:
			card._face.offset_left = 0
			card._face.offset_right = 0
			continue
		var tween := create_tween().set_parallel(true)
		tween.tween_property(card._face, "offset_left", target_offset, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(card._face, "offset_right", target_offset, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_part_tweens.append(tween)
