extends RefCounted

var rules: Dictionary = {}


func run(host) -> void:
	var file := FileAccess.open("res://data/r02_balance.json", FileAccess.READ)
	rules = JSON.parse_string(file.get_as_text())
	_test_publish_waits_for_next_day(host)
	_test_shared_budget(host)
	_test_sequel_return(host)
	_test_no_negative_and_idempotent(host)
	_test_snapshot_and_save(host)
	_test_equipment_and_house(host)
	_test_routes(host)


func _fresh(seed_value: int) -> AccountSim:
	return AccountSim.create_new(rules, seed_value, "测", "f")


func _ready_work(sim: AccountSim, series_id: String, parent: String = "") -> Dictionary:
	var started := sim.start_project(series_id, parent)
	var work: Dictionary = started["work"]
	work["progress"] = int(work["needed"])
	work["status"] = "ready"
	return work


func _test_publish_waits_for_next_day(host) -> void:
	var sim := _fresh(4)
	_ready_work(sim, str(sim.home_series().get("id", "")))
	sim.clock_minutes = AccountSim.DAY - 10
	var published := sim.publish_active()
	host.check(published.get("ok", false), "late publish succeeds")
	host.check(int(published["work"]["first_exposure_day"]) == 2, "exposure starts the next full day")
	var first := sim._advance(20)
	host.check(not first.get("lost", false), "crossing midnight after publish stays alive")
	host.check(int(sim.day_books(1).get("income", 0)) == 0, "publish day has no income for the new work")
	sim._advance(AccountSim.DAY)
	var income := int(sim.day_books(2).get("income", 0))
	host.check(income > 0, "next full day pays, income=%d" % income)
	var again := sim._settle_boundary(2 * AccountSim.DAY)
	host.check(bool(again.get("skipped", false)) or int(again.get("income", 0)) == 0, "same day does not pay twice")
	host.check(sim.money >= 0, "money stays non-negative")


func _test_shared_budget(host) -> void:
	var alone := _fresh(9)
	_ready_work(alone, str(alone.home_series().get("id", "")))
	alone.publish_active()
	alone._advance(2 * AccountSim.DAY)
	var solo_old := 0
	for row in alone.ledger.values():
		solo_old += int(row.get("old", 0)) + int(row.get("ret", 0))
	var crowd := _fresh(9)
	var home_b := str(crowd.home_series().get("id", ""))
	for _i in 3:
		_ready_work(crowd, home_b)
		crowd.publish_active()
	crowd._advance(2 * AccountSim.DAY)
	var old_sum := 0
	var new_sum := 0
	var biggest := 0
	var total_income := 0
	for row in crowd.ledger.values():
		old_sum += int(row.get("old", 0)) + int(row.get("ret", 0))
		new_sum += int(row.get("new", 0))
		var income := int(row.get("income", 0))
		total_income += income
		biggest = maxi(biggest, income)
	host.check(old_sum <= int(rules["base_budget"]) + 3, "one series does not pay each work a full old budget, sum=%d solo=%d" % [old_sum, solo_old])
	host.check(old_sum <= int(rules["account_cap_base"]) + 3, "account old-audience cap holds, sum=%d" % old_sum)
	host.check(new_sum <= int(rules["discovery"]) + 3, "new viewers come from one pool, sum=%d" % new_sum)
	host.check(total_income > biggest, "series total is not the newest work alone")
	var batch := crowd.batch_for_work(str(crowd.works[0].get("id", "")))
	host.check(str(crowd.batch_text(str(crowd.works[0].get("id", "")))).find("尚待") >= 0, "no sequel stays unverified")
	host.check(not batch.is_empty(), "first viewers are recorded as a batch")


func _test_sequel_return(host) -> void:
	var sim := _fresh(11)
	var home := str(sim.home_series().get("id", ""))
	var first := _ready_work(sim, home)
	sim.publish_active()
	sim._advance(2 * AccountSim.DAY)
	var parent_id := str(first.get("id", ""))
	var follow := _ready_work(sim, home, parent_id)
	follow["issue_open"] = false
	follow["issue_at_publish"] = false
	sim.publish_active()
	sim._advance(2 * AccountSim.DAY)
	var sequel_day := int(follow.get("first_exposure_day", 0))
	var row: Dictionary = sim.ledger.get("%s:%d" % [str(follow.get("id", "")), sequel_day], {})
	host.check(not row.is_empty(), "sequel has a ledger row on its first exposure day")
	host.check(int(row.get("ret", 0)) > 0 and int(row.get("ret", 0)) <= int(row.get("old", 0)) + int(row.get("ret", 0)), "returns are part of the old budget, ret=%d old=%d" % [int(row.get("ret", 0)), int(row.get("old", 0))])
	var parent_row: Dictionary = sim.ledger.get("%s:%d" % [parent_id, sequel_day], {})
	host.check(int(parent_row.get("related", 0)) >= 0, "related views are recorded, not recursive")
	var batch := sim.batch_for_work(parent_id)
	host.check(not (batch.get("tested", []) as Array).is_empty(), "parent batch is tested once")
	var books: Dictionary = sim.day_books(sequel_day)
	var series_map: Dictionary = books.get("series", {})
	var pack: Dictionary = series_map.get(home, {})
	host.check(int(pack.get("income", 0)) >= int(books.get("fresh", 0)), "series total includes old work, not only the new one")
	host.check(sim.money == _expected_cash(sim), "cash matches ledger minus bills, got %d expected %d" % [sim.money, _expected_cash(sim)])


func _expected_cash(sim: AccountSim) -> int:
	var income := 0
	for row in sim.ledger.values():
		income += int(row.get("income", 0))
	var cash := int(rules["start_money"]) + income
	var accrued := 0
	var weekly := int(rules["rent_1"])
	var upkeep := int(rules["upkeep_1"])
	var loans := int(rules["loan_left"])
	var last := 0
	for key in sim.settled.keys():
		last = maxi(last, int(key))
	for day in range(1, last + 1):
		if not sim.settled.has(str(day)):
			continue
		var share := int(weekly / 7)
		if day % 7 == 0:
			share += weekly % 7
		accrued += share
		if day % 7 == 0:
			var due := accrued + upkeep
			if cash < due:
				return cash
			cash -= due
			accrued = 0
		if day % 14 == 0 and day > 0 and loans > 0:
			var loan := int(rules["loan"])
			if cash < loan:
				return cash
			cash -= loan
			loans -= 1
	return cash


func _test_no_negative_and_idempotent(host) -> void:
	var sim := _fresh(3)
	var before := sim.money
	host.check(not sim.buy_upgrade("bed").get("ok", false), "cannot buy furniture from home")
	host.check(sim.money == before, "failed furniture buy does not charge")
	sim.away = "mall"
	sim.money = 10
	host.check(not sim.buy_upgrade("bed").get("ok", false), "poor buy fails")
	host.check(sim.money == 10, "poor buy leaves cash")
	host.check(not sim.buy_good("bento").get("ok", false), "poor snack fails")
	host.check(sim.money == 10, "poor snack leaves cash")
	sim.money = 0
	sim.away = ""
	var guard := 0
	while sim.phase == "playing" and guard < 80:
		guard += 1
		sim.sleep_until_morning()
	host.check(sim.phase == "lost", "resting without publishing loses")
	host.check(sim.money >= 0, "loss does not make money negative")
	var text := JSON.stringify({"version": 3, "checksum": SaveGame.checksum(sim.state_dict()), "state": sim.state_dict()})
	var loaded := AccountSave.from_text(text, rules)
	host.check(loaded.get("ok", false), "terminal save loads")
	var back: AccountSim = loaded["sim"]
	host.check(back.phase == "lost" and back.money == sim.money and back.clock_minutes == sim.clock_minutes, "reload does not move time or money")
	var paid := back.money
	back._settle_boundary(back.last_settled)
	host.check(back.money == paid, "reloading a settled day does not pay again")


func _test_snapshot_and_save(host) -> void:
	var sim := _fresh(6)
	sim.start_project(str(sim.home_series().get("id", "")))
	sim.clock_minutes = AccountSim.DAY - 20
	var progress_before := int(sim.active_work().get("progress", 0))
	var result := sim.work_segment()
	host.check(result.get("ok", false), "segment crossing midnight finishes, %s" % str(result.get("reason", "")))
	var shots: Array = result.get("report", {}).get("snapshots", [])
	host.check(not shots.is_empty(), "midnight snapshot exists")
	if shots.is_empty():
		return
	var snap: Dictionary = shots[0]
	host.check(bool(snap.get("action_in_progress", true)) == false, "snapshot is not mid-action")
	var ghost := AccountSim.from_state(rules, snap)
	host.check(int(ghost.active_work().get("progress", 0)) == progress_before, "snapshot does not include the finished segment")
	host.check(ghost.stamina < sim.n("stamina"), "snapshot already spent the minutes up to midnight")
	host.check(int(sim.active_work().get("progress", 0)) == progress_before + 1, "finished segment keeps its progress")
	var manual := AccountSave.save_to_path(sim, "user://r02_test_slot.json")
	host.check(manual.get("ok", false), "manual save verifies, %s" % str(manual.get("message", "")))
	var again := AccountSave.load_from_path("user://r02_test_slot.json", rules)
	host.check(again.get("ok", false) and again["sim"].money == sim.money, "second load matches")
	var broken: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://r02_test_slot.json"))
	broken["checksum"] = "00000000"
	host.check(AccountSave.from_text(JSON.stringify(broken), rules).get("code", "") == "bad_checksum", "bad checksum is refused")
	host.check(AccountSave.from_text(JSON.stringify({"version": 2, "checksum": "x", "state": {}}), rules).get("code", "") == "bad_version", "old diary save is refused")


func _test_equipment_and_house(host) -> void:
	var sim := _fresh(8)
	sim.money = 9000 * AccountSim.GOLD
	sim.away = "mall"
	var before_minutes := sim.segment_minutes()
	host.check(sim.buy_upgrade("decor").get("ok", false), "decor buys")
	host.check(sim.segment_minutes() == before_minutes, "decor does not shorten work")
	sim.craft = 24
	sim.furniture["recorder"] = 0
	sim.away = ""
	sim.rng.state = 1
	var saw_issue := false
	for _i in 12:
		var started := sim.start_project(str(sim.home_series().get("id", "")))
		if bool(started.get("work", {}).get("issue_open", false)):
			saw_issue = true
			break
		sim.active_id = ""
	host.check(saw_issue, "without a recorder, unclear audio can happen")
	var draft := sim.active_work()
	if not draft.is_empty():
		draft["issue_open"] = true
	sim.away = "mall"
	host.check(sim.buy_upgrade("recorder").get("ok", false), "recorder buys")
	host.check(not bool(sim.active_work().get("issue_open", true)), "recorder clears the open issue")
	sim.active_id = ""
	sim.away = ""
	var next := sim.start_project(str(sim.home_series().get("id", "")))
	host.check(next.get("ok", false) and not bool(next.get("work", {}).get("issue_open", true)), "new work has no audio issue")
	sim.away = "mall"
	sim.accrued_rent = 3200
	var views_before := sim.n("base_budget")
	host.check(sim.move_house().get("ok", false), "move house")
	host.check(sim.house_tier == 2 and sim.accrued_rent == 3200, "move keeps accrued rent")
	host.check(sim.n("base_budget") == views_before, "housing does not change the view budget")


func _test_routes(host) -> void:
	var sim := _fresh(15)
	host.check(sim.nap().get("ok", false) and sim.stamina > 80, "nap restores stamina")
	host.check(sim.study("craft").get("ok", false), "study runs")
	sim.clock_minutes = 10 * 60
	host.check(sim.depart("park").get("ok", false) and sim.away == "park", "park departure arrives")
	host.check(sim.do_activity().get("ok", false) and sim.inspiration > 36, "park gives inspiration")
	host.check(sim.return_home().get("ok", false) and sim.away == "", "return home")
	sim.clock_minutes = 11 * 60
	host.check(sim.depart("mall").get("ok", false), "mall opens")
	host.check(sim.buy_good("snack").get("ok", false) and int(sim.items["snack"]) >= 1, "snack is kept")
	sim.return_home()
	var steady := _run(28, "steady")
	var rest := _run(40, "rest")
	print("R02 steady phase=%s day=%d money=%d works=%d loyal=%d" % [steady.phase, steady.absolute_day(), steady.money, steady.published_count, steady.loyal_total()])
	print("R02 rest phase=%s day=%d money=%d" % [rest.phase, rest.absolute_day(), rest.money])
	host.check(rest.phase == "lost", "resting route loses")
	host.check(steady.phase == "playing" and steady.money > 0, "steady publishing is still solvent after 28 days")
	host.check(steady.published_count >= 3, "steady route publishes several works")


func _run(days: int, policy: String) -> AccountSim:
	var sim := _fresh(21 if policy == "steady" else 22)
	var guard := 0
	while sim.phase == "playing" and sim.absolute_day() <= days and guard < 4000:
		guard += 1
		if policy == "rest":
			sim.sleep_until_morning()
			continue
		if sim.away != "":
			sim.return_home()
			continue
		if sim.stamina < 18:
			sim.sleep_until_morning()
			continue
		if sim.inspiration < sim.segment_inspiration():
			sim.read_home()
			continue
		var active := sim.active_work()
		if active.is_empty():
			var home := str(sim.home_series().get("id", ""))
			if sim.offer_open and sim.published_count == 3:
				sim.accept_attempt()
			elif sim.published_count >= 4:
				var parent := ""
				for work in sim.works:
					if str(work.get("series_id", "")) == home and str(work.get("status", "")) == "published":
						parent = str(work.get("id", ""))
						break
				sim.start_project(home, parent)
			else:
				sim.start_project(home)
			continue
		if bool(active.get("issue_open", false)) and sim.stamina > 20:
			sim.fix_issue()
			continue
		if int(active.get("progress", 0)) >= int(active.get("needed", 3)):
			sim.publish_active()
			continue
		if not sim.work_segment().get("ok", false):
			sim.sleep_until_morning()
	return sim
