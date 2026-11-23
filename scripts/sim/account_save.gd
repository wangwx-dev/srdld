extends RefCounted
class_name AccountSave

const VERSION := 3
const AUTO_PATH := "user://diary_auto.json"
const SLOTS := 8


static func manual_path(slot: int) -> String:
	return "user://diary_manual_%d.json" % clampi(slot, 1, SLOTS)


static func save_to_path(sim: AccountSim, path: String) -> Dictionary:
	var state := sim.state_dict()
	var envelope := {"version": VERSION, "checksum": SaveGame.checksum(state), "state": state}
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "code": "io", "message": "无法写入存档"}
	file.store_string(JSON.stringify(envelope))
	file.close()
	var check := from_text(FileAccess.get_file_as_string(tmp), sim.rules)
	if not check.get("ok", false):
		DirAccess.remove_absolute(tmp)
		return {"ok": false, "code": "verify", "message": "刚写下的存档校验失败，原来的档还在。"}
	var bak := path + ".bak"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(bak)
		var parked := DirAccess.rename_absolute(path, bak)
		if parked != OK:
			DirAccess.remove_absolute(tmp)
			return {"ok": false, "code": "io", "message": "无法替换旧存档"}
	var renamed := DirAccess.rename_absolute(tmp, path)
	if renamed != OK:
		if FileAccess.file_exists(bak):
			DirAccess.rename_absolute(bak, path)
		return {"ok": false, "code": "io", "message": "存档没有替换成功，旧档已留着。"}
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(bak)
	return {"ok": true, "code": "saved"}


static func load_from_path(path: String, rules: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "code": "missing", "message": "没有这个存档"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "code": "io", "message": "无法读取存档"}
	return from_text(file.get_as_text(), rules)


static func peek(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "code": "missing"}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "bad_json", "message": "存档损坏"}
	var envelope: Dictionary = parsed
	if int(envelope.get("version", 0)) != VERSION or typeof(envelope.get("state", null)) != TYPE_DICTIONARY:
		return {"ok": false, "code": "bad_version", "message": "这是旧规则的存档，不能接着玩。"}
	var state: Dictionary = envelope["state"]
	if str(envelope.get("checksum", "")) != SaveGame.checksum(state):
		return {"ok": false, "code": "bad_checksum", "message": "存档损坏"}
	return {
		"ok": true,
		"name": str(state.get("player_name", "")),
		"day": int(int(state.get("clock_minutes", 0)) / AccountSim.DAY) + 1,
		"money": int(state.get("money", 0)),
		"phase": str(state.get("phase", "")),
	}


static func from_text(text: String, rules: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "bad_json", "message": "存档不是有效的记录"}
	var envelope: Dictionary = parsed
	if int(envelope.get("version", 0)) != VERSION:
		return {"ok": false, "code": "bad_version", "message": "这是旧规则或别的版本的存档，不能读进现在这局。"}
	if typeof(envelope.get("state", null)) != TYPE_DICTIONARY:
		return {"ok": false, "code": "missing_field", "message": "存档缺少内容"}
	var state: Dictionary = envelope["state"]
	if str(envelope.get("checksum", "")) != SaveGame.checksum(state):
		return {"ok": false, "code": "bad_checksum", "message": "存档校验失败，没有加载。"}
	var field := _validate(state)
	if field != "":
		return {"ok": false, "code": "bad_field", "message": "存档字段无效：%s" % field}
	return {"ok": true, "sim": AccountSim.from_state(rules, state)}


static func _validate(state: Dictionary) -> String:
	for key in ["schema", "seed", "rng", "player_name", "gender", "clock_minutes", "money", "phase", "works", "series", "ledger", "settled", "furniture"]:
		if not state.has(key):
			return "missing:%s" % key
	if int(state["schema"]) != 3:
		return "schema"
	if str(state["gender"]) not in ["f", "m"]:
		return "gender"
	if int(state["money"]) < 0:
		return "money"
	if str(state["phase"]) not in ["playing", "lost"]:
		return "phase"
	if typeof(state["works"]) != TYPE_ARRAY or typeof(state["ledger"]) != TYPE_DICTIONARY:
		return "works"
	return ""
