extends Node

var shots: ShotUtil
var play
var failed := false


func _ready() -> void:
	shots = ShotUtil.new()
	add_child(shots)
	var args := OS.get_cmdline_user_args()
	var small := args.has("--small")
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(844, 390) if small else Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	play = load("res://scenes/play.tscn").instantiate()
	add_child(play)
	await get_tree().process_frame
	await get_tree().process_frame
	play._layout()
	var prefix := "small" if small else "desk"
	await _shot("%s_01_title" % prefix)
	if not await _click("start_game"):
		await _fail("start")
		return
	if _button("confirm_yes") != null:
		if not await _click("confirm_yes"):
			await _fail("confirm start")
			return
	await _shot("%s_02_room" % prefix)
	if not await _click("hot_computer"):
		await _fail("computer")
		return
	await _shot("%s_03_computer" % prefix)
	if not await _click("start_series"):
		await _fail("series")
		return
	for step in 3:
		if _button("fix_issue") != null and step == 0:
			if not await _click("fix_issue"):
				await _fail("fix")
				return
			if _button("note_ok") != null:
				await _click("note_ok")
		if not await _click("work_segment"):
			await _fail("segment %d" % step)
			return
	if not await _click("publish_work"):
		await _fail("publish")
		return
	await _shot("%s_04_published" % prefix)
	if not small:
		await _click("back_room")
		await _click("hot_bed")
		await _click("sleep")
		await _click("note_ok")
		await _click("hot_bed")
		await _click("sleep")
		await _click("note_ok")
		await _click("hot_computer")
		await _click("open_works")
		await _click("work_w1")
		await _shot("desk_05_works")
		await _click("open_account")
		await _shot("desk_06_account")
		await _click("back_room")
		await _click("hot_door")
		await _shot("desk_07_city")
		await _click("city_park")
		await _shot("desk_08_park")
		await _click("depart")
		if _button("do_activity") != null:
			await _click("do_activity")
			if _button("note_ok") != null:
				await _click("note_ok")
		if _button("return_home") != null:
			await _click("return_home")
			if _button("note_ok") != null:
				await _click("note_ok")
		await _click("hot_bed")
		await _click("nap")
		if _button("note_ok") != null:
			await _click("note_ok")
		await _click("hot_door")
		await _click("city_mall")
		await _click("depart")
		await _click("open_shop")
		await _shot("desk_09_shop")
		if _button("upgrade_bed") != null and not _button("upgrade_bed").disabled:
			await _click("upgrade_bed")
		if _button("move_house") != null and not _button("move_house").disabled:
			await _click("move_house")
			if _button("note_ok") != null:
				await _click("note_ok")
		if play.sim.money < play.sim.n("decor_price"):
			play.sim.money += play.sim.n("decor_price")
			play._show_shop()
			await get_tree().process_frame
		if _button("upgrade_decor") != null and not _button("upgrade_decor").disabled:
			await _click("upgrade_decor")
		await _click("back_place")
		await _click("return_home")
		if _button("note_ok") != null:
			await _click("note_ok")
		await _shot("desk_10_upgraded_room")
		await _click("hud_menu")
		await _shot("desk_11_saves")
		await _click("save_1")
		if _button("confirm_yes") != null:
			await _click("confirm_yes")
		if _button("note_ok") != null:
			await _click("note_ok")
		if _button("load_1") == null:
			await _click("hud_menu")
		var money_before: int = play.sim.money
		var day_before: int = play.sim.absolute_day()
		await _click("load_1")
		if play.sim.money != money_before or play.sim.absolute_day() != day_before:
			print("LOAD MISMATCH")
			failed = true
		await _shot("desk_12_reloaded")
	var audit_ok: bool = await shots.audit(play)
	if not audit_ok:
		print("LAYOUT AUDIT FAILED")
		failed = true
	print("PLAYTHROUGH %s %s" % [prefix, "FAIL" if failed else "OK"])
	get_tree().quit(1 if failed else 0)


func _button(id: String) -> Button:
	return shots.find_button(play, id)


func _click(id: String) -> bool:
	var ok: bool = await shots.click(play, id)
	await get_tree().process_frame
	await get_tree().process_frame
	if not ok:
		failed = true
		print("MISSING", id)
	return ok


func _shot(name: String) -> void:
	await shots.capture(play, name)


func _fail(reason: String) -> void:
	failed = true
	print("STOP", reason)
	await _shot("failed_%s" % reason.replace(" ", "_"))
	get_tree().quit(1)
