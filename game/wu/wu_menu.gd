extends "res://game/wu/wu_stages.gd".Part
## 营中整备沿用同一套字库、边框、手柄和虚拟按键。
const Stage = preload("res://game/wu/wu_stages.gd")
const Army = preload("res://game/state/army.gd")
const Archive = preload("res://game/wu/wu_archive.gd")
const PAGE := 7
var field:
	get:
		return ui.field


func book():
	var seen: Array = wu.archive.sightings()
	var entries := []
	var roles: Array = cast.book.keys()
	for key in roles:
		entries.append(cast.book[key] if key in seen else {})
	field.show_book(
		"江东图鉴",
		entries,
		func(_k): field.back(),
		{"roles": roles, "page_size": PAGE, "locked_hint": "在东征途中战胜这位武将后收录。"}
	)


# 灭吴后可以重温各战。从上一处城门或渡口动身。
func revisit():
	if not wu.active or wu.between or progress.stage != Stage.MARKET or progress.won < Stage.PALACE:
		return
	field.start()
	var stages: Array = cast.chapters.slice(0, Stage.PALACE).map(func(c): return c.title.get_slice(" · ", 0))
	field.go("wu_route", "旧日战场", stages, _replay, {"page_size": PAGE})


func _replay(i: int):
	field.close()
	match i + 1:
		Stage.SHITING:
			wu.shiting.reset()
			wu.road.open("dongcun")
		Stage.JIASHI:
			wu.shiting.reset()
			wu.enter(Stage.JIASHI)
		Stage.PALACE:
			wu.enter(Stage.CHAISANG, true, [22, 9, 0, 1])
		_:
			wu.road.open(["hall", "nanjun", "fan", "chibi", "chaisang"][i])


static func available(s: Dictionary) -> Array:
	return s.reserve.filter(func(id): return id not in Archive.GUESTS and id != Army.LADY)


func camp():
	if not wu.active or field.combat or ui.mode != ui.Mode.FIELD or ui.host.pos != ui.host.dest:
		return
	if wu.between:
		field.start()
		field.go(
			"wu_rain",
			"柴桑旧市",
			["去池东寻人", "回朝"],
			func(i):
				if i == 0:
					field.close()
				else:
					field.confirm("回朝后将从接碗前再战。", wu.leave, "回朝")
		)
		return
	field.open_march_menu(field.PARTY_COMMANDS + ["编成", "图鉴", "记录", "回朝"])
	field.current.extra.save_at = field.PARTY_COMMANDS.size() + 2


func camp_command(i: int):
	match i:
		0:
			field.go("wu_party", "编成所", ["调入部将", "调回营中"], office)
		1:
			book()
		2:
			var saved: bool = wu.checkpoint()
			field.save_result(saved, "灭吴进度已保存" if saved else "写入失败，请检查存档目录")
		3:
			field.confirm_save("记录灭吴进度，返回洛阳大殿？", close_volume, "回朝")


func close_volume():
	if wu.checkpoint():
		# 回朝后东征场景会释放，让主线音效声道播完这一声。
		var audio = wu.parent_ui.host.sfx
		wu.leave()
		audio.play(audio.SAVE)
	else:
		ui.host.sfx.play(ui.host.sfx.CONFIRM)
		field.confirm("写入失败，仍要离开？", wu.leave, "离开")


func office(i: int):
	var s: Dictionary = field.s
	var options: Array = available(s) if i == 0 else s.order.duplicate()
	if options.is_empty():
		field.alert("没有可以调入的部将")
		return
	if i == 1 and s.order.size() <= 1:
		field.alert("至少要留一人率军")
		return
	if i == 0 and s.order.size() >= Army.Deployment.limit(s):
		field.alert("队伍已满，请先调回一人")
		return
	field.go(
		"wu_members",
		field.current.rows[i],
		field.names(options),
		transfer,
		{"ids": options, "join": i == 0, "page_size": PAGE}
	)


func transfer(i: int):
	var id: int = field.current.extra.ids[i]
	var joining: bool = field.current.extra.join
	field.transfer_officer(id, joining)
	ui.host.form_up(ui.host.facing[0])
	field.back()
	field.alert(field.army.who(id) + ("加入队伍" if joining else "回到营中"))


func draw(ink, page: Dictionary):
	field.cover_window(Color(0., 0., 0., .42))
	ink.frame(76, 61, 360, 598)
	ink.frame(448, 61, 756, 598)
	ink.text(101, 114, 310, page.title, 34, ink.GOLD, 1)
	ink.line(109, 157, 294)
	var pos: int = page.pos
	var start: int = (pos / PAGE) * PAGE
	for i in range(start, mini(start + PAGE, page.rows.size())):
		var y := 204 + 56 * (i - start)
		if i == pos:
			field.draw_rect(Rect2(99, y - 25, 313, 50), Color("484036"))
			ink.cursor(111, y)
		var label: String = page.rows[i]
		var shade: Color = ink.DIM if label == "？？？" else (ink.GOLD if i == pos else ink.WHITE)
		ink.text(140, y, 226, label, 29, shade)
	ink.line(109, 588, 294)
	if page.rows.size() > PAGE:
		ink.pager(255, 621, PAGE, 148)
	else:
		ink.text(100, 621, 312, "取消　返回", 25, ink.DIM, 1)
	match page.id:
		"wu_route":
			stage_info(ink, pos)
		"wu_rain":
			header(ink, "一灯四影", "两阵之间")
			paragraphs(ink, ["雨打池面，有人看见四个影子。", "去池东寻那位白须道人。", "此时回朝，须从接碗前再战。"])
		_:
			team_info(ink, page)
	ink.line(488, 588, 675)
	var footer: String = field.info if field.info else "上下选择　　　确认　　　取消返回"
	ink.text(473, 621, 706, footer, 24, ink.GOLD if field.info else ink.DIM, 1)


func header(ink, heading: String, note: String):
	ink.text(492, 114, 432, heading, 33, ink.GOLD)
	ink.text(910, 114, 248, note, 25, ink.WHITE, 2)
	ink.line(488, 157, 675)


func paragraphs(ink, rows: Array, top := 240):
	for i in rows.size():
		ink.text(490, top + i * 54, 672, rows[i], 27, ink.WHITE, 1)


func stage_info(ink, i: int):
	header(ink, cast.chapters[i].title.get_slice(" · ", 1), "第 %d 战" % (i + 1))
	var wave: Dictionary = cast.waves[cast.chapters[i].key]
	for j in wave.units.size():
		var row: Dictionary = wave.units[j]
		var x: int = 497 + 134 * j
		ink.portrait(x + 10, 212, cast.portrait(row.id), 100, false, true)
		ink.text(x, 347, 120, row.name, 25, ink.WHITE, 1)
	ink.line(511, 397, 628)
	var start: String = [
		"孟津乘船直达夷陵渡",
		"出夷陵，东行至南郡",
		"出南郡，经樊城渡赴江夏",
		"出江夏，往渡口乘船",
		"从柴桑渡步行入城",
		"柴桑东村，青瓦屋前破伏兵",
		"东村西口，救出粮队",
		"从柴桑北桥入殿"
	][i]
	ink.text(488, 455, 675, start, 28, ink.WHITE, 1)
	ink.text(
		488,
		518,
		675,
		wave.formation + ("　　视军令定先手" if wave.key == "ST" else ("　　敌军突袭" if wave.ambush else "")),
		26,
		ink.GOLD,
		1
	)


func party_row(ink, s: Dictionary):
	for j in mini(s.order.size(), 7):
		var id: int = s.order[j]
		var x: int = 492 + 96 * j
		ink.face(x + 5, 209, id, 80)
		ink.text(x, 324, 90, field.army.who(id), 23, ink.WHITE, 1)


func team_info(ink, page: Dictionary):
	var s: Dictionary = field.s
	header(ink, "历练　%d" % s.level, "军师　" + field.army.who(s.advisor))
	party_row(ink, s)
	ink.line(492, 370, 666)
	var rows := []
	if page.id == "wu_members":
		var id: int = page.extra.ids[page.pos]
		var u: Dictionary = field.army.stats(id)
		rows = [field.army.who(id), "武力　%d　　智力　%d　　速度　%d" % [u.strength, u.iq, u.speed]]
	else:
		rows = ["随行　%d　　候补　%d" % [s.order.size(), available(s).size()], "军师调回营中后，需重新任命。"]
	paragraphs(ink, rows, 410 if rows.size() < 4 else 400)
