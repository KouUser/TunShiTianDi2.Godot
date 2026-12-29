extends "res://tools/support/wu_journey.gd"
## 从大殿调将、菜单存档到原武器店买入。旧档和东征中途记录互不串用。


func swap_member(id: int, joining: bool):
	visit(42)
	select("编入队伍" if joining else "离开队伍")
	if page() != "members":
		check(false, "编成 " + str(id))
		return
	var idx: int = field.current.extra.ids.find(id)
	if idx < 0:
		check(false, "没有 " + str(id))
		return
	field.current.pos = idx
	press()
	drain()
	check((id in field.s.order) == joining, "transfer")
	if id in [2, 3, 4]:
		check((host.people.by_slot(474 + id) == null) == joining, "守军 " + str(id))
	if not errors:
		reload_here()


func run():
	ready_game()
	start_east()
	var outgoing = 0
	for id in field.s.order:
		if not Army.Deployment.locked(field.s, id):
			outgoing = id
			break
	swap_member(outgoing, false)
	if not errors:
		swap_member(2, true)
	if not errors:
		swap_member(2, false)
	if not errors:
		swap_member(outgoing, true)
	press(KEY_X)
	select("保存")
	field.current.pos = 9
	press()
	field.close()
	check(records.exists(10), "save")
	check(records.restore(1) and not wu.active, "before")
	check(records.restore(10) and wu.active, "after")
	if not errors:
		shop_test()
	finish()


func shop_test():
	leave()
	enter(13, 30, "V08-12-41")
	visit(43)
	if page() != "offers" or errors:
		check(false, "武器店")
		return
	var warrior = field.s.order[0]
	var item = field.current.extra.goods.find(75)
	var before = field.s.gold
	var former = field.army.gear(warrior)[3]
	field.current.pos = item
	press()
	check(page() == "members", "选将")
	press()
	check(page() == "confirm" and field.current.pos == 0, "默认装备")
	press()
	check(
		(
			field.s.gold == before - field.army.item(75).price
			and (not former or field.army.bag_index(warrior, former) >= 0)
		),
		"实扣金，旧盾随身"
	)
	check(field.army.gear(warrior)[3] == 75 and field.s.gold < before, "买雷神盾")
	field.close()
	reload_here()
	leave()
	enter(27, 30, "S41-10")
	visit(39)
	check(page() == "offers" and 88 in field.current.extra.goods, "洛阳药铺")
	field.close()
	leave()
	visit(353)
	pilot("宛城", false)
	step(host.facing[0])
	enter(253, 86, "17")
	for row in [
		[5, 5, "R53-16", 43], [9, 18, "R53-14", 39], [19, 18, "R53-10", 42], [19, 22, "R53-12", 36]
	]:
		enter(row[0], row[1], row[2])
		visit(row[3])
		check(page() == {43: "offers", 39: "offers", 42: "shop", 36: "inn"}[row[3]], "宛城旧铺复业")
		if page() == "inn":
			field.inn.line = 0
		field.close()
		leave()
	leave()
	embark()
	from_port("青州")
	enter(353, 35, "18")
	visit(39)
	check(page() == "offers" and 81 in field.current.extra.goods, "青州白马")
	field.close()
