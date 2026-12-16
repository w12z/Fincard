extends SceneTree

const Editor := preload("res://tools/text_editor/editor.gd")


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	auto_accept_quit = false
	root.title = "Fincard  ·  文本工坊"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size = Vector2i(1060, 660)
	var screen := DisplayServer.screen_get_usable_rect()
	if screen.size.x > 0:
		root.size = Vector2i(mini(1440, screen.size.x - 30), mini(900, screen.size.y - 64))
		root.position = screen.position + (screen.size - root.size) / 2
	var editor := Editor.new()
	root.add_child(editor)
	root.close_requested.connect(editor.ask_quit)
