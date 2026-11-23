extends Control

const CANVAS := Vector2(1280, 960)

var sim: AccountSim
var rules: Dictionary = {}
var meta: Dictionary = {}
var mode := "title"
var settings := {"sfx": true}
var selected_work := ""
var confirm_action: Callable = Callable()
var name_edit: LineEdit
var room: Control
var dimmer: ColorRect
var page: PanelContainer
var page_scroll: ScrollContainer
var page_box: VBoxContainer
var hud: PanelContainer
var hud_text: Label
var screen: ScreenInk
var hotspots: Dictionary = {}
var layer_nodes: Dictionary = {}
var click_player: AudioStreamPlayer
var world_image: TextureRect
var world_buttons: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = ThemeBuilder.make()
	rules = _read_json("res://data/r02_balance.json")
	meta = _read_json("res://assets/room2d/room2d_meta.json")
	_load_settings()
	click_player = AudioStreamPlayer.new()
	click_player.stream = _tone()
	add_child(click_player)
	_build_room()
	_build_chrome()
	_show_title()
	resized.connect(_layout)
	_layout()


func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _build_room() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("F3EEE4")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	room = Control.new()
	room.custom_minimum_size = CANVAS
	room.size = CANVAS
	add_child(room)
	for layer in meta.get("layers", []):
		var rect := TextureRect.new()
		rect.name = str(layer.get("id", ""))
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.texture = _tex("res://assets/room2d/%s" % str(layer.get("file", "")))
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.size = CANVAS
		rect.z_index = int(layer.get("z", 0))
		rect.set_meta("pose", str(layer.get("pose", "both")))
		room.add_child(rect)
		layer_nodes[str(layer.get("id", ""))] = rect
	screen = ScreenInk.new()
	screen.z_index = 18
	screen.points = _inset_polygon(meta.get("computer_polygon", []), 0.22)
	room.add_child(screen)
	_hotspot("休息", "bed")
	_hotspot("阅读", "shelf")
	_hotspot("出门", "door")
	_hotspot("创作", "computer")


func _inset_polygon(raw: Array, amount: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if raw.is_empty():
		return points
	var center := Vector2.ZERO
	for point in raw:
		center += Vector2(float(point[0]), float(point[1]))
	center /= float(raw.size())
	for point in raw:
		points.append(Vector2(float(point[0]), float(point[1])).lerp(center, amount))
	return points


func _hotspot(text: String, id: String) -> void:
	var button := Button.new()
	button.text = text
	button.set_meta("ui_id", "hot_%s" % id)
	button.custom_minimum_size = Vector2(88, 48)
	button.focus_mode = Control.FOCUS_NONE
	button.z_index = 25
	button.pressed.connect(_hot_pressed.bind(id))
	add_child(button)
	hotspots[id] = button


func _build_chrome() -> void:
	dimmer = ColorRect.new()
	dimmer.color = Color(0.22, 0.16, 0.1, 0.28)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.visible = false
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	dimmer.z_index = 20
	add_child(dimmer)
	page = PanelContainer.new()
	page.visible = false
	page.z_index = 30
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(page)
	page_scroll = ScrollContainer.new()
	page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(page_scroll)
	page_box = VBoxContainer.new()
	page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_box.add_theme_constant_override("separation", 8)
	page_scroll.add_child(page_box)
	hud = PanelContainer.new()
	hud.z_index = 40
	add_child(hud)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	hud.add_child(row)
	hud_text = Label.new()
	hud_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_text.add_theme_font_size_override("font_size", 15)
	row.add_child(hud_text)
	row.add_child(_btn("账单", "hud_bill", _show_bill))
	row.add_child(_btn("菜单", "hud_menu", _show_menu))
	world_image = TextureRect.new()
	world_image.visible = false
	world_image.z_index = 6
	world_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	world_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	world_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(world_image)


func _layout() -> void:
	var view := get_viewport_rect().size
	if view.x < 32.0 or view.y < 32.0:
		return
	var hud_h := 64.0 if view.y >= 520.0 else 56.0
	hud.position = Vector2(8, 8)
	hud.size = Vector2(view.x - 16, hud_h)
	var top := hud_h + 16.0
	var area := Rect2(8, top, view.x - 16, maxf(80.0, view.y - top - 8))
	room.visible = mode == "room"
	var scale := minf(area.size.x / CANVAS.x, area.size.y / CANVAS.y)
	if mode == "room" and scale < 0.46:
		area.size.y = maxf(80.0, area.size.y - 56.0)
		scale = minf(area.size.x / CANVAS.x, area.size.y / CANVAS.y)
	room.scale = Vector2(scale, scale)
	var drawn := CANVAS * scale
	room.position = area.position + (area.size - drawn) * 0.5
	_place_hotspots(scale, view)
	page.position = Vector2(8, top)
	page.size = Vector2(view.x - 16, maxf(80.0, view.y - top - 8))
	world_image.position = area.position
	world_image.size = area.size
	_place_world_buttons()


func _place_hotspots(scale: float, view: Vector2) -> void:
	var spots := {
		"bed": Vector2(620, 470),
		"shelf": Vector2(890, 340),
		"door": Vector2(1112, 430),
		"computer": Vector2(800, 510),
	}
	var order := ["bed", "computer", "shelf", "door"]
	for id in hotspots.keys():
		var button: Button = hotspots[id]
		var size := Vector2(112, 48)
		var origin := Vector2.ZERO
		if scale < 0.46:
			var slot := order.find(id)
			var gap := (view.x - 16.0) / float(order.size())
			size = Vector2(maxf(88.0, gap - 8.0), 48)
			origin = Vector2(8.0 + gap * float(slot), view.y - 56.0)
		else:
			var point: Vector2 = spots.get(id, Vector2(700, 500))
			origin = room.position + point * scale - size * 0.5
		origin.x = clampf(origin.x, 8, maxf(8, view.x - size.x - 8))
		origin.y = clampf(origin.y, 72, maxf(72, view.y - size.y - 8))
		button.position = origin
		button.size = size
		button.visible = mode == "room" and page != null and not page.visible


func _apply_room() -> void:
	var who_hidden := sim != null and sim.gender == "m"
	var working := sim != null and sim.pose == "work" and not who_hidden
	var tier2 := sim != null and sim.house_tier >= 2
	var better_bed := sim != null and int(sim.furniture.get("bed", 1)) >= 2
	for id in layer_nodes.keys():
		var node: TextureRect = layer_nodes[id]
		var pose := str(node.get_meta("pose", "both"))
		node.visible = pose == "both" or (pose == "work" and working) or (pose == "idle" and not working and not who_hidden)
		node.position = Vector2.ZERO
		if id == "floor":
			node.texture = _tex("res://assets/room2d/01_floor_warm.png" if tier2 else "res://assets/room2d/01_floor.png")
		if id == "bed":
			node.texture = _tex("res://assets/room2d/08_bed_better.png" if better_bed else "res://assets/room2d/08_bed.png")
			if tier2:
				var shift: Array = meta.get("tier2_offset", {}).get("bed", [0, 0])
				node.position = Vector2(float(shift[0]), float(shift[1]))
		if id == "shelf" and tier2:
			var shift: Array = meta.get("tier2_offset", {}).get("shelf", [0, 0])
			node.position = Vector2(float(shift[0]), float(shift[1]))
	if screen != null:
		var recorder := sim != null and int(sim.furniture.get("recorder", 0)) >= 1
		screen.ink = Color("7EA89A") if working else Color("5E7278")
		if recorder:
			screen.ink = screen.ink.lightened(0.18)
		screen.queue_redraw()
	_refresh_hud()


func _show_title() -> void:
	sim = null
	mode = "title"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("自媒体经营日记", 28))
	page_box.add_child(_wrap("给自己起个名字。房间里的人目前只有这一套女性形象。"))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "名字，最多 8 个字"
	name_edit.text = "小林"
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.set_meta("ui_id", "name_edit")
	page_box.add_child(name_edit)
	var genders := HBoxContainer.new()
	genders.add_theme_constant_override("separation", 8)
	genders.add_child(_btn("女", "gender_f", _noop))
	var male := _btn("男 · 还没画好", "gender_m", _noop)
	male.disabled = true
	genders.add_child(male)
	page_box.add_child(genders)
	page_box.add_child(_btn("开始", "start_game", _start_game))
	var cont := _btn("继续自动档", "continue_auto", _load_auto)
	cont.disabled = not AccountSave.peek(AccountSave.AUTO_PATH).get("ok", false)
	page_box.add_child(cont)
	page_box.add_child(_btn("设置", "open_settings", _show_settings))
	_apply_room()
	_layout()


func _start_game() -> void:
	var person := name_edit.text.strip_edges() if name_edit != null else "小林"
	if person.length() > 8:
		person = person.substr(0, 8)
	if AccountSave.peek(AccountSave.AUTO_PATH).get("ok", false):
		_confirm("开始新的一局会在第一次跨日时换掉自动档。手动档不动。", _really_start.bind(person))
		return
	_really_start(person)


func _really_start(person: String) -> void:
	sim = AccountSim.create_new(rules, int(Time.get_unix_time_from_system()) % 900000000 + 1, person, "f")
	_show_room()


func _show_room() -> void:
	if sim == null:
		_show_title()
		return
	if sim.phase != "playing":
		_show_over()
		return
	if sim.away != "":
		_show_place(sim.away)
		return
	mode = "room"
	_set_page(false)
	world_image.visible = false
	if sim.pose == "work" and sim.active_work().is_empty():
		sim.pose = "idle"
	_apply_room()
	_layout()


func _show_computer() -> void:
	if sim == null or sim.phase != "playing" or sim.away != "":
		return
	mode = "computer"
	sim.pose = "work" if not sim.active_work().is_empty() else "idle"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("电脑", 26))
	var work := sim.active_work()
	if work.is_empty():
		var home := sim.home_series()
		page_box.add_child(_wrap("接着做「%s」。%s。做满 %d 段可以发布，曝光从第二天开始。" % [str(home.get("name", "")), str(home.get("label", "")), sim.n("segments_needed")]))
		page_box.add_child(_wrap("一段大约 %d 分钟，体力 %d，灵感 %d。" % [sim.segment_minutes(), sim.segment_stamina(), sim.segment_inspiration()]))
		page_box.add_child(_btn("开始这一件", "start_series", _start_home))
		if sim.offer_open:
			page_box.add_child(_wrap("有一个限时尝试，可以不做。时效强：人来得快，也走得快。放到第 %d 日。" % sim.offer_until))
			page_box.add_child(_btn("做这次尝试", "accept_attempt", _accept_attempt))
			page_box.add_child(_btn("这次不做", "decline_attempt", _decline_attempt))
	else:
		var series := sim.series_by_id(str(work.get("series_id", "")))
		var medium := "视频" if str(work.get("medium", "")) == "video" else "文章"
		page_box.add_child(_label("作品 %d · %s" % [int(work.get("number", 0)), str(series.get("name", ""))], 22))
		page_box.add_child(_wrap("%s · %s · 进度 %d/%d" % [medium, str(series.get("label", "")), int(work.get("progress", 0)), int(work.get("needed", 3))]))
		page_box.add_child(_wrap("下一段 %d 分钟，体力 %d，灵感 %d。媒介不改变观看预算。" % [sim.segment_minutes(), sim.segment_stamina(), sim.segment_inspiration()]))
		if bool(work.get("issue_open", false)):
			page_box.add_child(_wrap("这段录音听不清。可以补录，补完只是去掉这个问题，不会让收入翻倍。"))
			page_box.add_child(_btn("补录一段", "fix_issue", _fix_issue))
		elif int(sim.furniture.get("recorder", 0)) >= 1:
			page_box.add_child(_wrap("录音设备在，这次不会因为听不清再停一次。"))
		if int(work.get("progress", 0)) < int(work.get("needed", 3)):
			var go := _btn("再做一段", "work_segment", _work_segment)
			go.disabled = sim.stamina < sim.segment_stamina() or sim.inspiration < sim.segment_inspiration()
			page_box.add_child(go)
		else:
			page_box.add_child(_btn("发布。明日起才有曝光", "publish_work", _publish_work))
		var other := "改记成文章" if str(work.get("medium", "")) == "video" else "改记成视频"
		page_box.add_child(_btn(other, "toggle_medium", _toggle_medium))
	for item in sim.works:
		if str(item.get("status", "")) == "published" or str(item.get("id", "")) == sim.active_id:
			continue
		page_box.add_child(_btn("继续搁下的作品 %d" % int(item.get("number", 0)), "resume_%s" % str(item.get("id", "")), _resume.bind(str(item.get("id", "")))))
	page_box.add_child(_btn("作品", "open_works", _show_works))
	page_box.add_child(_btn("账号", "open_account", _show_account))
	page_box.add_child(_btn("回到房间", "back_room", _show_room))
	if not bool(sim.hints.get("computer", false)):
		page_box.add_child(_wrap("做满三段再发布。发出去的当天没有收入。"))
		page_box.add_child(_btn("知道了", "dismiss_hint", _dismiss_hint))
	_apply_room()


func _start_home() -> void:
	_sfx()
	var result := sim.start_project(str(sim.home_series().get("id", "")))
	if not result.get("ok", false):
		_note("没开始", str(result.get("reason", "")))
		return
	_show_computer()


func _accept_attempt() -> void:
	_sfx()
	var result := sim.accept_attempt()
	if not result.get("ok", false):
		_note("没开始", str(result.get("reason", "")))
		return
	_show_computer()


func _decline_attempt() -> void:
	sim.decline_attempt()
	_show_computer()


func _resume(id: String) -> void:
	sim.active_id = id
	sim.pose = "work"
	_show_computer()


func _toggle_medium() -> void:
	var work := sim.active_work()
	if work.is_empty():
		return
	sim.set_medium("article" if str(work.get("medium", "")) == "video" else "video")
	_show_computer()


func _work_segment() -> void:
	_sfx()
	_finish_action(sim.work_segment(), _show_computer)


func _fix_issue() -> void:
	_sfx()
	_finish_action(sim.fix_issue(), _show_computer)


func _publish_work() -> void:
	_sfx()
	var result := sim.publish_active()
	if sim.phase != "playing":
		_show_over()
		return
	if not result.get("ok", false):
		_note("没发出去", str(result.get("reason", "")))
		return
	var work: Dictionary = result.get("work", {})
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("作品 %d 发出去了" % int(work.get("number", 0)), 26))
	page_box.add_child(_wrap(str(result.get("notice", ""))))
	page_box.add_child(_wrap("今天的账里还没有它。明天结束才会有第一天的观看和收入。"))
	if bool(work.get("issue_at_publish", false)):
		page_box.add_child(_wrap("带着听不清发了。熟悉的人更少愿意看完，观看预算本身没有因此变多。"))
	page_box.add_child(_btn("看作品", "open_works", _show_works))
	page_box.add_child(_btn("回到房间", "back_room", _show_room))
	_apply_room()


func _dismiss_hint() -> void:
	sim.hints["computer"] = true
	_show_computer()


func _show_works() -> void:
	mode = "works"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("作品", 26))
	var any := false
	for work in sim.works:
		if str(work.get("status", "")) != "published":
			continue
		any = true
		var id := str(work.get("id", ""))
		page_box.add_child(_btn("作品 %d · 第%d日" % [int(work.get("number", 0)), int(int(work.get("published_minute", 0)) / AccountSim.DAY) + 1], "work_%s" % id, _show_work.bind(id)))
	if not any:
		page_box.add_child(_wrap("还没有发出去的作品。"))
	page_box.add_child(_btn("账号", "open_account", _show_account))
	page_box.add_child(_btn("回到电脑", "open_computer", _show_computer))
	if selected_work != "":
		_add_work_detail(selected_work)


func _show_work(id: String) -> void:
	selected_work = id
	_show_works()


func _add_work_detail(id: String) -> void:
	var work := sim.work_by_id(id)
	if work.is_empty():
		return
	var series := sim.series_by_id(str(work.get("series_id", "")))
	page_box.add_child(_label("作品 %d" % int(work.get("number", 0)), 22))
	page_box.add_child(_wrap("%s · %s · %s" % [str(series.get("name", "")), "视频" if str(work.get("medium", "")) == "video" else "文章", _minute_text(int(work.get("published_minute", 0)))]))
	page_box.add_child(_wrap(sim.batch_text(id)))
	var rows: Array = sim.ledger_rows(id)
	if rows.is_empty():
		page_box.add_child(_wrap("曝光还没开始，所以还没有日收入。"))
	else:
		for row in rows:
			page_box.add_child(_wrap("第%d日 观看 %d（老 %d，回访 %d，新 %d，后续带来 %d）收入 %s" % [
				int(row.get("day", 0)), int(row.get("views", 0)), int(row.get("old", 0)), int(row.get("ret", 0)), int(row.get("new", 0)), int(row.get("related", 0)), sim.gold_text(int(row.get("income", 0))),
			]))
			if int(row.get("views", 0)) < 25:
				page_box.add_child(_wrap("这一天样本少，证据不足。"))
	page_box.add_child(_wrap("累计 %s 金。这是每天实际到账的合计，不是预先拆好的总价。" % sim.gold_text(int(work.get("paid", 0)))))
	page_box.add_child(_btn("接着做这个系列", "continue_series", _continue_series.bind(id)))


func _continue_series(id: String) -> void:
	var work := sim.work_by_id(id)
	var result := sim.start_project(str(work.get("series_id", "")), id)
	if not result.get("ok", false):
		_note("没开始", str(result.get("reason", "")))
		return
	_show_computer()


func _show_account() -> void:
	mode = "account"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("账号", 26))
	var day := sim.absolute_day() - 1
	if day >= 1 and sim.settled.has(str(day)):
		var books: Dictionary = sim.day_books(day)
		page_box.add_child(_wrap("第%d日实际到账 %s 金。其中当天开始曝光的新作 %s，更早的作品 %s。" % [day, sim.gold_text(int(books.get("income", 0))), sim.gold_text(int(books.get("fresh", 0))), sim.gold_text(int(books.get("old", 0)))]))
		page_box.add_child(_wrap("新观众 %d。老观众回访 %d。由后续带到旧作 %d。回访已经算在同一份观看预算里，没有再加一份。" % [int(books.get("new_views", 0)), int(books.get("return_views", 0)), int(books.get("related_views", 0))]))
		var series_map: Dictionary = books.get("series", {})
		for item in sim.series:
			var sid := str(item.get("id", ""))
			if not series_map.has(sid):
				continue
			var pack: Dictionary = series_map[sid]
			page_box.add_child(_wrap("「%s」当天合计 %s。新作 %s，旧作 %s。只看新作会把挪走的观看也算成增长。" % [str(item.get("name", "")), sim.gold_text(int(pack.get("income", 0))), sim.gold_text(int(pack.get("fresh", 0))), sim.gold_text(int(pack.get("old", 0)))]))
	else:
		page_box.add_child(_wrap("还没有过完一整日，所以还没有日收入。"))
	for item in sim.series:
		page_box.add_child(_wrap("「%s」%s。常看 %d 人。常看会回来分同一份预算，不会按人头另发工资。" % [str(item.get("name", "")), str(item.get("label", "")), int(item.get("loyal", 0))]))
	page_box.add_child(_wrap("常看合计 %d。粉丝数只表示这层关系，不单独产生收入。" % sim.loyal_total()))
	page_box.add_child(_btn("作品", "open_works", _show_works))
	page_box.add_child(_btn("回到房间", "back_room", _show_room))


func _show_bill() -> void:
	if sim == null:
		return
	mode = "bill"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("账单", 26))
	page_box.add_child(_wrap(sim.next_rent_text()))
	page_box.add_child(_wrap("已计提 %s 金。换房不会把这笔清掉。" % sim.gold_text(sim.accrued_rent)))
	page_box.add_child(_wrap(sim.next_loan_text()))
	page_box.add_child(_wrap("现金 %s 金。付不起就结束，不会扣成负数。" % sim.gold_text(sim.money)))
	page_box.add_child(_wrap("买房还没开放，参考价 %s 金，这里不能付款。" % sim.gold_text(sim.n("home_price_closed"))))
	page_box.add_child(_btn("返回", "back_from_bill", _back_from_modal))


func _hot_pressed(id: String) -> void:
	if sim == null or sim.phase != "playing" or mode != "room":
		return
	_sfx()
	match id:
		"bed":
			_show_bed()
		"shelf":
			_show_shelf()
		"computer":
			_show_computer()
		"door":
			_show_city()


func _show_bed() -> void:
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("床", 26))
	var better := int(sim.furniture.get("bed", 1)) >= 2
	page_box.add_child(_wrap("小憩 %d 分钟，大约恢复 %d 体力。睡到早上恢复更多。%s" % [sim.n("nap_minutes"), sim.n("nap_gain_bed") if better else sim.n("nap_gain"), "这张床已经换过，休息恢复更多。" if better else "换一张更好的床只改善休息。"]))
	page_box.add_child(_btn("小憩", "nap", _do_nap))
	page_box.add_child(_btn("睡到早上", "sleep", _do_sleep))
	page_box.add_child(_btn("回到房间", "back_room", _show_room))


func _show_shelf() -> void:
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("书架", 26))
	var better := int(sim.furniture.get("shelf", 1)) >= 2
	page_box.add_child(_wrap("阅读 %d 分钟，灵感 %+d。练习会让下一段稍短一点，不直接增加观看。" % [sim.n("read_minutes"), sim.n("read_gain_shelf") if better else sim.n("read_gain")]))
	page_box.add_child(_btn("阅读", "read_home", _do_read))
	page_box.add_child(_btn("练习表达", "study_expression", _do_study.bind("expression")))
	page_box.add_child(_btn("练习制作", "study_craft", _do_study.bind("craft")))
	page_box.add_child(_btn("吃的", "open_items", _show_items))
	page_box.add_child(_btn("回到房间", "back_room", _show_room))


func _show_items() -> void:
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("吃的", 26))
	for good in rules.get("goods", []):
		var id := str(good.get("id", ""))
		page_box.add_child(_btn("%s × %d" % [str(good.get("name", "")), int(sim.items.get(id, 0))], "use_%s" % id, _use_item.bind(id)))
	page_box.add_child(_btn("返回", "back_shelf", _show_shelf))


func _do_nap() -> void:
	_finish_action(sim.nap(), _show_room)


func _do_sleep() -> void:
	_finish_action(sim.sleep_until_morning(), _show_room)


func _do_read() -> void:
	_finish_action(sim.read_home(), _show_room)


func _do_study(stat: String) -> void:
	_finish_action(sim.study(stat), _show_room)


func _use_item(id: String) -> void:
	var result := sim.use_item(id)
	if not result.get("ok", false):
		_note("没用上", str(result.get("reason", "")))
		return
	_note("吃过了", str(result.get("reason", "")))


func _show_city() -> void:
	if sim == null or sim.away != "":
		return
	mode = "city"
	_set_page(false)
	world_image.visible = true
	world_image.texture = _tex("res://assets/world/city.jpg")
	_clear_world_buttons()
	for spot in meta.get("city_hotspots", []):
		_world_button(str(spot.get("label", "")), spot.get("polygon", []), "city_%s" % str(spot.get("id", "")), _city_pick.bind(str(spot.get("id", ""))))
	_layout()
	_refresh_hud()


func _city_pick(id: String) -> void:
	_sfx()
	if id == "home":
		_show_room()
		return
	_show_place(id)


func _show_place(id: String) -> void:
	mode = "place"
	_set_page(true)
	world_image.visible = false
	_clear_world_buttons()
	_clear(page_box)
	var place := sim._place(id)
	page_box.add_child(_label(str(place.get("name", id)), 26))
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(0, 140 if get_viewport_rect().size.y >= 520 else 96)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture = _tex("res://assets/world/%s.jpg" % id)
	page_box.add_child(picture)
	if sim.away == id:
		page_box.add_child(_wrap("已经在这里。回家要走 %d 分钟。" % int(place.get("trip", 15))))
		if int(place.get("activity", 0)) > 0 and id != "gym":
			page_box.add_child(_btn("待一会儿", "do_activity", _do_activity))
		if id == "gym":
			_add_gym()
		if id == "mall":
			page_box.add_child(_btn("看看商品", "open_shop", _show_shop))
		page_box.add_child(_btn("回家", "return_home", _do_return))
	else:
		var trip := int(place.get("trip", 15))
		var cost := int(place.get("cost", 0))
		if bool(place.get("interruptible", true)):
			page_box.add_child(_wrap("出发 %d 分钟。确认后才走时。现在离开不花时间。" % trip))
		else:
			page_box.add_child(_wrap("一次去完并回家，大约 %d 分钟%s。结束时若已打烊就去不了。" % [trip * 2 + int(place.get("activity", 0)), "，门票 %s 金" % sim.gold_text(cost) if cost > 0 else ""]))
		var go := _btn("出发" if bool(place.get("interruptible", true)) else "去一趟", "depart", _do_depart.bind(id))
		go.disabled = sim.money < cost
		page_box.add_child(go)
		page_box.add_child(_btn("留在城市", "back_city", _show_city))
	_apply_room()


func _add_gym() -> void:
	page_box.add_child(_wrap("选一档就练。没有排课。这周还能练 %d 次。" % maxi(0, 3 - sim.gym_week)))
	for pack in rules.get("gym_packages", []):
		var id := str(pack.get("id", ""))
		var button := _btn("%s · %s 金 · 体力 %d" % [str(pack.get("name", "")), sim.gold_text(int(pack.get("cost", 0))), int(pack.get("stamina_cost", 0))], "gym_%s" % id, _do_gym.bind(id))
		button.disabled = sim.money < int(pack.get("cost", 0)) or sim.stamina < int(pack.get("stamina_cost", 0)) or sim.gym_week >= 3
		page_box.add_child(button)


func _do_depart(id: String) -> void:
	_finish_action(sim.depart(id), _after_depart.bind(id))


func _after_depart(id: String) -> void:
	if sim != null and sim.phase == "playing":
		if sim.away == "":
			_show_room()
		else:
			_show_place(id)


func _do_activity() -> void:
	var place_id := sim.away if sim != null else "park"
	_finish_action(sim.do_activity(), _show_place.bind(place_id))


func _do_return() -> void:
	_finish_action(sim.return_home(), _show_room)


func _do_gym(id: String) -> void:
	_finish_action(sim.gym(id), _show_place.bind("gym"))


func _show_shop() -> void:
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("商场", 26))
	page_box.add_child(_wrap("钱不够就整笔取消。生活装饰不改变工作和收入。"))
	for good in rules.get("goods", []):
		var id := str(good.get("id", ""))
		var button := _btn("%s · %s 金 · 体力 +%d" % [str(good.get("name", "")), sim.gold_text(int(good.get("cost", 0))), int(good.get("stamina", 0))], "buy_%s" % id, _buy_good.bind(id))
		button.disabled = sim.money < int(good.get("cost", 0)) or int(sim.items.get(id, 0)) >= 5
		page_box.add_child(button)
	_shop_upgrade("更好的床", "bed", sim.n("bed_price"), int(sim.furniture.get("bed", 1)) >= 2, "休息恢复更多，毯子颜色也会换")
	_shop_upgrade("更好的书架", "shelf", sim.n("shelf_price"), int(sim.furniture.get("shelf", 1)) >= 2, "在家阅读多一点灵感")
	_shop_upgrade("录音设备", "recorder", sim.n("recorder_price"), int(sim.furniture.get("recorder", 0)) >= 1, "之后不再出现听不清，也不增加观看")
	_shop_upgrade("窗边的植物", "decor", sim.n("decor_price"), int(sim.furniture.get("decor", 0)) >= 1, "生活装饰，不改变工作和收入")
	var move := _btn("换到较好的出租屋 · %s 金" % sim.gold_text(sim.n("move_fee")), "move_house", _move_house)
	move.disabled = sim.house_tier >= 2 or sim.money < sim.n("move_fee")
	page_box.add_child(move)
	page_box.add_child(_wrap("换租后周租变高，已经计提的房租还要付。房间会换成更暖的地板，床和书架挪开一点。"))
	page_box.add_child(_wrap("买房还没开放。参考价 %s 金，不能在这里付款。" % sim.gold_text(sim.n("home_price_closed"))))
	page_box.add_child(_btn("返回商场门口", "back_place", _show_place.bind("mall")))


func _shop_upgrade(title: String, slot: String, price: int, owned: bool, detail: String) -> void:
	var text := "%s · %s" % [title, "已经有了" if owned else "%s 金 · %s" % [sim.gold_text(price), detail]]
	var button := _btn(text, "upgrade_%s" % slot, _buy_upgrade.bind(slot))
	button.disabled = owned or sim.money < price
	page_box.add_child(button)


func _buy_good(id: String) -> void:
	var before := sim.money
	var result := sim.buy_good(id)
	if not result.get("ok", false) or sim.money > before:
		_note("没买成", str(result.get("reason", "钱不够，没扣。")))
		return
	_show_shop()


func _buy_upgrade(slot: String) -> void:
	var before := sim.money
	var result := sim.buy_upgrade(slot)
	if not result.get("ok", false) or sim.money > before:
		_note("没买成", str(result.get("reason", "钱不够，没扣。")))
		return
	_show_shop()


func _move_house() -> void:
	var before := sim.money
	var accrued := sim.accrued_rent
	var result := sim.move_house()
	if not result.get("ok", false) or sim.money > before or sim.accrued_rent < accrued:
		_note("没换成", str(result.get("reason", "")))
		return
	_note("搬好了", "较好的出租屋。已计提的房租还在，地板更暖，床和书架挪开了一点。")


func _show_menu() -> void:
	if sim == null:
		_show_settings()
		return
	mode = "menu"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("菜单", 26))
	page_box.add_child(_wrap(sim.clock_text()))
	page_box.add_child(_btn("继续", "resume_play", _back_from_modal))
	page_box.add_child(_btn("作品", "open_works", _show_works))
	page_box.add_child(_btn("账号", "open_account", _show_account))
	page_box.add_child(_btn("账单", "menu_bill", _show_bill))
	for slot in range(1, AccountSave.SLOTS + 1):
		var peek := AccountSave.peek(AccountSave.manual_path(slot))
		var label := "槽 %d 空" % slot
		if peek.get("ok", false):
			label = "槽 %d · %s · 第%d日 · %s" % [slot, str(peek.get("name", "")), int(peek.get("day", 1)), sim.gold_text(int(peek.get("money", 0)))]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(_btn("存" + label, "save_%d" % slot, _ask_save.bind(slot)))
		var load_button := _btn("读", "load_%d" % slot, _load_slot.bind(slot))
		load_button.disabled = not peek.get("ok", false)
		row.add_child(load_button)
		page_box.add_child(row)
	var auto := AccountSave.peek(AccountSave.AUTO_PATH)
	var auto_btn := _btn("自动档还没有" if not auto.get("ok", false) else "自动档 · 第%d日 · %s" % [int(auto.get("day", 1)), sim.gold_text(int(auto.get("money", 0)))], "load_auto", _load_auto)
	auto_btn.disabled = not auto.get("ok", false)
	page_box.add_child(auto_btn)
	page_box.add_child(_btn("设置", "open_settings", _show_settings))
	page_box.add_child(_btn("回到标题", "title", _show_title))


func _show_settings() -> void:
	var back_mode := mode
	mode = "settings"
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("设置", 26))
	page_box.add_child(_btn("音效开" if not bool(settings.get("sfx", true)) else "音效关", "toggle_sfx", _toggle_sfx))
	page_box.add_child(_wrap("手动档和自动档分开。覆盖前会再问一次。"))
	page_box.add_child(_btn("返回", "back_settings", _show_menu if sim != null else _show_title))
	mode = back_mode if back_mode == "menu" else mode


func _toggle_sfx() -> void:
	settings["sfx"] = not bool(settings.get("sfx", true))
	_save_settings()
	_show_settings()


func _ask_save(slot: int) -> void:
	if AccountSave.peek(AccountSave.manual_path(slot)).get("ok", false):
		_confirm("覆盖槽 %d？自动档不会被动。" % slot, _save_slot.bind(slot))
		return
	_save_slot(slot)


func _save_slot(slot: int) -> void:
	if sim == null:
		return
	var result := AccountSave.save_to_path(sim, AccountSave.manual_path(slot))
	_note("存档", "槽 %d 已保存。" % slot if result.get("ok", false) else str(result.get("message", "")))


func _load_slot(slot: int) -> void:
	_load_path(AccountSave.manual_path(slot))


func _load_auto() -> void:
	_load_path(AccountSave.AUTO_PATH)


func _load_path(path: String) -> void:
	var result := AccountSave.load_from_path(path, rules)
	if not result.get("ok", false):
		_note("读档", str(result.get("message", "")))
		return
	sim = result["sim"]
	if sim.phase != "playing":
		_show_over()
		return
	_show_room()


func _confirm(text: String, action: Callable) -> void:
	confirm_action = action
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label("确认", 26))
	page_box.add_child(_wrap(text))
	page_box.add_child(_btn("确认", "confirm_yes", _run_confirm))
	page_box.add_child(_btn("返回", "confirm_no", _show_menu if sim != null else _show_title))


func _run_confirm() -> void:
	var action := confirm_action
	confirm_action = Callable()
	if action.is_valid():
		action.call()


func _show_over() -> void:
	mode = "over"
	_set_page(true)
	_autosave()
	_clear(page_box)
	page_box.add_child(_label("这期没撑住", 26))
	page_box.add_child(_wrap(sim.loss_reason if sim != null else ""))
	if sim != null:
		page_box.add_child(_wrap("停在 %s。现金 %s。自动档停在这一下，不能当成第二天继续。" % [sim.clock_text(), sim.gold_text(sim.money)]))
	page_box.add_child(_btn("读取槽 1", "load_1", _load_slot.bind(1)))
	page_box.add_child(_btn("回到标题", "title", _show_title))
	_refresh_hud()


func _note(title: String, body: String) -> void:
	_set_page(true)
	_clear(page_box)
	page_box.add_child(_label(title, 26))
	page_box.add_child(_wrap(body))
	page_box.add_child(_btn("继续", "note_ok", _back_from_modal))
	_apply_room()


func _finish_action(result: Dictionary, then: Callable) -> void:
	if bool(result.get("bankrupt", false)) or (sim != null and sim.phase != "playing"):
		_show_over()
		return
	if not result.get("ok", false):
		_note("没有做成", str(result.get("reason", "")))
		return
	_after_reports(result.get("report", {}))
	var reason := str(result.get("reason", ""))
	if reason != "":
		_note("做完了", reason + _report_lines(result.get("report", {})))
	elif then.is_valid():
		then.call()


func _after_reports(report: Dictionary) -> void:
	if report.is_empty() or sim == null:
		return
	for item in report.get("snapshots", []):
		if typeof(item) == TYPE_DICTIONARY:
			AccountSave.save_to_path(AccountSim.from_state(rules, item), AccountSave.AUTO_PATH)
	for item in report.get("reports", []):
		if typeof(item) != TYPE_DICTIONARY or bool(item.get("skipped", false)):
			continue
		_autosave()
		if bool(item.get("lost", false)):
			return


func _report_lines(report: Dictionary) -> String:
	var text := ""
	for item in report.get("reports", []):
		if typeof(item) != TYPE_DICTIONARY or bool(item.get("skipped", false)):
			continue
		text += "\n第%d日到账 %s。" % [int(item.get("day", 0)), sim.gold_text(int(item.get("income", 0)))]
		if int(item.get("rent", 0)) > 0:
			text += "交租 %s。" % sim.gold_text(int(item.get("rent", 0)))
		if int(item.get("loan", 0)) > 0:
			text += "还贷 %s。" % sim.gold_text(int(item.get("loan", 0)))
		var books: Dictionary = item.get("books", {})
		if int(books.get("income", 0)) > 0:
			text += "新作 %s，旧作 %s。" % [sim.gold_text(int(books.get("fresh", 0))), sim.gold_text(int(books.get("old", 0)))]
	return text


func _back_from_modal() -> void:
	if sim == null:
		_show_title()
		return
	if sim.phase != "playing":
		_show_over()
		return
	if sim.away != "":
		_show_place(sim.away)
		return
	_show_room()


func _autosave() -> void:
	if sim == null:
		return
	AccountSave.save_to_path(sim, AccountSave.AUTO_PATH)


func _set_page(open: bool) -> void:
	page.visible = open
	dimmer.visible = open
	if open:
		world_image.visible = false
		_clear_world_buttons()
	for id in hotspots.keys():
		hotspots[id].visible = not open and mode == "room"
	_refresh_hud()


func _refresh_hud() -> void:
	if hud_text == null:
		return
	if sim == null:
		hud_text.text = "还没开始"
		return
	var where := "家里"
	if sim.away != "":
		where = str(sim._place(sim.away).get("name", sim.away))
	var face := ""
	if sim.gender == "m":
		face = " 男性形象还没画好。"
	hud_text.text = "%s  %s  %s 金  体力 %d/%d  灵感 %d  常看 %d%s" % [sim.clock_text(), where, sim.gold_text(sim.money), sim.stamina, sim.stamina_max, sim.inspiration, sim.loyal_total(), face]


func _world_button(text: String, polygon: Array, id: String, cb: Callable) -> void:
	var button := _btn(text, id, cb)
	button.z_index = 35
	var center := Vector2.ZERO
	for point in polygon:
		center += Vector2(float(point[0]), float(point[1]))
	if not polygon.is_empty():
		center /= float(polygon.size())
	button.set_meta("image_point", center)
	add_child(button)
	world_buttons.append(button)


func _place_world_buttons() -> void:
	if world_buttons.is_empty() or world_image.texture == null:
		return
	var image_size := Vector2(world_image.texture.get_width(), world_image.texture.get_height())
	var scale := minf(world_image.size.x / image_size.x, world_image.size.y / image_size.y)
	var drawn := image_size * scale
	var origin := world_image.position + (world_image.size - drawn) * 0.5
	var view := get_viewport_rect().size
	for button in world_buttons:
		var point: Vector2 = button.get_meta("image_point", Vector2.ZERO)
		button.size = Vector2(120, 48)
		button.position = origin + point * scale - button.size * 0.5
		button.position.x = clampf(button.position.x, 8, maxf(8, view.x - button.size.x - 8))
		button.position.y = clampf(button.position.y, 72, maxf(72, view.y - button.size.y - 8))


func _clear_world_buttons() -> void:
	for button in world_buttons:
		if is_instance_valid(button):
			button.queue_free()
	world_buttons.clear()


func _minute_text(minute: int) -> String:
	var day := int(minute / AccountSim.DAY) + 1
	var mins := minute % AccountSim.DAY
	return "第%d日 %02d:%02d 发布" % [day, int(mins / 60), mins % 60]


func _btn(text: String, id: String, cb: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.set_meta("ui_id", id)
	button.custom_minimum_size = Vector2(88, 48)
	button.add_theme_font_size_override("font_size", 16)
	if cb.is_valid():
		button.pressed.connect(cb)
	return button


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", ThemeBuilder.INK)
	return label


func _wrap(text: String) -> Label:
	var label := _label(text, 16)
	label.add_theme_color_override("font_color", ThemeBuilder.INK_SOFT)
	return label


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _tex(path: String) -> Texture2D:
	var loaded: Resource = load(path)
	return loaded if loaded is Texture2D else null


func _sfx() -> void:
	if bool(settings.get("sfx", true)) and click_player != null:
		click_player.play()


func _tone() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	var frames := 700
	var data := PackedByteArray()
	data.resize(frames)
	for i in frames:
		data[i] = int(clamp((sin(float(i) / 22050.0 * TAU * 660.0) * 0.2 + 1.0) * 0.5 * 255.0, 0, 255))
	stream.data = data
	return stream


func _load_settings() -> void:
	if FileAccess.file_exists("user://settings_r02.json"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://settings_r02.json"))
		if typeof(parsed) == TYPE_DICTIONARY:
			settings = parsed


func _save_settings() -> void:
	var file := FileAccess.open("user://settings_r02.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(settings))


func _noop() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back_from_modal()
		get_viewport().set_input_as_handled()


class ScreenInk extends Node2D:
	var points := PackedVector2Array()
	var ink := Color("5E7278")

	func _draw() -> void:
		if points.size() < 3:
			return
		draw_colored_polygon(points, ink)
		var left: Vector2 = points[0].lerp(points[3] if points.size() > 3 else points[0], 0.35)
		var right: Vector2 = points[1].lerp(points[2] if points.size() > 2 else points[1], 0.35)
		for i in 3:
			var y := float(i + 1) / 4.0
			draw_line(left.lerp(points[points.size() - 1], y), right.lerp(points[2] if points.size() > 2 else right, y), Color("F4F7F2"), 2.0)
