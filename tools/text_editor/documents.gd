extends RefCounted
## A record is one card, event, scenario or ending. Endings share their scenario's
## file, so edits are grouped by file before checking for conflicts or writing.
const FOLDERS := ["cards", "aids", "statuses", "events", "scenarios"]
const FIELDS := {
	"cards": ["display_name", "face_text", "description"],
	"aids": ["display_name", "description"],
	"statuses": ["display_name", "description", "detail", "flavor_text"],
	"events": ["act", "title", "description", "story_log"],
	"scenarios": ["display_name", "description", "goal.description"],
	"endings": ["title", "subtitle", "epilogue"],
}
const CHOICE_FIELDS := ["label", "description", "lock_reason", "story_log"]
const BACKUPS := "user://text_editor_backups"

var root_dir: String
var records := {}
var files := {}
var sources := {}
var offsets := {}
var changes := {}
var backup := ""


func load_data(directory: String = "res://data") -> String:
	root_dir = ProjectSettings.globalize_path(directory)
	for folder in FOLDERS:
		var dir := root_dir.path_join(folder)
		var names := DirAccess.get_files_at(dir)
		if names.is_empty():
			return "找不到数据目录  " + dir
		for file in names:
			if not file.ends_with(".json"):
				continue
			var path := dir.path_join(file)
			var raw := FileAccess.get_file_as_string(path)
			var json := JSON.new()
			if json.parse(raw) != OK or not json.data is Dictionary or not json.data.has("id"):
				return "无法解析 %s  第 %d 行  %s" % [path, json.get_error_line(), json.get_error_message()]
			var key: String = folder + "/" + str(json.data.id)
			if records.has(key):
				return "重复的 ID  " + key
			records[key] = json.data
			if folder == "cards" and not json.data.has("face_text"):
				json.data["face_text"] = ""
			files[key] = path
			sources[path] = raw
			offsets[key] = ""
			if folder == "scenarios":
				var endings: Array = json.data.get("endings", [])
				for i in endings.size():
					var end_key := "endings/%s/%s" % [json.data.id, endings[i].id]
					if records.has(end_key):
						return "重复的结局  " + end_key
					records[end_key] = endings[i]
					files[end_key] = path
					offsets[end_key] = "endings.%d." % i
	return ""


func title(key: String) -> String:
	var d: Dictionary = records[key]
	return d.get("title", d.get("display_name", d.id))


static func _parent(d: Dictionary, field: String) -> Variant:
	var parts := field.split(".")
	var node: Variant = d
	for i in parts.size() - 1:
		if node is Array:
			node = node[int(parts[i])]
		else:
			node = node.get(parts[i])
		if node == null:
			return null
	return node


static func _get_field(d: Dictionary, field: String) -> Variant:
	var owner: Variant = _parent(d, field)
	return owner.get(field.get_slice(".", field.count("."))) if owner is Dictionary else null


func fields(key: String) -> Array[String]:
	var kind := key.get_slice("/", 0)
	var result: Array[String] = []
	for f in FIELDS[kind]:
		if _get_field(records[key], f) is String:
			result.append(f)
	if kind == "events":
		var choices: Array = records[key].get("choices", [])
		for i in choices.size():
			for f in CHOICE_FIELDS:
				if choices[i].get(f) is String:
					result.append("choices.%d.%s" % [i, f])
	if kind == "scenarios":
		for chapter in records[key].get("goal", {}).get("review", {}):
			var f := "goal.review.%s.description" % chapter
			if _get_field(records[key], f) is String:
				result.append(f)
	return result


func read(key: String, field: String) -> String:
	return _get_field(records[key], field)


func edit(key: String, field: String, value: String) -> bool:
	if not records.has(key) or field not in fields(key):
		return false
	var owner: Dictionary = _parent(records[key], field)
	var name := field.get_slice(".", field.count("."))
	var patch: Dictionary = changes.get(key, {})
	if not patch.has(field):
		patch[field] = owner[name]
	owner[name] = value
	if patch[field] == value:
		patch.erase(field)
	if patch.is_empty():
		changes.erase(key)
	else:
		changes[key] = patch
	return true


func revert(key: String) -> void:
	for field in changes.get(key, {}).keys():
		edit(key, field, changes[key][field])


# Give each JSON string value a unique index, leaving object keys untouched.
# Parsing this second copy locates the exact token even for repeated text or
# escaped quotes. Only changed tokens are replaced in the original byte layout.
static func patch_source(raw: String, edits: Dictionary) -> String:
	# Cards predate optional hand-written short rules. Insert their single
	# missing field using the object's existing indentation, only on first use.
	if edits.has("face_text") and not JSON.parse_string(raw).has("face_text"):
		var first := raw.find('"')
		var indent := raw.substr(raw.find("{") + 1, first - raw.find("{") - 1)
		raw = raw.left(first) + '"face_text": "",' + indent + raw.substr(first)
	var regex := RegEx.create_from_string(r'"(?:[^"\\]|\\.)*"(\s*:)?')
	var tokens: Array[RegExMatch] = []
	var indexed := ""
	var start := 0
	for token in regex.search_all(raw):
		if token.get_start(1) >= 0:
			continue
		indexed += raw.substr(start, token.get_start() - start) + str(tokens.size())
		tokens.append(token)
		start = token.get_end()
	var locations: Dictionary = JSON.parse_string(indexed + raw.substr(start))
	var expected: Dictionary = JSON.parse_string(raw)
	var replacements := {}
	for field: String in edits:
		var parent: Dictionary = _parent(expected, field)
		var last := field.get_slice(".", field.count("."))
		if not parent.get(last) is String or not edits[field] is String:
			return ""
		parent[last] = edits[field]
		replacements[int(_get_field(locations, field))] = JSON.stringify(edits[field])
	var output := ""
	start = 0
	for i in tokens.size():
		if replacements.has(i):
			output += raw.substr(start, tokens[i].get_start() - start) + replacements[i]
			start = tokens[i].get_end()
	output += raw.substr(start)
	return output if JSON.parse_string(output) == expected else ""


static func _write(path: String, data: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(data)
	f.close()
	return FileAccess.get_file_as_string(path) == data


func save() -> String:
	if changes.is_empty():
		return ""
	var grouped := {}
	for key in changes:
		var file: String = files[key]
		if not grouped.has(file):
			grouped[file] = {}
		for field: String in changes[key]:
			var value := read(key, field)
			if value.strip_edges().is_empty() and field.split(".")[-1] in ["display_name", "title", "label"]:
				return "%s 的名称或选项不能为空。" % key
			grouped[file][offsets[key] + field] = value
	var output := {}
	for path in grouped:
		if FileAccess.get_file_as_string(path) != sources[path]:
			return "文件已在外部更改，未保存。请复制草稿后重新加载。\n" + path
		output[path] = patch_source(sources[path], grouped[path])
		if output[path] == "":
			return "校验失败，未保存。\n" + path
	backup = ProjectSettings.globalize_path(BACKUPS).path_join(Time.get_datetime_string_from_system().replace(":", "-") + "-" + str(Time.get_ticks_usec()))
	for path: String in output:
		var copy := backup.path_join(path.get_base_dir().get_file()).path_join(path.get_file())
		if DirAccess.make_dir_recursive_absolute(copy.get_base_dir()) != OK or not _write(copy, sources[path]):
			return "无法备份，未保存。\n" + copy
	# Replace one file atomically. Successfully saved records are removed from
	# the draft even if a later write fails, so retrying never rolls them back.
	for path: String in output:
		var temp := path + ".%d.tmp" % OS.get_process_id()
		if not _write(temp, output[path]) or FileAccess.get_file_as_string(path) != sources[path] or DirAccess.rename_absolute(temp, path) != OK:
			if FileAccess.file_exists(temp):
				DirAccess.remove_absolute(temp)
			return "写入失败或文件发生变化。未保存的草稿仍保留。\n" + path
		sources[path] = output[path]
		for key in changes.keys():
			if files[key] == path:
				changes.erase(key)
	return ""
