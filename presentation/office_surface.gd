extends Control
## Keep the hardware, pen and envelope proportional when the log changes width.
## Only the blank center strip stretches horizontally.
var _texture: Texture2D
var _empty: VBoxContainer


func _init(board: bool) -> void:
	name = "DecreeBoard" if board else "ProposalDesk"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture = UiTheme.texture_of("decree_board" if board else "proposal_desk")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if board:
		_empty = VBoxContainer.new()
		_empty.name = "EmptyBoard"
		_empty.alignment = BoxContainer.ALIGNMENT_CENTER
		_empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_empty)
		var seal := TextureRect.new()
		seal.texture = ArtAssets.texture("res://assets/icons/political.svg")
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.custom_minimum_size = Vector2(38, 38)
		seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		seal.modulate = Color(0.85, 0.83, 0.82, 0.48)
		_empty.add_child(seal)
		var title := Label.new()
		title.text = "本回合尚未签发政令"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_override("font", NarrativeText.FONT)
		title.add_theme_font_size_override("font_size", 20)
		title.add_theme_color_override("font_color", Color("787974"))
		_empty.add_child(title)
		UiTheme.ignore_mouse(_empty)


func set_empty(empty: bool) -> void:
	_empty.visible = empty


func _draw() -> void:
	if _texture == null or size.x <= 0 or size.y <= 0:
		return
	var src := _texture.get_size()
	var wing := roundf(src.x * 0.24)
	var edge := minf(roundf(wing * size.y / src.y), floorf(size.x * 0.40))
	var a := [0.0, wing, src.x - wing, src.x]
	var b := [0.0, edge, size.x - edge, size.x]
	for i in 3:
		var rect := Rect2(b[i], 0, b[i + 1] - b[i], size.y)
		var source := Rect2(a[i], 0, a[i + 1] - a[i], src.y)
		draw_texture_rect_region(_texture, rect, source, Color(1.0, 1.0, 1.0, 0.80))
