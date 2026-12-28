extends SceneTree
## 可加入武将审计：①静态——扫描剧情脚本全部 join 调用，与 ROM 证据登记集逐一
## 对照（包括樊城临时替换的吕布军五将，东吴追击另查）；②演出——每名入队武将的名/像可用，
## 各投军事件的章节文本键齐备，{join} 台词替换锚在场；③动态——在真实运行时
## 全员入队验证满编转预备、重复入队无副作用、离队再收承接行装。
const One = preload("res://game/story/chapter_one.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
## 原卡证实入队且游戏复刻的全部武将 id（system.json generals 下标）。
## 鲁肃 238 在 0x75EA1 以 $05F0[0D]→$8003 真编入（id=238，章末军法收束才 leave 封存）。
## 李傕57/郭汜58/张济59/李肃61：$82DD 保存原队，五人以 $801B 接战，$8314 恢复原队。
const ROM_JOIN := [
	2,
	3,
	4,
	5,
	6,
	7,
	8,
	9,
	11,
	12,
	13,
	15,
	16,
	17,
	18,
	32,
	33,
	57,
	58,
	59,
	61,
	67,
	69,
	70,
	75,
	79,
	82,
	83,
	86,
	87,
	102,
	123,
	124,
	201,
	230,
	238,
	240
]
## 原卡战胜临时接战（0x77A3F $BAB0 五将走 party_roster.deploy_wu，非 join 字面量）——
## 不得以 join 字面量出现在剧情脚本。
const ROM_TEMP := [237, 228, 233, 229, 235]
## 投军事件文本键 → 所在章节数据表。
const TEXT_KEYS := {
	5:
	["571", "572", "373", "374", "584", "33a", "33b", "33c", "33d", "340", "341", "34f", "5a3", "5a4", "5a5"],
	4: ["237", "236"],
	6:
	[
		"427",
		"428",
		"429",
		"42a",
		"483",
		"4a1",
		"4b0",
		"4b2",
		"4b9",
		"677",
		"67a",
		"6cf",
		"735",
		"5c4",
		"5d8",
		"5cb",
		"5cc",
		"40a",
		"40b",
		"5ec",
		"5ed",
		"45a",
		"45b",
		"7d5",
		"7d6"
	]
}
var app
var ui
var c
var f
var checks := 0
var failures := 0


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)


func scan_joins() -> Dictionary:
	var out := {}
	# 空格和换行不改变 GDScript 数组表达的指令。
	var join_command := RegEx.create_from_string(r'\[\s*"join"\s*,\s*(\d+)\b')
	var deploy_lu := RegEx.create_from_string(r'\[\s*"deploy_lu"\s*\]')
	var dir := DirAccess.open("res://game/story")
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".gd"):
			var src := FileAccess.get_file_as_string("res://game/story/" + name)
			if deploy_lu.search(src) != null:
				for id in preload("res://game/state/deployment.gd").LU:
					out[id] = true
			for m in join_command.search_all(src):
				out[int(m.get_string(1))] = true
		name = dir.get_next()
	dir.list_dir_end()
	var events: Dictionary = preload("res://game/story/story_choices.gd").data
	for row in events.values():
		if row.has("join"):
			out[int(row.join)] = true
	return out


func run():
	var test_dir := "user://joins_test_" + str(OS.get_process_id())
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_dir)) != OK:
		push_error("无法创建招募测试目录")
		quit(1)
		return
	tracer = FileAccess.open(test_dir.path_join("joins_progress.txt"), FileAccess.WRITE)
	if not tracer:
		push_error("无法写入招募测试记录")
		quit(1)
		return
	mark("A start")
	AudioServer.set_bus_mute(0, true)
	# —— ①静态登记 ——
	var g: Dictionary = scan_joins()
	mark("B static %d ids" % g.size())
	for id in ROM_JOIN:
		check(g.has(id), "join %d registered" % id)
	for id in ROM_TEMP:
		check(not g.has(id), "temp officer %d intentionally not joined" % id)
	check(g.size() == ROM_JOIN.size(), "no extra join ids beyond ROM set")
	var gen: Array = preload("res://data/system.json").data.duplicate(true).generals
	mark("C system.json parsed")
	for id in ROM_JOIN:
		var row: Dictionary = gen[id]
		check(String(row.get("name", "")) != "", "officer %d has name" % id)
		check(bool(row.get("face", false)), "officer %d has portrait" % id)
		check(String(row.get("image", "")) != "", "officer %d has map sprite" % id)
	# —— ②投军文本键与 {join} 替换锚 ——
	for ch in TEXT_KEYS:
		var chapter_name: String = {4: "four", 5: "five", 6: "six"}[ch]
		var path := "res://data/story/chapter_%s.json" % chapter_name
		var text: Dictionary = (load(path) as JSON).data.text
		for k in TEXT_KEYS[ch]:
			check(text.has(k), "ch%d join text %s" % [ch, k])
	mark("D text keys done")
	# —— ③动态：真实运行时全员入队 ——
	print("joins: static+text done, booting")
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	f.records.folder = test_dir
	f.fast_text = true
	f.encounters = false
	for joined_id in [2, 15, 75, 82]:
		f.s.flags.join_enemy = joined_id
		check(c.fill_placeholders("{join}") == f.army.who(joined_id), "join placeholder %d" % joined_id)
	f.s.flags.erase("join_enemy")
	# 验证实际对话命令，招募条件由各章的当面交谈处理。
	for spec in [
		[5, Five.Step.NANJUN, "3B", 13, "yiji_done", {}],
		[6, Six.Step.XISHU, "P125-18", 75, "meng_done", {"invitation": true, "map_done": true}],
		[6, Six.Step.SHU, "4B", 82, "lan_done", {"done_64": true}]
	]:
		var flags: Dictionary = spec[5].duplicate()
		var offer: Array = (
			Five.speak(spec[1], spec[2], spec[3], flags)
			if spec[0] == 5
			else Six.speak(spec[1], spec[2], spec[3], flags, c.roster)
		)
		check(
			(
				not offer.is_empty()
				and offer.back()[0] == "ask"
				and ["join", spec[3]] in offer.back()[2]
				and ["flag", spec[4]] in offer.back()[2]
			),
			"officer offer " + spec[2]
		)
		flags[spec[4]] = true
		var again: Array = (
			Five.speak(spec[1], spec[2], spec[3], flags)
			if spec[0] == 5
			else Six.speak(spec[1], spec[2], spec[3], flags, c.roster)
		)
		check(again.is_empty(), "no repeated recruitment " + spec[2])
	check(Five.speak(Five.Step.NANJUN, "42", 13, {}).is_empty(), "Yi Ji is not in Nanjun")
	for id in [75, 82]:
		var recruited := {"done_64": true, "invitation": true, "map_done": true}
		var camp: Array = Six.speak(Six.Step.SHU, "2C", id, recruited, c.roster)
		check(camp.is_empty(), "no invisible recruitment in camp " + str(id))
	print("joins: booted, joining all")
	mark("E booted")
	for id in ROM_JOIN:
		c.roster.join(id)
		mark("join %d" % id)
		check(f.s.members.has(str(id)), "member %d after join" % id)
	print("joins: all joined, members=", f.s.members.size())
	check(f.s.order.size() == 7, "marching slots capped at 7")
	check(f.s.reserve.size() == f.s.members.size() - 7, "rest moved to reserve")
	var n: int = f.s.members.size()
	c.roster.join(5)
	check(f.s.members.size() == n, "duplicate join is a no-op")
	var before: Array = f.army.bag(5) + f.army.loadout(5)
	c.roster.leave([5])
	check(
		not f.s.members.has("5") and not (5 in f.s.order) and not (5 in f.s.reserve),
		"leave clears member, order and reserve"
	)
	c.roster.join(5)
	var after: Array = f.army.bag(5) + f.army.loadout(5)
	check(f.s.members.has("5") and after.size() == before.size(), "rejoin carries the left gear back")
	# 关平入队时即因满编在预备：离队再收仍应回到预备而非作战槽。
	c.roster.leave([9])
	c.roster.join(9)
	check(f.s.order.size() == 7 and 9 in f.s.reserve, "rejoin of a full party goes to reserve")
	check(
		(
			f.army.who(13) == "伊籍"
			and f.army.who(87) == "法正"
			and f.army.who(75) == "孟达"
			and f.army.who(82) == "吴兰"
		),
		"new recruits resolve to Yi Ji / Fa Zheng / Meng Da / Wu Lan"
	)
	mark("F dynamic done")
	print("JOINS ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)


var tracer


func mark(label: String):
	tracer.store_line(label)
	tracer.flush()
