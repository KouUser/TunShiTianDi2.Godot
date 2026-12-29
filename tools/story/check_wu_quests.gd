extends "res://tools/support/wu_journey.gd"
## 三道闸、寻人、夺马截粮和借回风，检查军需、支援部队和地方商人。


func run():
	ready_game()
	start_east()
	prepare_boat()
	from_port("成都")
	enter(55, 161, "4E")
	enter(25, 37, "S45-12")
	check("黑龙枪" in visit(218), "成都铁匠")
	leave()
	leave()
	embark()
	from_port("涪水")
	enter(119, 161, "4B")
	enter(17, 20, "14")
	check("落日" in visit(218), "涪水口诀")
	leave()
	leave()
	go(137, 125)
	press()
	drain()
	check(code() == "54", "重返景帝陵")
	if errors:
		finish()
		return
	reload_here()
	step(Vector2.RIGHT)
	step(Vector2.LEFT)
	check(code() == "00" and cell() == Vector2i(137, 125), "景帝陵回程")
	enter(102, 121, "57")
	visit(373)
	select("东闸")
	select("西闸")
	drain()
	check(not wu.progress.has("shipment"), "错序未开闸")
	visit(373)
	select("西闸")
	select("东闸")
	check("中闸" in drain() and wu.progress.has("shipment"), "西东中")
	reload_here()
	check("图纸" in inspect(28, 19), "石壁取图")
	leave()
	embark()
	pilot("汉中驿")
	enter(119, 82, "4C")
	enter(6, 8, "94")
	verify_spear()
	check("黑龙枪" in visit(353) and wu.progress.has("spear") and ui.campaign.roster.carries(64), "汉中领枪")
	check("找到" not in visit(353), "领取后不再发枪")
	reload_here()
	leave()
	visit(wu.voyage.COURIER)
	pilot("襄阳", false)
	step(host.facing[0])
	enter(203, 168, "39")
	check("燕子" in visit(225), "襄阳孩子")
	leave()
	embark()
	from_port("江夏")
	enter(252, 167, "23")
	check("新野" in visit(145), "江夏织户")
	leave()
	enter(233, 140, "3C")
	enter(37, 9, "14")
	check("燕子" in visit(wu.quests.MOTHER), "新野找人")
	leave()
	leave()
	embark()
	from_port("襄阳")
	enter(203, 168, "39")
	check("燕子" in visit(wu.quests.MOTHER), "绣娘到襄阳")
	_check_gift(225, "reunion", "娘回来了")
	check(wu.progress.has("reunion"), "母子团聚")
	reload_here()
	check("织布" in visit(225), "团聚后再见小童")
	leave()
	embark()
	intercept()
	finish()


func verify_spear():
	var army = field.army
	var original: Dictionary = field.s.duplicate(true)
	for case in ["辎重", "保管所", "随身", "穿戴", "待机", "暂离", "主线宝箱"]:
		var s: Dictionary = field.s
		match case:
			"辎重":
				army.stash(64)
			"保管所":
				s.store.append([64, 1, false])
			"随身":
				army.bag(11).append([64, 1, false])
			"穿戴":
				army.loadout(11)[0] = [64, 1, true]
			"待机":
				army.bag(3).append([64, 1, false])
			"暂离":
				s.flags.left_gear = {"31": [[64, 1, true]]}
			"主线宝箱":
				s.found["487,713"] = true
		var owned := [s.members, s.store, s.armory, s.found, s.flags.get("left_gear", {})].duplicate(true)
		check("图纸收到了" in visit(353) and wu.progress.has("spear"), case + "交图结案")
		check(
			[s.members, s.store, s.armory, s.found, s.flags.get("left_gear", {})] == owned, case + "不重复送枪"
		)
		army.state = original.duplicate(true)


func _check_gift(id: int, key: String, normal: String):
	var item: int = wu.quests.GIFTS[key]
	var title: String = field.army.item(item).name
	var due: bool = wu.quests.can_claim(key)
	var s = field.s
	var before := [s.members, s.armory, s.store, s.found].duplicate(true)
	var line := visit(id)
	if due:
		check(title in line and ui.campaign.roster.carries(item) and s.found.has("wu_" + key), title + "补领")
	else:
		check(
			normal in line and title not in line and before == [s.members, s.armory, s.store, s.found],
			title + "已有时不发"
		)
	reload_here()
	check(title not in visit(id) and not wu.quests.can_claim(key), title + "读档后不再送")


func intercept():
	from_port("陈仓")
	enter(213, 106, "8F")
	check("丁奉" in visit(435), "假渡书")
	enter(5, 5, "6D")
	visit(354)
	encounter("CC")
	if errors:
		return
	reload_here()
	leave()
	leave()
	embark()
	pilot("天水驿")
	enter(193, 123, "8E")
	enter(25, 22, "R47-4")
	_check_gift(375, "horse", "驿马回来了")
	check(wu.quests.hint("8E").is_empty(), "不再提示领马")
	leave()
	visit(wu.voyage.COURIER)
	pilot("武陵", false)
	step(host.facing[0])
	enter(268, 287, "9B")
	check("粮船" in visit(488), "锦帆")
	visit(354)
	encounter("WL")
	if errors:
		return
	leave()
	enter(217, 288, "45")
	enter(23, 22, "R47-10")
	_check_gift(218, "bow", "粮船靠岸")
	check(wu.quests.hint("45").is_empty(), "不再提示领弓")
	leave()
	leave()
	embark()
	from_port("邪马台")
	enter(58, 325, "28")
	check("回风" in visit(165), "问潮汐")
	visit(39)
	check(page() == "offers" and 81 in field.current.extra.goods, "邪马台商人")
	press(KEY_X)
	drain()
	leave()
	check(host.island_view, "出村仍在邪马台")
	enter(73, 298, "36")

	go(144, 13)
	check(host.island_view and cell() == Vector2i(76, 298), "圣山东口")
	check("回风" in visit(9) and wu.progress.has("wind"), "山顶拜见女王")
	reload_here()
	go(76, 298)
	go(17, 15)
	embark()
	pilot("柴桑")
	step(Vector2.DOWN)
	if begin_fight("04"):
		check(field.fight.initiative_bonus, "趁风起帆")
		finish_fight("04")
	go(304, 217, false, true)
	step(Vector2.DOWN)
	go(311, 228)
	if begin_fight("05"):
		check(not deployed("gan"), "甘宁不能回援")
		finish_fight("05")
	embark()
	from_port("南郡")
	enter(247, 247, "42")
	visit(269)
	if begin_fight("02"):
		check(
			not deployed("ding") and not host.people.active.any(func(a): return a.data.name == "丁奉"),
			"丁奉不能回援"
		)
		finish_fight("02")
	check("平安" in visit(270), "先破柴桑的南郡对白")
	reload_here()
