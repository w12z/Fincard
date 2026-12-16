extends SceneTree

const Docs := preload("res://tools/text_editor/documents.gd")
const Story := preload("res://tools/text_editor/story_index.gd")
const Editor := preload("res://tools/text_editor/editor.gd")
var failures := 0
var capture := ""
var temp := ""
var ui: Editor


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			capture = arg.trim_prefix("--capture=")
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failures += 1


func _snap(name: String) -> void:
	for i in 6:
		await process_frame
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture.path_join(name + ".png")) == OK, "Screenshot " + name)


func _copy_data() -> void:
	temp = ProjectSettings.globalize_path("user://editor-tests-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for folder in Docs.FOLDERS:
		var dest := temp.path_join(folder)
		DirAccess.make_dir_recursive_absolute(dest)
		for file in DirAccess.get_files_at("res://data/" + folder):
			if file.ends_with(".json"):
				var src := ProjectSettings.globalize_path("res://data/" + folder + "/" + file)
				_check(DirAccess.copy_absolute(src, dest.path_join(file)) == OK, "Copy " + src)


func _remove_test_files(path: String) -> void:
	if path.is_empty() or not path.begins_with(ProjectSettings.globalize_path("user://")):
		return
	for folder in Docs.FOLDERS:
		var dir := path.path_join(folder)
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				if file.ends_with(".json"):
					DirAccess.remove_absolute(dir.path_join(file))
			DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(path)


func _files() -> void:
	var db := Docs.new()
	_check(db.load_data(temp) == "", "Read project copy")
	var story := Story.new(db)
	var seen := {}
	for id in story.rows:
		for row in story.rows[id]:
			seen[row.key] = true
	var count := 0
	var edits := {}
	for key: String in db.records:
		if key.begins_with("events/") or key.begins_with("endings/"):
			_check(seen.has(key), "Missing story node " + key)
		var path: String = db.files[key]
		if not edits.has(path):
			edits[path] = {}
		for f in db.fields(key):
			edits[path][db.offsets[key] + f] = "测试 \"\\\n" + str(count)
			count += 1
	for path in edits:
		_check(Docs.patch_source(db.sources[path], edits[path]) != "", "Text-only validation " + path)
	print("Indexed ", seen.size(), " story nodes, ", count, " editable fields")
	_check(story.info("arcadia", "events/arcadia_ev_depositor_relief").turn == 22, "Delayed event turn")
	_check(story.info("example_country", "events/bay_ev_shipyard").turn == 7, "Shared follow-up")
	for route in story.routes:
		for chapter in Story.Chapters:
			var acts := 0
			var endings := 0
			for row in story.path_rows("arcadia", route, chapter):
				if row.kind == "ending":
					endings += 1
				elif row.route == route and row.chapter == chapter:
					acts += 1
			_check(acts == 5 and endings >= 4, "Branch completeness " + route + chapter)
	var card := "cards/starter_infrastructure"
	var path: String = db.files[card]
	var original: String = db.sources[path]
	var old := db.read(card, "description")
	_check(not db.edit(card, "effects.0.params.source", "不可写") and not db.edit(card, "cost", "0"), "Block rule changes")
	db.edit(card, "description", old + "改")
	db.revert(card)
	_check(db.changes.is_empty() and db.read(card, "description") == old, "Revert")
	var revised := "一行换行\n第二行「\\」\"重名\" ✨"
	db.edit(card, "description", revised)
	db.edit("scenarios/arcadia", "goal.description", "评审")
	db.edit("endings/arcadia/arcadia_public_fiscal", "title", "新尾声")
	db.edit("events/arcadia_ev_bank_panic", "choices.1.label", "新选项")
	var conflict: String = db.files["scenarios/arcadia"]
	Docs._write(conflict, db.sources[conflict] + "\n")
	_check(db.save() != "" and db.changes.size() == 4 and FileAccess.get_file_as_string(path) == original, "External change stops all writes")
	Docs._write(conflict, db.sources[conflict])
	_check(db.save() == "" and db.changes.is_empty(), "Multi-file save")
	_check(FileAccess.get_file_as_string(path) == original.replace(JSON.stringify(old), JSON.stringify(revised)), "Keep untouched bytes")
	_check(FileAccess.get_file_as_string(db.backup.path_join(card + ".json")) == original, "Recoverable backup")
	var check := Docs.new()
	_check(check.load_data(temp) == "" and check.read(card, "description") == revised, "Reload escaped string")
	_check(check.read("scenarios/arcadia", "goal.description") == "评审" and check.read("endings/arcadia/arcadia_public_fiscal", "title") == "新尾声", "Shared scenario file")
	_check(check.read("events/arcadia_ev_bank_panic", "choices.1.label") == "新选项", "Nested choice")
	_remove_test_files(db.backup)


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1370, 838)
	_copy_data()
	ui = Editor.new()
	ui.data_dir = temp
	root.add_child(ui)
	ui._jump("cards/after_construction_boom_cable")
	await _snap("card")
	_check("16" in ui.inspector.rules.text and "4" in ui.inspector.rules.text, "Real scaled GDP effect")
	var fill: Button
	for node in ui.form.find_children("*", "Button", true, false):
		if node.text == "填入自动短文":
			fill = node
	fill.pressed.emit()
	await process_frame
	_check("16" in ui.editing.face_text.text and fill.disabled, "Copy existing short rules for editing")
	ui.editing.face_text.text = "手写牌面，效果不变"
	ui.editing.face_text.text_changed.emit()
	ui._refresh()
	var face := ui.inspector.find_child("Effects", true, false) as ImpactText
	_check(face.plain_text == "手写牌面，效果不变" and "16" in ui.inspector.rules.text, "Custom face never overwrites the computed rule")
	ui.editing.description.text = "新的叙事"
	ui.editing.description.text_changed.emit()
	ui._jump("scenarios/arcadia")
	await _snap("map")
	ui._jump("events/after_construction_boom_5")
	await _snap("event")
	_check(ui.editing.has("choices.3.lock_reason"), "Edit lock reason")
	ui._jump("endings/arcadia/arcadia_public_construction")
	await _snap("ending")
	ui._jump("cards/after_construction_boom_cable")
	_check(ui.editing.description.text == "新的叙事", "Draft survives navigation")
	ui._review()
	await _snap("changes")
	ui.modal.get_ok_button().pressed.emit()
	await process_frame
	_check(ui.docs.changes.is_empty(), "Apply changes")
	var edited: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ui.docs.files[ui.current]))
	_check(edited.get("face_text") == "手写牌面，效果不变" and edited.description == "新的叙事", "Persist custom rules and flavor")
	var saved_card := CardDef.from_dict(edited)
	_check(saved_card.face_text == "手写牌面，效果不变" and saved_card.effects[0].params.cap == 16, "Load the custom face with unmodified effects")
	var ref := "events/after_construction_boom_5"
	_check(not ui.story.compatible(ref, "endings/arcadia/arcadia_public_fiscal"), "Shared flag cannot leak to a different route")
	_remove_test_files(ui.docs.backup)
	ui._jump("cards/route_employment_guarantee_law")
	_check(ui.inspector.rules.text.contains("就业保障"), "Use merged status text")
	ui._jump("statuses/employment_guarantee")
	ui._jump("aids/arcadia_aid_gold")
	ui._jump("scenarios/example_country")
	root.size = Vector2i(1060, 660)
	await _snap("small")
	_check(ui.size.x <= 1060, "Minimum window fits")
	for key in ui.docs.records:
		ui._jump(key)
		if key.begins_with("cards/"):
			var card: CardDef = ui.controller.cards[ui.docs.records[key].id]
			var expected := TextFormatter.effects_text(ui.controller.labels, card.effects, card.card_type)
			_check(ui.inspector.rules.text == expected and not expected.is_empty(), "Actual game rules " + key)
		if ui.history.size() % 12 == 0:
			await process_frame
	ui.free()
	await process_frame
	_files()
	_remove_test_files(temp)
	print("TEXT EDITOR TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))
