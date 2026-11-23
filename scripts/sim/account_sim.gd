extends RefCounted
class_name AccountSim

const DAY := 1440
const GOLD := 100

var rules: Dictionary = {}
var rng := SimRng.new(1)
var seed_value := 1
var player_name := "小林"
var gender := "f"
var clock_minutes := 480
var last_settled := 0
var money := 120000
var stamina := 80
var stamina_max := 100
var inspiration := 36
var expression := 32.0
var observation := 32.0
var craft := 24.0
var fitness := 30.0
var house_tier := 1
var furniture := {"bed": 1, "shelf": 1, "recorder": 0, "decor": 0}
var accrued_rent := 0
var loan_left := 8
var series: Array = []
var works: Array = []
var batches: Array = []
var ledger: Dictionary = {}
var settled: Dictionary = {}
var items := {"snack": 1, "bento": 0, "drink": 0}
var phase := "playing"
var loss_reason := ""
var away := ""
var active_id := ""
var pose := "idle"
var offer_open := false
var offer_seen := false
var offer_until := 0
var published_count := 0
var settlements := 0
var rest_today := 0
var gym_week := 0
var item_stamina_today := 0
var work_serial := 0
var batch_serial := 0
var series_serial := 0
var hints: Dictionary = {}
var log: Array = []
var action_in_progress := false


static func create_new(content: Dictionary, new_seed: int, person_name: String, new_gender: String) -> AccountSim:
	var sim := AccountSim.new()
	sim.rules = content
	sim.seed_value = maxi(1, new_seed)
	sim.rng = SimRng.new(sim.seed_value)
	sim.player_name = person_name if person_name.strip_edges() != "" else "小林"
	sim.gender = "m" if new_gender == "m" else "f"
	sim.clock_minutes = sim.n("start_clock")
	sim.money = sim.n("start_money")
	sim.stamina = sim.n("stamina")
	sim.stamina_max = sim.n("stamina_max")
	sim.inspiration = sim.n("inspiration")
	sim.expression = sim.f("expression")
	sim.observation = sim.f("observation")
	sim.craft = sim.f("craft")
	sim.fitness = sim.f("fitness")
	sim.loan_left = sim.n("loan_left")
	sim._add_series("home")
	sim._log("%s开始记账。第 7 日结束交租，第 14 日还有贷款。" % sim.player_name)
	return sim


func n(key: String) -> int:
	return int(rules.get(key, 0))


func f(key: String) -> float:
	return float(rules.get(key, 0.0))


func absolute_day() -> int:
	return int(clock_minutes / DAY) + 1


func minutes_of_day() -> int:
	return clock_minutes % DAY


func clock_text() -> String:
	var mins := minutes_of_day()
	return "第%d日 %02d:%02d" % [absolute_day(), int(mins / 60), mins % 60]


func gold_text(fen: int) -> String:
	var sign := "-" if fen < 0 else ""
	var value := absi(fen)
	return "%s%d.%02d" % [sign, int(value / GOLD), value % GOLD]


func loyal_total() -> int:
	var total := 0
	for item in series:
		total += int(item.get("loyal", 0))
	return total


func active_work() -> Dictionary:
	return work_by_id(active_id)


func work_by_id(id: String) -> Dictionary:
	for work in works:
		if str(work.get("id", "")) == id:
			return work
	return {}


func series_by_id(id: String) -> Dictionary:
	for item in series:
		if str(item.get("id", "")) == id:
			return item
	return {}


func segment_minutes() -> int:
	var skill := (expression + craft) * 0.5
	var cut := int(clampf((skill - 28.0) * 0.35, 0.0, 18.0))
	return maxi(42, n("segment_minutes") - cut)


func segment_stamina() -> int:
	return maxi(4, n("segment_stamina") - int(fitness / 25.0))


func segment_inspiration() -> int:
	return n("segment_inspiration")


func home_series() -> Dictionary:
	for item in series:
		if str(item.get("kind", "")) == "home":
			return item
	return {}


func start_project(series_id: String, parent_id: String = "") -> Dictionary:
	if phase != "playing":
		return _fail(loss_reason)
	if away != "":
		return _fail("还在外面。")
	var found := series_by_id(series_id)
	if found.is_empty():
		return _fail("没有这个系列。")
	if parent_id != "" and work_by_id(parent_id).is_empty():
		return _fail("找不到要接的作品。")
	var fit := f("fit_home")
	var demand := f("demand_home")
	if str(found.get("kind", "")) == "attempt":
		var late := not offer_open and absolute_day() > offer_until
		fit = f("fit_attempt_late") if late else f("fit_attempt")
		demand = f("demand_attempt_late") if late else f("demand_attempt")
	work_serial += 1
	var issue := _roll_issue()
	var work := {
		"id": "w%d" % work_serial,
		"number": work_serial,
		"series_id": series_id,
		"parent_id": parent_id,
		"medium": "article",
		"status": "draft",
		"progress": 0,
		"needed": n("segments_needed"),
		"issue_open": issue,
		"issue_at_publish": false,
		"clarity": 1.0,
		"fit": fit,
		"demand": demand,
		"decay": float(found.get("decay", f("decay_durable"))),
		"created_minute": clock_minutes,
		"published_minute": -1,
		"first_exposure_day": 0,
		"paid": 0,
	}
	works.append(work)
	active_id = str(work["id"])
	pose = "work"
	_log("开始%s作品 %d。" % [str(found.get("name", "")), work_serial])
	return {"ok": true, "work": work}


func set_medium(medium: String) -> Dictionary:
	var work := active_work()
	if work.is_empty() or str(work.get("status", "")) == "published":
		return _fail("没有正在做的作品。")
	work["medium"] = "video" if medium == "video" else "article"
	return {"ok": true}


func work_segment() -> Dictionary:
	var work := active_work()
	if work.is_empty() or str(work.get("status", "")) == "published":
		return _fail("没有正在做的作品。")
	if int(work.get("progress", 0)) >= int(work.get("needed", 3)):
		return _fail("已经可以发布。")
	var minutes := segment_minutes()
	var stam := segment_stamina()
	var idea := segment_inspiration()
	if stamina < stam or inspiration < idea:
		return _fail("体力或灵感不够做完这一段。")
	var spent := _spend_time(minutes, stam, idea)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	if not spent.get("finished", false):
		return {"ok": false, "reason": "这一段没有做完。", "report": spent}
	work["progress"] = int(work.get("progress", 0)) + 1
	if int(work["progress"]) >= int(work.get("needed", 3)):
		work["status"] = "ready"
	pose = "work"
	_log("%s做完一段，进度 %d/%d。" % [clock_text(), int(work["progress"]), int(work["needed"])])
	return {"ok": true, "work": work, "report": spent}


func fix_issue() -> Dictionary:
	var work := active_work()
	if work.is_empty() or not bool(work.get("issue_open", false)):
		return _fail("现在没有要补的问题。")
	if str(work.get("status", "")) == "published":
		return _fail("已经发出去了。")
	var minutes := segment_minutes()
	var stam := segment_stamina()
	if stamina < stam:
		return _fail("体力不够补录。")
	var spent := _spend_time(minutes, stam, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	if not spent.get("finished", false):
		return {"ok": false, "reason": "补录没有做完。", "report": spent}
	work["issue_open"] = false
	_log("%s补录完了。这不增加观看预算。" % clock_text())
	return {"ok": true, "report": spent}


func publish_active() -> Dictionary:
	var work := active_work()
	if work.is_empty():
		return _fail("没有正在做的作品。")
	if int(work.get("progress", 0)) < int(work.get("needed", 3)):
		return _fail("还没做到可以发布。")
	if str(work.get("status", "")) == "published":
		return _fail("已经发布过了。")
	work["status"] = "published"
	work["published_minute"] = clock_minutes
	work["first_exposure_day"] = absolute_day() + 1
	work["issue_at_publish"] = bool(work.get("issue_open", false))
	work["clarity"] = f("clarity_issue") if bool(work.get("issue_open", false)) else 1.0
	published_count += 1
	active_id = ""
	pose = "idle"
	_refresh_offer()
	_log("%s发布作品 %d。明日起才有曝光。" % [clock_text(), int(work.get("number", 0))])
	return {"ok": true, "work": work, "notice": "明日起开始产生曝光。今天这一天不算它的收入。"}


func accept_attempt() -> Dictionary:
	if not offer_open:
		return _fail("现在没有这次尝试。")
	offer_open = false
	var made := _add_series("attempt")
	return start_project(str(made.get("id", "")))


func decline_attempt() -> Dictionary:
	if not offer_open:
		return _fail("现在没有这次尝试。")
	offer_open = false
	_log("这次尝试放过去了。")
	return {"ok": true}


func nap() -> Dictionary:
	var blocked := _require_home()
	if not blocked.is_empty():
		return blocked
	var gain := n("nap_gain_bed") if int(furniture.get("bed", 1)) >= 2 else n("nap_gain")
	if rest_today >= 1:
		gain = int(round(float(gain) * 0.65))
	var spent := _spend_time(n("nap_minutes"), 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	stamina = mini(stamina_max, stamina + gain)
	rest_today += 1
	pose = "idle"
	var reason := "小憩 %d 分钟，体力 %+d，现在 %d。" % [n("nap_minutes"), gain, stamina]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func sleep_until_morning() -> Dictionary:
	var blocked := _require_home()
	if not blocked.is_empty():
		return blocked
	var now := minutes_of_day()
	# Exactly 08:00 means the morning already started, so sleep through to the next one.
	var target := (8 * 60 - now) if now < 8 * 60 else (DAY - now + 8 * 60)
	target = maxi(1, target)
	var spent := _spend_time(target, 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	var gain := n("sleep_gain_bed") if int(furniture.get("bed", 1)) >= 2 else n("sleep_gain")
	stamina = mini(stamina_max, stamina + gain)
	pose = "idle"
	var reason := "睡到早上，体力 %+d，现在 %d。" % [gain, stamina]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func read_home() -> Dictionary:
	var blocked := _require_home()
	if not blocked.is_empty():
		return blocked
	var gain := n("read_gain_shelf") if int(furniture.get("shelf", 1)) >= 2 else n("read_gain")
	var spent := _spend_time(n("read_minutes"), 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	inspiration = mini(100, inspiration + gain)
	_grow("observation", 0.45)
	pose = "idle"
	var reason := "读了 %d 分钟，灵感 %+d。" % [n("read_minutes"), gain]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func study(stat: String) -> Dictionary:
	var blocked := _require_home()
	if not blocked.is_empty():
		return blocked
	if stat not in ["expression", "craft"]:
		return _fail("没有这个练习。")
	if stamina < n("study_stamina"):
		return _fail("体力不够练习。")
	var before := segment_minutes()
	var spent := _spend_time(n("study_minutes"), n("study_stamina"), 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	if spent.get("finished", false):
		_grow(stat, f("study_gain"))
	var after := segment_minutes()
	pose = "idle"
	var reason := "练了 %s。下一段大约 %d 分钟，之前是 %d。" % ["表达" if stat == "expression" else "制作", after, before]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func depart(place_id: String) -> Dictionary:
	var blocked := _require_home()
	if not blocked.is_empty():
		return blocked
	var place := _place(place_id)
	if place.is_empty():
		return _fail("没有这个地方。")
	var now := minutes_of_day()
	var open: Array = place.get("open", [0, DAY])
	if now < int(open[0]) or now >= int(open[1]):
		return _fail("%s现在没开门。" % str(place.get("name", "")))
	if not bool(place.get("interruptible", true)):
		return _full_visit(place)
	if money < int(place.get("cost", 0)):
		return _fail("路费不够，没扣钱。")
	money -= int(place.get("cost", 0))
	var spent := _spend_time(int(place.get("trip", 15)), 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	away = place_id
	pose = "idle"
	_log("%s到了%s。" % [clock_text(), str(place.get("name", ""))])
	return {"ok": true, "report": spent, "place": place_id}


func do_activity() -> Dictionary:
	if away == "":
		return _fail("还在家里。")
	var place := _place(away)
	if place.is_empty() or not bool(place.get("interruptible", true)):
		return _fail("这里不能这样打发时间。")
	var minutes := int(place.get("activity", 0))
	if minutes <= 0:
		return _fail("来这边是办事，不是耗这一段时间。")
	var spent := _spend_time(minutes, 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	if spent.get("finished", false):
		inspiration = mini(100, inspiration + int(place.get("inspiration", 0)))
		stamina = maxi(0, stamina + int(place.get("stamina", 0)))
		_grow("observation", 0.35)
	var reason := "在%s待了 %d 分钟，灵感 %+d。" % [str(place.get("name", "")), minutes, int(place.get("inspiration", 0))]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func return_home() -> Dictionary:
	if away == "":
		return {"ok": true, "reason": "已经在家里。"}
	var place := _place(away)
	var spent := _spend_time(int(place.get("trip", 15)), 0, 0)
	if spent.get("lost", false):
		away = ""
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	away = ""
	pose = "idle"
	_log("%s回到家里。" % clock_text())
	return {"ok": true, "reason": "回到家里。", "report": spent}


func gym(package_id: String) -> Dictionary:
	if away != "gym":
		return _fail("得到了健身房再选。")
	if gym_week >= 3:
		return _fail("这周已经练过 3 次。")
	var pack := {}
	for item in rules.get("gym_packages", []):
		if str(item.get("id", "")) == package_id:
			pack = item
	if pack.is_empty():
		return _fail("没有这个套餐。")
	if money < int(pack.get("cost", 0)):
		return _fail("钱不够，没扣。")
	if stamina < int(pack.get("stamina_cost", 0)):
		return _fail("体力不够练这一档。")
	money -= int(pack.get("cost", 0))
	stamina -= int(pack.get("stamina_cost", 0))
	var spent := _spend_time(int(_place("gym").get("activity", 90)), 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	var damp := 1.0 if gym_week == 0 else (0.7 if gym_week == 1 else 0.45)
	var cap_gain := int(round(float(pack.get("cap", 6)) * damp))
	stamina_max = mini(160, stamina_max + cap_gain)
	_grow("fitness", float(pack.get("fitness", 0.4)) * damp)
	gym_week += 1
	var reason := "练完%s。体力上限 %+d，现在 %d。" % [str(pack.get("name", "")), cap_gain, stamina_max]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func buy_good(item_id: String) -> Dictionary:
	if away != "mall":
		return _fail("得到了商场再买。")
	if int(items.get(item_id, 0)) >= 5:
		return _fail("这种最多带 5 份。")
	var spec := _good(item_id)
	if spec.is_empty():
		return _fail("没有这个。")
	if not _pay(int(spec.get("cost", 0))):
		return _fail("钱不够，没扣。")
	items[item_id] = int(items.get(item_id, 0)) + 1
	return {"ok": true}


func use_item(item_id: String) -> Dictionary:
	var blocked := _require_home()
	if not blocked.is_empty():
		return blocked
	if int(items.get(item_id, 0)) <= 0:
		return _fail("没有这个。")
	if item_stamina_today >= 40:
		return _fail("今天靠吃喝恢复的体力已经到 40。")
	var spec := _good(item_id)
	if spec.is_empty():
		return _fail("没有这个。")
	var gain := mini(int(spec.get("stamina", 0)), 40 - item_stamina_today)
	items[item_id] = int(items[item_id]) - 1
	stamina = mini(stamina_max, stamina + gain)
	item_stamina_today += gain
	return {"ok": true, "reason": "恢复体力 %d。" % gain}


func buy_upgrade(slot: String) -> Dictionary:
	if away != "mall":
		return _fail("家具和设备在商场买。")
	var prices := {
		"bed": n("bed_price"),
		"shelf": n("shelf_price"),
		"recorder": n("recorder_price"),
		"decor": n("decor_price"),
	}
	if not prices.has(slot):
		return _fail("没有这个。")
	if slot == "decor":
		if int(furniture.get("decor", 0)) >= 1:
			return _fail("这盆已经买了。")
	elif slot == "recorder":
		if int(furniture.get("recorder", 0)) >= 1:
			return _fail("录音设备已经有了。")
	elif int(furniture.get(slot, 1)) >= 2:
		return _fail("这一件已经换过了。")
	if not _pay(int(prices[slot])):
		return _fail("钱不够，没扣。")
	if slot == "decor" or slot == "recorder":
		furniture[slot] = 1
	else:
		furniture[slot] = 2
	if slot == "recorder":
		for work in works:
			if str(work.get("status", "")) != "published":
				work["issue_open"] = false
	return {"ok": true}


func move_house() -> Dictionary:
	if away != "mall":
		return _fail("换租在商场办。")
	if house_tier >= 2:
		return _fail("已经住在较好的那套里。")
	if not _pay(n("move_fee")):
		return _fail("搬家费不够，没扣。")
	house_tier = 2
	_log("%s换到较好的出租屋。已计提的房租还在。" % clock_text())
	return {"ok": true}


func ledger_rows(work_id: String) -> Array:
	var rows: Array = []
	var work := work_by_id(work_id)
	if work.is_empty():
		return rows
	var born := int(work.get("first_exposure_day", 0))
	if born <= 0:
		return rows
	var last := absolute_day() - 1
	for day in range(born, last + 1):
		var key := "%s:%d" % [work_id, day]
		if not ledger.has(key):
			continue
		rows.append(ledger[key])
	return rows


func day_books(day: int) -> Dictionary:
	var total := 0
	var fresh_income := 0
	var old_income := 0
	var views_new := 0
	var views_ret := 0
	var views_related := 0
	var by_series := {}
	for work in works:
		if str(work.get("status", "")) != "published":
			continue
		var key := "%s:%d" % [str(work.get("id", "")), day]
		if not ledger.has(key):
			continue
		var row: Dictionary = ledger[key]
		var income := int(row.get("income", 0))
		total += income
		if int(row.get("age", 0)) <= 0:
			fresh_income += income
		else:
			old_income += income
		views_new += int(row.get("new", 0))
		views_ret += int(row.get("ret", 0))
		views_related += int(row.get("related", 0))
		var sid := str(work.get("series_id", ""))
		if not by_series.has(sid):
			by_series[sid] = {"income": 0, "fresh": 0, "old": 0}
		by_series[sid]["income"] = int(by_series[sid]["income"]) + income
		if int(row.get("age", 0)) <= 0:
			by_series[sid]["fresh"] = int(by_series[sid]["fresh"]) + income
		else:
			by_series[sid]["old"] = int(by_series[sid]["old"]) + income
	return {
		"income": total,
		"fresh": fresh_income,
		"old": old_income,
		"new_views": views_new,
		"return_views": views_ret,
		"related_views": views_related,
		"series": by_series,
	}


func batch_for_work(work_id: String) -> Dictionary:
	for batch in batches:
		if str(batch.get("work_id", "")) == work_id:
			return batch
	return {}


func batch_text(work_id: String) -> String:
	var batch := batch_for_work(work_id)
	if batch.is_empty():
		var work := work_by_id(work_id)
		if work.is_empty() or int(work.get("first_exposure_day", 0)) > absolute_day() - 1:
			return "还没到曝光日。"
		return "这一天没有新的首次观众。"
	var tested: Array = batch.get("tested", [])
	if tested.is_empty():
		return "看过这篇的人，尚待相关后续验证。没有后续，不等于他们拒绝回来。"
	if int(batch.get("count", 0)) < 30:
		return "后续对过一次，但人少，证据不足。"
	return "后续对过一次：%d 人里面 %d 人又看了。" % [int(batch.get("count", 0)), int(batch.get("return_willing", 0))]


func state_dict() -> Dictionary:
	return {
		"schema": 3,
		"seed": seed_value,
		"rng": rng.state,
		"player_name": player_name,
		"gender": gender,
		"clock_minutes": clock_minutes,
		"last_settled": last_settled,
		"money": money,
		"stamina": stamina,
		"stamina_max": stamina_max,
		"inspiration": inspiration,
		"expression": expression,
		"observation": observation,
		"craft": craft,
		"fitness": fitness,
		"house_tier": house_tier,
		"furniture": furniture.duplicate(true),
		"accrued_rent": accrued_rent,
		"loan_left": loan_left,
		"series": series.duplicate(true),
		"works": works.duplicate(true),
		"batches": batches.duplicate(true),
		"ledger": ledger.duplicate(true),
		"settled": settled.duplicate(true),
		"items": items.duplicate(true),
		"phase": phase,
		"loss_reason": loss_reason,
		"away": away,
		"active_id": active_id,
		"pose": pose,
		"offer_open": offer_open,
		"offer_seen": offer_seen,
		"offer_until": offer_until,
		"published_count": published_count,
		"settlements": settlements,
		"rest_today": rest_today,
		"gym_week": gym_week,
		"item_stamina_today": item_stamina_today,
		"work_serial": work_serial,
		"batch_serial": batch_serial,
		"series_serial": series_serial,
		"hints": hints.duplicate(true),
		"log": log.duplicate(true),
		"action_in_progress": false,
	}


static func from_state(content: Dictionary, data: Dictionary) -> AccountSim:
	var sim := AccountSim.new()
	sim.rules = content
	sim.seed_value = int(data["seed"])
	sim.rng = SimRng.new(1)
	sim.rng.state = int(data["rng"])
	sim.player_name = str(data["player_name"])
	sim.gender = str(data["gender"])
	sim.clock_minutes = int(data["clock_minutes"])
	sim.last_settled = int(data.get("last_settled", 0))
	sim.money = int(data["money"])
	sim.stamina = int(data.get("stamina", 80))
	sim.stamina_max = int(data.get("stamina_max", 100))
	sim.inspiration = int(data.get("inspiration", 36))
	sim.expression = float(data.get("expression", 32))
	sim.observation = float(data.get("observation", 32))
	sim.craft = float(data.get("craft", 24))
	sim.fitness = float(data.get("fitness", 30))
	sim.house_tier = int(data.get("house_tier", 1))
	sim.furniture = data.get("furniture", {}).duplicate(true)
	sim.accrued_rent = int(data.get("accrued_rent", 0))
	sim.loan_left = int(data.get("loan_left", 0))
	sim.series = data.get("series", []).duplicate(true)
	sim.works = data.get("works", []).duplicate(true)
	sim.batches = data.get("batches", []).duplicate(true)
	sim.ledger = data.get("ledger", {}).duplicate(true)
	sim.settled = data.get("settled", {}).duplicate(true)
	sim.items = data.get("items", {}).duplicate(true)
	sim.phase = str(data["phase"])
	sim.loss_reason = str(data.get("loss_reason", ""))
	sim.away = str(data.get("away", ""))
	sim.active_id = str(data.get("active_id", ""))
	sim.pose = str(data.get("pose", "idle"))
	sim.offer_open = bool(data.get("offer_open", false))
	sim.offer_seen = bool(data.get("offer_seen", false))
	sim.offer_until = int(data.get("offer_until", 0))
	sim.published_count = int(data.get("published_count", 0))
	sim.settlements = int(data.get("settlements", 0))
	sim.rest_today = int(data.get("rest_today", 0))
	sim.gym_week = int(data.get("gym_week", 0))
	sim.item_stamina_today = int(data.get("item_stamina_today", 0))
	sim.work_serial = int(data.get("work_serial", 0))
	sim.batch_serial = int(data.get("batch_serial", 0))
	sim.series_serial = int(data.get("series_serial", 0))
	sim.hints = data.get("hints", {}).duplicate(true)
	sim.log = data.get("log", []).duplicate(true)
	sim.action_in_progress = false
	return sim


func _spend_time(minutes: int, stamina_cost: int, idea_cost: int) -> Dictionary:
	var elapsed := 0
	var applied_stamina := 0
	var applied_idea := 0
	var reports: Array = []
	var snapshots: Array = []
	action_in_progress = true
	while elapsed < minutes and phase == "playing":
		var until_midnight := ((int(clock_minutes / DAY) + 1) * DAY) - clock_minutes
		var step := mini(minutes - elapsed, until_midnight)
		var target_stamina := int(round(float(stamina_cost) * float(elapsed + step) / float(minutes)))
		var target_idea := int(round(float(idea_cost) * float(elapsed + step) / float(minutes)))
		stamina = maxi(0, stamina - (target_stamina - applied_stamina))
		inspiration = maxi(0, inspiration - (target_idea - applied_idea))
		applied_stamina = target_stamina
		applied_idea = target_idea
		var hit := _advance(step)
		reports.append_array(hit.get("reports", []))
		elapsed += step
		if hit.get("lost", false):
			action_in_progress = false
			return {"finished": false, "lost": true, "reports": reports, "snapshots": snapshots}
		if elapsed < minutes and minutes_of_day() == 0:
			action_in_progress = false
			snapshots.append(state_dict())
			action_in_progress = true
	action_in_progress = false
	return {"finished": elapsed >= minutes and phase == "playing", "lost": false, "reports": reports, "snapshots": snapshots}


func _advance(delta: int) -> Dictionary:
	var reports: Array = []
	var end_at := clock_minutes + delta
	while clock_minutes < end_at and phase == "playing":
		var next_midnight := (int(clock_minutes / DAY) + 1) * DAY
		if next_midnight <= end_at:
			clock_minutes = next_midnight
			reports.append(_settle_boundary(next_midnight))
			if phase != "playing":
				return {"lost": true, "reports": reports}
		else:
			clock_minutes = end_at
	return {"lost": false, "reports": reports}


func _settle_boundary(boundary: int) -> Dictionary:
	var day := int(boundary / DAY)
	if settled.has(str(day)):
		return {"day": day, "skipped": true, "lost": false}
	var income := _settle_exposure(day)
	var weekly := _weekly_rent()
	var share := int(weekly / 7)
	if day % 7 == 0:
		share += weekly % 7
	accrued_rent += share
	var rent_paid := 0
	var loan_paid := 0
	if day % 7 == 0:
		var due := accrued_rent + _upkeep()
		if money < due:
			phase = "lost"
			loss_reason = "付不起第 %d 日结束的房租和日用，还差 %s。" % [day, gold_text(due - money)]
			settled[str(day)] = true
			last_settled = boundary
			return {"day": day, "lost": true, "reason": loss_reason, "income": income}
		money -= due
		rent_paid = due
		accrued_rent = 0
	if day % 14 == 0 and day > 0 and loan_left > 0:
		var loan := n("loan")
		if money < loan:
			phase = "lost"
			loss_reason = "付不起第 %d 日结束的贷款，还差 %s。" % [day, gold_text(loan - money)]
			settled[str(day)] = true
			last_settled = boundary
			return {"day": day, "lost": true, "reason": loss_reason, "income": income, "rent": rent_paid}
		money -= loan
		loan_left -= 1
		loan_paid = loan
	rest_today = 0
	item_stamina_today = 0
	if day % 7 == 0:
		gym_week = 0
	settlements += 1
	_refresh_offer()
	settled[str(day)] = true
	last_settled = boundary
	_log("第%d日结束。作品到账 %s。" % [day, gold_text(income)])
	return {"day": day, "lost": false, "income": income, "rent": rent_paid, "loan": loan_paid, "books": day_books(day)}


func _settle_exposure(day: int) -> int:
	var eligible: Array = []
	for work in works:
		if str(work.get("status", "")) != "published":
			continue
		if int(work.get("first_exposure_day", 0)) > day:
			continue
		if ledger.has("%s:%d" % [str(work.get("id", "")), day]):
			return 0
		eligible.append(work)
	if eligible.is_empty():
		return 0
	eligible.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	var rows: Array = []
	for work in eligible:
		var age := day - int(work.get("first_exposure_day", day))
		var fresh := pow(float(work.get("decay", 0.93)), float(age))
		var clarity := float(work.get("clarity", 1.0))
		var fit := float(work.get("fit", 1.0))
		var demand := float(work.get("demand", 1.0))
		var noise := f("noise_min") + rng.unit() * (f("noise_max") - f("noise_min"))
		rows.append({
			"work": work, "age": age,
			"weight": fresh * fit * clarity,
			"discover": fresh * demand * fit * noise,
			"noise": noise, "v_old": 0.0, "v_new": 0.0, "v_ret": 0, "related_in": 0,
		})
	var loyal := loyal_total()
	var account_cap := float(n("account_cap_base")) + float(loyal) * f("loyal_view")
	var by_series := {}
	for row in rows:
		var sid := str(row["work"].get("series_id", ""))
		if not by_series.has(sid):
			by_series[sid] = []
		by_series[sid].append(row)
	for sid in by_series.keys():
		var found := series_by_id(str(sid))
		var budget := float(n("base_budget")) + float(found.get("loyal", 0)) * f("loyal_view")
		var sum_w := 0.0
		for row in by_series[sid]:
			sum_w += float(row["weight"])
		for row in by_series[sid]:
			row["v_old"] = budget * float(row["weight"]) / (f("k_old") + sum_w)
	var sum_old := 0.0
	for row in rows:
		sum_old += float(row["v_old"])
	if sum_old > account_cap and sum_old > 0.0:
		var scale := account_cap / sum_old
		for row in rows:
			row["v_old"] = float(row["v_old"]) * scale
	var pool := float(n("discovery")) + float(loyal) * f("discovery_loyal")
	var sum_d := 0.0
	for row in rows:
		sum_d += float(row["discover"])
	for row in rows:
		row["v_new"] = pool * float(row["discover"]) / (f("k_new") + sum_d)
	for sid in by_series.keys():
		var found := series_by_id(str(sid))
		var sum_new := 0.0
		for row in by_series[sid]:
			sum_new += float(row["v_new"])
		var untapped := float(found.get("untapped", 0))
		if sum_new > untapped and sum_new > 0.0:
			var scale := untapped / sum_new
			for row in by_series[sid]:
				row["v_new"] = float(row["v_new"]) * scale
	var old_ints := _largest_remainder(_column(rows, "v_old"))
	var new_ints := _largest_remainder(_column(rows, "v_new"))
	for i in rows.size():
		rows[i]["v_old"] = int(old_ints[i])
		rows[i]["v_new"] = int(new_ints[i])
	for row in rows:
		if int(row["age"]) != 0:
			continue
		var work: Dictionary = row["work"]
		var willing_total := 0
		for batch in batches:
			if str(batch.get("series_id", "")) != str(work.get("series_id", "")):
				continue
			if str(batch.get("work_id", "")) == str(work.get("id", "")):
				continue
			var tested: Array = batch.get("tested", [])
			if tested.has(str(work.get("id", ""))):
				continue
			if int(batch.get("unverified", 0)) <= 0:
				continue
			var source := work_by_id(str(batch.get("work_id", "")))
			if source.is_empty():
				continue
			var wait := day - int(batch.get("day", day))
			var fade := exp(-float(maxi(0, wait)) / maxf(1.0, f("wait_tau")))
			var issue_m := f("return_issue") if bool(source.get("issue_at_publish", false)) else 1.0
			var rate := f("return_rate") * float(source.get("clarity", 1.0)) * minf(float(source.get("fit", 1.0)), 1.2) * fade * issue_m
			rate = clampf(rate, 0.0, 0.85)
			var willing := int(floor(float(batch.get("unverified", 0)) * rate))
			var copy: Array = tested.duplicate()
			copy.append(str(work.get("id", "")))
			batch["tested"] = copy
			batch["return_willing"] = willing
			batch["unverified"] = 0
			willing_total += willing
		row["v_ret"] = mini(willing_total, int(row["v_old"]))
		var convert := mini(int(row["v_ret"]), int(round(float(row["v_ret"]) * f("convert_rate"))))
		var found := series_by_id(str(work.get("series_id", "")))
		if not found.is_empty():
			found["loyal"] = int(found.get("loyal", 0)) + convert
	var used_old := 0
	for row in rows:
		used_old += int(row["v_old"])
	var remain := maxi(0, int(floor(account_cap)) - used_old)
	for row in rows:
		if int(row["age"]) != 0:
			continue
		var parent := str(row["work"].get("parent_id", ""))
		if parent == "":
			continue
		var cap := int(floor(f("related_cap") * float(int(row["v_old"]) + int(row["v_new"]))))
		var give := mini(cap, remain)
		remain -= give
		for other in rows:
			if str(other["work"].get("id", "")) == parent:
				other["related_in"] = int(other.get("related_in", 0)) + give
	var income := 0
	for row in rows:
		var work: Dictionary = row["work"]
		var views := int(row["v_old"]) + int(row["v_new"]) + int(row.get("related_in", 0))
		var pay := views * n("unit_price")
		ledger["%s:%d" % [str(work.get("id", "")), day]] = {
			"work_id": str(work.get("id", "")),
			"day": day,
			"age": int(row["age"]),
			"views": views,
			"old": int(row["v_old"]) - int(row.get("v_ret", 0)),
			"ret": int(row.get("v_ret", 0)),
			"new": int(row["v_new"]),
			"related": int(row.get("related_in", 0)),
			"income": pay,
			"noise": int(round(float(row["noise"]) * 1000.0)),
		}
		income += pay
		work["paid"] = int(work.get("paid", 0)) + pay
		if int(row["v_new"]) > 0:
			batch_serial += 1
			batches.append({
				"id": "b%d" % batch_serial,
				"work_id": str(work.get("id", "")),
				"series_id": str(work.get("series_id", "")),
				"day": day,
				"count": int(row["v_new"]),
				"unverified": int(row["v_new"]),
				"tested": [],
				"return_willing": 0,
			})
			var found := series_by_id(str(work.get("series_id", "")))
			if not found.is_empty():
				found["untapped"] = maxi(0, int(found.get("untapped", 0)) - int(row["v_new"]))
				found["loyal"] = int(found.get("loyal", 0)) + int(floor(float(row["v_new"]) * f("natural_loyal")))
	money += income
	return income


func _largest_remainder(values: Array) -> Array:
	var floors: Array = []
	var fracs: Array = []
	var total := 0.0
	var sum_floor := 0
	for value in values:
		var raw := maxf(0.0, float(value))
		total += raw
		var whole := int(floor(raw))
		floors.append(whole)
		fracs.append(raw - float(whole))
		sum_floor += whole
	var left := int(round(total)) - sum_floor
	var order: Array = []
	for i in floors.size():
		order.append(i)
	order.sort_custom(func(a, b):
		if absf(float(fracs[a]) - float(fracs[b])) < 0.0000001:
			return int(a) < int(b)
		return float(fracs[a]) > float(fracs[b])
	)
	var index := 0
	var guard := 0
	while left > 0 and not order.is_empty() and guard < 10000:
		var slot := int(order[index % order.size()])
		floors[slot] = int(floors[slot]) + 1
		left -= 1
		index += 1
		guard += 1
	return floors


func _column(rows: Array, key: String) -> Array:
	var values: Array = []
	for row in rows:
		values.append(float(row[key]))
	return values


func _weekly_rent() -> int:
	return n("rent_2") if house_tier >= 2 else n("rent_1")


func _upkeep() -> int:
	return n("upkeep_2") if house_tier >= 2 else n("upkeep_1")


func next_rent_text() -> String:
	var due_day := absolute_day()
	while due_day % 7 != 0:
		due_day += 1
	return "房租和日用在第%d日结束，这一周 %s 金" % [due_day, gold_text(_weekly_rent() + _upkeep())]


func next_loan_text() -> String:
	if loan_left <= 0:
		return "贷款已还清"
	var due_day := absolute_day()
	while due_day % 14 != 0:
		due_day += 1
	return "贷款 %s 金，第%d日结束，还剩 %d 期" % [gold_text(n("loan")), due_day, loan_left]


func _full_visit(place: Dictionary) -> Dictionary:
	var now := minutes_of_day()
	var total := int(place.get("trip", 15)) * 2 + int(place.get("activity", 60))
	var open: Array = place.get("open", [0, DAY])
	var end_tod := (now + total) % DAY
	if end_tod >= int(open[1]) and now + total < DAY:
		return _fail("这趟结束时已经打烊，去不了。")
	if money < int(place.get("cost", 0)):
		return _fail("门票不够，没扣钱。")
	money -= int(place.get("cost", 0))
	var spent := _spend_time(total, 0, 0)
	if spent.get("lost", false):
		return {"ok": false, "bankrupt": true, "reason": loss_reason, "report": spent}
	if spent.get("finished", false):
		inspiration = mini(100, inspiration + int(place.get("inspiration", 0)))
		stamina = maxi(0, stamina + int(place.get("stamina", 0)))
	away = ""
	pose = "idle"
	var reason := "去了%s一趟，灵感 %+d，已经回家。" % [str(place.get("name", "")), int(place.get("inspiration", 0))]
	_log(clock_text() + reason)
	return {"ok": true, "reason": reason, "report": spent}


func _roll_issue() -> bool:
	if int(furniture.get("recorder", 0)) >= 1:
		return false
	return rng.chance(clampf(0.42 - (craft - 24.0) * 0.01, 0.08, 0.55))


func _add_series(kind: String) -> Dictionary:
	series_serial += 1
	var home := kind != "attempt"
	var item := {
		"id": "s%d" % series_serial,
		"name": "原来的方向" if home else "新的尝试",
		"kind": "home" if home else "attempt",
		"decay": f("decay_durable") if home else f("decay_timely"),
		"label": "持续需求较稳" if home else "时效强",
		"loyal": 0,
		"untapped": n("untapped_home") if home else n("untapped_attempt"),
	}
	series.append(item)
	return item


func _refresh_offer() -> void:
	if offer_seen:
		if offer_open and absolute_day() > offer_until:
			offer_open = false
		return
	if published_count >= 3 and settlements >= 2 and phase == "playing":
		offer_seen = true
		offer_open = true
		offer_until = absolute_day() + n("offer_days")


func _grow(stat: String, amount: float) -> void:
	var current := float(get(stat))
	var room := maxf(0.0, 80.0 - current)
	set(stat, current + amount * clampf(room / 40.0, 0.15, 1.0))


func _place(id: String) -> Dictionary:
	for place in rules.get("places", []):
		if str(place.get("id", "")) == id:
			return place
	return {}


func _good(id: String) -> Dictionary:
	for good in rules.get("goods", []):
		if str(good.get("id", "")) == id:
			return good
	return {}


func _pay(fen: int) -> bool:
	if fen < 0 or money < fen:
		return false
	money -= fen
	return true


func _require_home() -> Dictionary:
	if phase != "playing":
		return _fail(loss_reason)
	if away != "":
		return _fail("还在外面。")
	return {}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _log(text: String) -> void:
	log.append(text)
	while log.size() > 40:
		log.remove_at(0)
