extends "res://tools/check_system.gd"
## 独立测试目录，走真实仓库入口、开箱、读档、装备菜单与行军。


func warehouse(city: String, x: int, site: String, k: int):
	app.open_map(app.by_code[city])
	app.place_test(x, 6)
	app.route_step(Vector2.UP, "6D")
	check(app.warehouse_site() == site, "warehouse " + site)
	app.place_test(10, 8)
	check(app.grid.get_pixel(10, 8).r8 == 0, "closed " + site)
	key(KEY_Z)
	finish_text()
	check(app.grid.get_pixel(10, 8).r8 == 1 and ui.campaign.roster.carries(k), "reward " + site)
	check(field.records.write(11) and field.records.restore(11), "save " + site)
	check(app.warehouse_site() == site and app.grid.get_pixel(10, 8).r8 == 1, "reload " + site)
	key(KEY_Z)
	finish_text()
	check(ui.words.text.contains("什么也没有发现"), "no duplicate " + site)


func check_pace(label: String):
	app.place_test(18, 22)
	var start: Vector2 = app.pos
	check(app.step_seconds() == 8. / 60., label + " step duration")
	for tick in range(1, 9):
		app.walk(Vector2.RIGHT if tick == 1 else Vector2.ZERO, 1. / 60., 1)
		check(app.pos == start + Vector2.RIGHT * (tick * 2), label + " tick " + str(tick))
	check(app.pos == app.dest and app.gait == 0x80, label + " complete step and gait")


func stock_index(k: int) -> int:
	var at: int = field.s.armory.find_custom(func(row): return row[0] == k)
	check(at >= 0, "in stock " + str(k))
	return party.loadout(2).size() + at if at >= 0 else -1


func check_equipment_format():
	var records = field.records
	var data: Dictionary = records.snapshot().duplicate(true)
	var s: Dictionary = data.state
	var stock: Array = field.s.armory.duplicate(true)
	var worn: Array = party.loadout(2).duplicate(true)
	check(records.valid(data), "party with two explicit slots is valid")
	s.members["2"].wear = [[78, 1, true], [79, 1, true]]
	check(
		not records.valid(data) and not records.store_file(records.path(9), data),
		"reject missing treasure slot"
	)
	check(
		not records.restore(9) and field.s.armory == stock and party.loadout(2) == worn,
		"rejection does not alter gear"
	)
	check(
		records.write(9) and records.restore(9) and stock == field.s.armory and party.loadout(2) == worn,
		"no gear granted on restore"
	)
	check(not records.valid_wear([[78, 1, true, 4], [83, 1, true, 4]], 2), "reject two items in one slot")
	check(not records.valid_wear([[81, 2, true, 5]], 2), "reject a stack in a slot")
	check(
		not records.valid_wear([[78, 1, true, 4], [83, 1, true, 5], [82, 1, true]], 2),
		"reject extra treasure"
	)
	check(not records.valid_wear([[78, 1, true, 6]], 2), "reject third slot")
	check(not records.valid_wear([[78, 1, true, 5], [78, 1, true, 4]], 2), "reject duplicate treasure")
	check(not records.valid_wear([[36, 1, true, 4]], 2), "reject armor as treasure")
	var book: Dictionary = records.shared.data.duplicate(true)
	book.ally_book["2"].wear = [[79, 1, true]]
	check(
		not records.shared.valid(book, records) and field.s.armory == stock,
		"reject incomplete collection without side effects"
	)


func check_slots(base: Dictionary):
	field.open_commands()
	choose(0)
	choose(1)
	await snap("mounts")
	field.close()
	field.open_commands()
	choose(2)
	choose(1)
	choose(6)
	choose(0)
	field.close()
	check(
		party.gear(2).slice(4) == [0, 79] and party.stats(2).speed == base.speed + 15,
		"unload first keeps second"
	)
	check(field.records.write(10) and field.records.restore(10), "empty first slot reload")
	check(party.gear(2).slice(4) == [0, 79], "no compaction")
	check_pace("Dilu equipped")
	ui.campaign.roster.leave([2])
	ui.campaign.roster.join(2)
	check(party.gear(2).slice(4) == [0, 79], "rejoin retains slot two")
	party.equip(2, stock_index(82), 4)
	check(party.stats(2).speed == base.speed + 35, "Dilu plus boots")
	party.equip(2, stock_index(81), 5)
	check(party.stats(2).speed == base.speed + 30, "White Horse plus boots")
	party.equip(2, stock_index(80), 5)
	check(party.stats(2).speed == base.speed + 40, "Red Hare plus boots")
	check(not party.gear(2).has(81) and field.s.armory.has([81, 1, false]), "old treasure back in stock")
	party.equip(2, stock_index(78), 4)
	field.open_commands()
	choose(0)
	choose(field.s.order.find(2))
	await snap("detail")
	field.close()
	field.service({"lines": [0x4e]})
	field.pages[0].extra.goods = party.db.shops[11]
	field.market_tab(1)
	field.market_tab(0)
	field.current.pos = field.current.extra.goods.find(81)
	field.queue_redraw()
	await snap("shop")
	field.close()
	field.records.shared.capture(field.records)
	var collection: Array = field.records.shared.collection(field.records, false)
	var hero: int = collection.find_custom(func(u): return u.get("id") == 2)
	check(
		hero >= 0 and collection[hero].gear == party.gear(2) and collection[hero].speed == base.speed + 20,
		"shared collection has both slots"
	)
	party.equip_set(2, false)
	check(party.loadout(2).is_empty(), "remove all")
	party.equip(2, stock_index(80), 5)
	check(party.gear(2).slice(4) == [0, 80], "start in slot two")
	party.stash(81)
	party.equip(2, stock_index(81), 4)
	party.equip(2, stock_index(81), 5)
	check(
		party.gear(2).slice(4) == [81, 80] and field.s.armory.has([81, 1, false]),
		"stack spends one, duplicate refused"
	)
	check(party.stats(2).speed == base.speed + 20, "faster horse in slot two")
	party.equip_set(2, true)
	check(party.gear(2).slice(4) == [83, 78], "auto re-equips two")


func check_best_cursor():
	app.open_map(app.by_code["02"])
	app.place_test(18, 22)
	field.open_commands()
	choose(2)
	choose(0)
	# 先从“全部卸下”上下移动，确保最强装备不会记住上一次的右栏。
	key(KEY_RIGHT)
	key(KEY_DOWN)
	key(KEY_UP)
	key(KEY_LEFT)
	check(field.current.id == "equip" and field.current.pos == 0, "choose best equipment")
	key(KEY_Z)
	check(field.current.pos == 2 and field.current.rows[2] == "武器", "best returns to weapon")
	check(field.current.extra.id == 1 and party.worn(1, 0) != 0, "equipped current general")
	var first: Array = party.gear(1).duplicate()
	key(KEY_RIGHT)
	check(field.current.extra.id == 2 and field.current.pos == 2, "switch right on weapon")
	key(KEY_UP)
	ui.touch_key(KEY_ENTER, false)
	check(field.current.pos == 2 and party.worn(2, 0) != 0, "virtual confirm returns to weapon")
	check(party.gear(1) == first, "equipping the second general leaves the first unchanged")
	ui.touch_key(KEY_LEFT, false)
	check(field.current.extra.id == 1 and field.current.pos == 2, "switch left on weapon")
	key(KEY_UP)
	check(field.current.pos == 0, "up returns to best action")
	key(KEY_RIGHT)
	key(KEY_Z)
	check(field.current.pos == 1 and not party.worn(1, 0), "remove all stays on its own action")
	field.close()


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/gear/"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	check_best_cursor()
	party.reset()
	field.update_walk()
	field.encounters = false
	warehouse("90", 25, "6D", 0x23)
	warehouse("90", 19, "6C", 0x4e)
	warehouse("8F", 5, "22", 0x7f)
	check(field.s.found.size() == 3, "three distinct open flags")
	for row in [["90", 19, "6C"], ["90", 25, "6D"], ["8F", 5, "22"]]:
		app.open_map(app.by_code[row[0]])
		app.place_test(row[1], 6)
		app.route_step(Vector2.UP, "6D")
		check(app.warehouse_site() == row[2] and app.grid.get_pixel(10, 8).r8 == 1, "revisit " + row[2])
	field.s.found.erase("490,713@22")
	field.s.flags.pass_received = true
	check(
		field.records.write(12) and field.records.restore(12) and app.grid.get_pixel(10, 8).r8 == 1,
		"old pass already granted"
	)
	app.open_map(app.by_code["02"])
	check_pace("before grant")
	party.grant_red_hare()
	party.grant_red_hare()
	check(field.s.armory.has([80, 1, false]), "grant once")
	check_pace("in armory")
	for k in [81, 82, 83, party.DILU]:
		party.stash(k)
	var base: Dictionary = party.stats(2)
	field.open_commands()
	choose(2)
	choose(1)
	choose(0)
	var stats: Dictionary = party.stats(2)
	check(field.current.rows.slice(2) == ["武器", "护甲", "头盔", "盾牌", "宝物一", "宝物二"], "equipment layout")
	check(
		party.gear(2).slice(4) == [83, 78] and party.loadout(2).size() == 6, "auto equip only two treasures"
	)
	check(
		stats.iq == base.iq + 20 and stats.speed == base.speed and stats.ap == party.item(0x23).power + 20,
		"book and gloves only"
	)
	var before: Array = field.s.armory.duplicate(true)
	party.equip(2, stock_index(81))
	party.equip(2, stock_index(81), 3)
	party.equip(2, stock_index(81), 6)
	check(
		party.stats(2) == stats and before == field.s.armory, "invalid slots and full pair never take stock"
	)
	field.current.pos = 6
	field.info = ""
	field.queue_redraw()
	await snap("equipment")
	choose(6)
	check(
		(
			field.current.rows.size() == 5
			and field.current.rows[0] == "卸下 项羽护手"
			and not field.current.rows.has("卸下 孟德新书")
		),
		"slot one offers"
	)
	var pick: int = field.current.rows.find("赤兔马")
	check(pick >= 0, "replace from inventory")
	field.current.pos = pick
	field.queue_redraw()
	await snap("list")
	choose(pick)
	check(party.gear(2).slice(4) == [80, 78] and field.s.armory.has([83, 1, false]), "replace only slot one")
	check(party.stats(2).iq == base.iq + 20 and party.stats(2).speed == base.speed + 20, "horse and book")
	choose(7)
	choose(field.current.rows.find("的卢马"))
	check(
		party.gear(2).slice(4) == [80, 79] and party.stats(2).speed == base.speed + 20,
		"two horses use fastest"
	)
	field.close()
	check(field.records.write(10) and field.records.restore(10), "two mounts save")
	check(party.riding_red_hare() and party.gear(2).slice(4) == [80, 79], "two mounts reload")
	check_pace("equipped after reload")
	await check_slots(base)
	check_equipment_format()
	party.equip_set(2, false)
	check_pace("unequipped")
	field.s.flags.erase("red_hare_received")
	party.grant_red_hare()
	check(field.s.armory.has([80, 1, false]), "existing Red Hare not granted twice")
	check(
		(
			field.paint.item_hint(81).contains("+10")
			and field.paint.item_hint(party.DILU).contains("+15")
			and field.paint.item_hint(80).contains("+20")
		),
		"mount hints"
	)
	ui.talking = -1
	ui.open_pages(ui.campaign.text_for("1d6"))
	ui.reveal()
	check(ui.portrait.accessibility_name == "诸葛亮" and ui.portrait.visible, "Zhuge Liang speaker")
	await snap("speaker")
	print("GEAR checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
