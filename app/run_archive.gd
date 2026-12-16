extends RefCounted
## A journal stores only player input. Replaying it also rebuilds pending choices,
## delayed effects, cabinet contributions and the exact next random draw.

const VERSION := 1
const MAX_BYTES := 4 * 1024 * 1024
const INVALID := "存档损坏或版本不兼容，原文件已保留。"
const WRITE_FAILED := "自动存档失败，请检查磁盘空间和写入权限。"

var path: String
var error := ""
var commands: Array = []


func _init(location: String) -> void:
	path = ProjectSettings.globalize_path(location)


func exists() -> bool:
	return FileAccess.file_exists(path)


func store(sim: Simulation, command: Command = null) -> void:
	error = ""
	if command == null:
		commands.clear()
	elif sim.state.run_status != GameState.RunStatus.RUNNING:
		commands.clear()
		if exists() and DirAccess.remove_absolute(path) != OK:
			error = "本局已结束，旧存档清理失败。"
		return
	else:
		# A legal command can return no events, e.g. choosing to remove a card.
		commands.append([command.kind, command.params.duplicate(true)])
	var body := JSON.stringify({
		"version": VERSION, "scenario": sim.state.scenario_id, "seed": str(sim.state.seed_value),
		"year": sim.state.year, "turn": sim.state.turn, "commands": commands,
		"checkpoint": _checkpoint(sim),
	})
	var contents := (body.sha256_text() + "\n" + body).to_utf8_buffer()
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		error = WRITE_FAILED
		return
	file.store_buffer(contents)
	file.flush()
	var complete := file.get_error() == OK and file.get_length() == contents.size()
	file.close()
	# The previous save remains intact until the complete file is ready.
	if not complete or DirAccess.rename_absolute(temp, path) != OK:
		error = WRITE_FAILED


func read(scenarios: Dictionary) -> Dictionary:
	if not exists():
		return {}
	error = INVALID
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES or file.get_length() < 65:
		return {}
	var checksum := file.get_line()
	var body := file.get_buffer(file.get_length() - file.get_position()).get_string_from_utf8()
	if body.sha256_text() != checksum:
		return {}
	var parser := JSON.new()
	if parser.parse(body) != OK or not parser.data is Dictionary:
		return {}
	var data: Dictionary = parser.data
	if data.get("version") != VERSION or not data.get("scenario") is String \
		or not scenarios.has(data.scenario) or not data.get("seed") is String \
		or not data.seed.is_valid_int() or not data.get("commands") is Array \
		or not data.get("checkpoint") is String or not data.get("year") is float \
		or not data.get("turn") is float:
		return {}
	error = ""
	return data


func replay(sim: Simulation, data: Dictionary, events: Array[Event]) -> bool:
	error = INVALID
	events.append_array(sim.start_run(StringName(data.scenario)))
	for record in data.commands:
		if not record is Array or record.size() != 2 or not record[0] is float \
			or not Command.Kind.values().has(int(record[0])) or not record[1] is Dictionary:
			return false
		var params: Dictionary = record[1]
		for key in params:
			match key:
				"picks":
					if not params[key] is Array or not params[key].all(func(p): return p is float):
						return false
				"token", "card_id", "aid_id":
					if not params[key] is String:
						return false
				_:
					if not params[key] is float:
						return false
		events.append_array(sim.apply_command(Command.new(int(record[0]), params)))
	if sim.state.run_status != GameState.RunStatus.RUNNING or _checkpoint(sim) != data.checkpoint:
		return false
	commands = data.commands
	error = ""
	return true


func _checkpoint(sim: Simulation) -> String:
	# The checksum detects interrupted writes. This second check catches a changed
	# reward pool or rule that would send a valid replay down a different path.
	var s := sim.state
	var rewards := []
	for group in s.pending_rewards:
		var choices := []
		for option: Reward in group.options:
			choices.append(option.id)
		rewards.append([group.type, group.get("removal_pending", false), choices])
	var members := []
	for cabinet in s.cabinets:
		members.append(cabinet.id)
	var aids := []
	for aid in s.aids:
		aids.append(aid.def.id)
	# Story and card text can be edited in the workshop between sessions.
	var flags := s.flags.duplicate()
	flags.erase("story_chronicle")
	var series := []
	for point in s.gdp_history:
		series.append([point.turn, point.gdp])
	return JSON.stringify([
		str(sim.rng._state), sim.turns.phase, s.scenario_id, s.year, s.turn, s.turn_in_year,
		s.budget, s.political_capital, s.indicators, s.hand, s.deck, s.discard,
		s.played_cards_this_turn, s.pending_event, rewards, members, aids, flags,
		s.cabinet_stats, series
	], "", true, true).sha256_text()
