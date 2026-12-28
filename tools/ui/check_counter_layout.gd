extends "res://tools/check_system.gd"
## 在各处柜台实际交谈和操作，便于横向核对真实画面。
const ROOMS := {37: "S41-4", 38: "S41-4", 42: "S41-2", 41: "P41-20", 36: "S41-6", 39: "S41-10", 43: "S41-12"}


func check_words(plain: String, label: String):
	check(ui.box.visible and ui.words.text == field.chinese.display(plain), label + " " + ui.words.text)


func hold_confirm(pressed: bool):
	var ev := InputEventKey.new()
	ev.keycode = KEY_Z
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func save_checks():
	var records = field.records
	party.state.xp = 7
	choose(0)
	check(ui.mode == ui.Mode.TALK and ui.page == 0 and ui.pages.size() == 2, "two office pages before slots")
	check_words("再得13经验就能升级。", "FC $72 first page")
	key(KEY_X)
	check(ui.mode == ui.Mode.TALK and ui.page == 0 and ui.words.visible_characters == 0, "B cannot skip XP")
	key(KEY_Z)
	check(ui.page == 0 and ui.box.arrow.visible and not records.exists(1), "A reveals first page only")
	await snap("37_experience")
	key(KEY_Z)
	check_words("要把这次的战果\n记入史书吗？", "FC $72 second page")
	key(KEY_X)
	check(ui.page == 1 and ui.mode == ui.Mode.TALK, "B cannot skip question text")
	key(KEY_Z)
	check(
		(
			ui.mode == ui.Mode.COMMAND
			and field.current.id == "confirm"
			and field.current.rows == ["是", "否"]
			and field.current.pos == 0
		),
		"choices after second page"
	)
	check(not ui.box.arrow.visible and not records.exists(1), "no premature save")
	await snap("37_confirm")
	key(KEY_X)
	check(
		field.current.id == "shop" and ui.box.visible and not records.exists(1),
		"B returns to clerk after reveal"
	)
	check_words(field.current.extra.greeting, "original greeting restored")
	party.state.level = 5
	party.state.xp = 200
	field.xp_mult = 8
	choose(0)
	check_words("再得80经验就能升级。", "current XP independent of bonus")
	hold_confirm(true)
	for tick in 180:
		ui.advance(1. / 60.)
	hold_confirm(false)
	check(
		ui.mode == ui.Mode.COMMAND and field.current.id == "confirm" and not records.exists(1),
		"held A stops on the yes/no menu"
	)
	choose(1)
	check(field.current.id == "shop" and not records.exists(1), "no returns to clerk")
	field.fast_text = true
	choose(0)
	key(KEY_Z)
	check(field.current.id == "confirm" and ui.box.visible, "fast text still waits for the decision")
	choose(0)
	check(
		field.current.id == "slots" and not ui.box.visible and not records.exists(1),
		"yes only opens slot list"
	)
	await snap("37_save")
	choose(0)
	check(
		records.read(1).get("state", {}).get("xp") == 200 and not ui.box.visible, "office write " + field.info
	)
	var first: Array = field.slot_revision(1)
	choose(0)
	check(field.current.rows == ["取消", "确定"] and field.current.pos == 0, "overwrite defaults to cancel")
	key(KEY_Z)
	check(field.slot_revision(1) == first, "cancel preserves data")
	key(KEY_X)
	check(field.current.id == "shop" and ui.box.visible, "slots to clerk")
	choose(1)
	check(field.current.id == "slots" and not ui.box.visible, "load skips XP")
	choose(0)
	check(field.current.title.contains("读取") and not ui.box.visible, "load unchanged")
	key(KEY_X)
	key(KEY_X)
	for level in range(1, 99):
		party.state.level = level
		var from_xp: int = party.db.xp[level - 1]
		var target: int = party.db.xp[level]
		for total in [from_xp, (from_xp + target) / 2, target - 1]:
			party.state.xp = total
			choose(0)
			check(
				ui.pages.size() == 2 and ui.pages[0].replace("\n", "") == "再得%d经验就能升级。" % (target - total),
				"XP at level %d / %d" % [level, total]
			)
			if level == 98 and total == from_xp:
				check(ui.pages[0] == "再得170000经验\n就能升级。", "no orphan punctuation")
				await snap("37_high_level")
			key(KEY_Z)
			choose(1)
	party.state.level = 99
	party.state.xp = party.db.xp[98]
	choose(0)
	check_words("已经达到最高等级。", "level cap")
	await snap("37_max")
	key(KEY_Z)
	choose(1)
	key(KEY_X)
	field.open_commands()
	choose(5)
	check(
		field.current.id == "slots" and not field.at_counter() and not ui.box.visible, "march saves directly"
	)
	choose(1)
	check(
		field.current.id == "slots" and records.read(2).get("state", {}).get("level") == 99,
		"march empty slot has no question"
	)
	choose(0)
	check(
		field.current.title == "覆盖第 01 份记录？" and field.current.pos == 0 and not ui.box.visible,
		"march overwrite unchanged"
	)
	choose(1)
	check(records.read(1).get("state", {}).get("level") == 99, "march explicit overwrite")
	check(records.erase(1) and records.erase(2), "remove isolated saves")


func storage_checks():
	choose(0)
	await snap("38_team")
	ui.touch_key(KEY_Z, false)
	check(field.current.id == "deposit", "select depositor")
	await snap("38_deposit")
	key(KEY_X)
	key(KEY_X)
	check(field.current.pos == 0 and ui.box.visible, "deposit back to greeting")
	choose(1)
	await snap("38_vault")
	ui.touch_key(KEY_RIGHT, false)
	check(field.current.pos == 8, "vault second page")
	await snap("38_last")
	ui.touch_key(KEY_LEFT, false)
	choose(0)
	await snap("38_receive")
	choose(0)
	check(field.current.id == "shop" and party.state.store[0][1] == 1, "withdraw one")
	check_words(field.info, "withdraw reply")
	await snap("38_reply")
	key(KEY_UP)
	check_words(field.current.extra.greeting, "resume greeting")
	choose(0)
	choose(0)
	var item_index: int = party.bag(1).find_custom(func(entry): return entry[0] == 84)
	check(item_index >= 0, "withdrawn medicine is in Liu Bei's pack")
	choose(maxi(0, item_index))
	check(field.current.id == "members" and party.state.store[0][1] == 2, "deposit one")
	key(KEY_X)
	party.state.store.clear()
	choose(1)
	check_words("您还没有寄存任何物品。", "empty vault keeps same menu")
	choose(0)
	choose(2)
	check(field.current.id == "members" and field.info == "张飞将军好像没带道具。", "empty pack stays on member list")
	key(KEY_X)
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD and not ui.box.visible, "leave vault")


func office_checks():
	choose(0)
	await snap("42_officers")
	ui.touch_key(KEY_RIGHT, false)
	check(field.current.id == "members" and field.current.pos == 8, "second officer page")
	await snap("42_next")
	ui.touch_key(KEY_Z, false)
	check(field.current.id == "officer" and field.current.pos == 8, "detail on second page")
	key(KEY_X)
	check(field.current.id == "members" and field.current.pos == 8, "keep officer on return")
	key(KEY_X)
	check(ui.mode == ui.Mode.TALK and ui.box.visible, "office goodbye")
	finish_text()
	check(ui.mode == ui.Mode.FIELD, "office exit")
	var old_order: Array = party.state.order.duplicate()
	var recruit: int = party.state.reserve.filter(func(id): return not party.Deployment.locked(party.state, id))[0]
	for option in [1, 2]:
		check(app.people.approach(app, 42), "return to roster clerk")
		ui.talk()
		choose(option)
		check(field.current.get("id") == "members" and not ui.box.visible, "roster list " + str(option))
		var index: int = field.current.extra.ids.find(recruit)
		check(index >= 0, "member available")
		field.current.pos = index
		field.queue_redraw()
		await snap("42_join" if option == 1 else "42_leave")
		ui.touch_key(KEY_Z, false)
		check(ui.mode == ui.Mode.TALK and ui.pages.size() == 2, "clerk confirms roster change")
		check(
			(
				(recruit in party.state.order) == (option == 1)
				and (recruit in party.state.reserve) == (option == 2)
			),
			"roster change " + str(option)
		)
		finish_text()
	check(party.state.order == old_order, "restored roster")


func temporary_offices():
	load_game()
	set_display()
	ui.xuzhou()
	party.reset()
	field.fast_text = true
	field.encounters = false
	for n in [121, 241]:
		var room: String = app.people.cast[n].codes[0]
		party.state.chapter = 3 if room == "1D" else 5
		party.state.flags.xinye_given = true
		party.state.flags[ui.campaign.Progress.stage_key(party.state.chapter)] = 0
		ui.change(ui.Mode.FIELD)
		app.open_map(app.by_code[room])
		check(app.people.approach(app, n), "approach provisional clerk " + room)
		ui.talk()
		check(
			ui.mode == ui.Mode.TALK and ui.pages.size() == 3 and ui.page == 0, "provisional preface " + room
		)
		key(KEY_Z)
		check(ui.mode == ui.Mode.TALK and ui.page == 1, "clerk explains construction " + room)
		key(KEY_Z)
		check(
			field.at_counter() and ui.box.visible,
			"provisional menu %s, mode %d, page %d, words %s" % [room, ui.mode, ui.page, ui.words.text]
		)
		if not field.at_counter():
			continue
		await snap(room + "_counter")
		choose(0)
		check(
			ui.mode == ui.Mode.TALK and ui.pages.size() == 2 and ui.pages[0].begins_with("再得"),
			"provisional XP " + room
		)
		key(KEY_Z)
		check(field.current.get("rows") == ["是", "否"], "provisional question " + room)
		choose(1)
		key(KEY_X)
		check(ui.mode == ui.Mode.FIELD, "provisional exit " + room)
	app.queue_free()
	await process_frame
	await process_frame


func set_display():
	field.pixel = "--smooth" not in OS.get_cmdline_user_args()
	if "--trad" in OS.get_cmdline_user_args():
		field.chinese.select("hant")
	ui.refresh_language()


func enter(n: int):
	load_game()
	field.records.folder += "_counter_" + str(n)
	field.prefs = field.records.folder + "/menu.cfg"
	set_display()
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.fast_text = n != 37
	field.encounters = false
	party.state.gold = 1666
	if n == 42:
		for id in [7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19]:
			ui.campaign.roster.join(id)
		party.state.reserve = party.state.order.slice(3) + party.state.reserve
		party.state.order = party.state.order.slice(0, 3)
	if n == 38:
		party.state.store = [
			[84, 2, false],
			[85, 1, false],
			[9, 1, false],
			[12, 1, false],
			[22, 1, false],
			[56, 1, false],
			[57, 1, false],
			[43, 1, false],
			[86, 1, false]
		]
	field.update_walk()
	app.open_map(app.by_code[ROOMS[n]])
	app.people.town = 2
	check(app.people.approach(app, n), "walk up to %d" % n)
	ui.refresh_touch()
	app.refresh()
	key(KEY_Z)
	if n == 37:
		check(ui.mode == ui.Mode.TALK and ui.words.visible_characters == 0, "office greeting prints first")
		key(KEY_X)
		check(ui.mode == ui.Mode.TALK and ui.words.visible_characters == 0, "B keeps greeting")
		ui.advance(2.)
	if ui.mode == ui.Mode.TALK:
		finish_text()
	if n in [36, 41]:
		ui.advance(3.)
	if n in [37, 38, 42]:
		check(
			ui.mode == ui.Mode.COMMAND and field.at_counter() and not ui.box.arrow.visible, "ready at %d" % n
		)
		check_words(app.people.text_for(n), "same dialogue %d" % n)
	await snap(str(n) + "_counter")
	if shots and field.at_counter():
		var page: Dictionary = field.current
		var tap := InputEventScreenTouch.new()
		tap.position = ui.box.get_global_transform() * ui.box.choice_bounds().get_center()
		for down in [true, false]:
			tap.pressed = down
			app._input(tap)
		check(is_same(field.current, page), "counter option requires confirmation key")
	match n:
		37:
			await save_checks()
		38:
			await storage_checks()
		42:
			await office_checks()
	app.queue_free()
	await process_frame
	await process_frame


func run():
	AudioServer.set_bus_mute(0, true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			shots = true
			out_folder = arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	for n in ROOMS:
		await enter(n)
	await temporary_offices()
	print("COUNTERS ", checks, " checks, ", failed, " failures")
	quit(int(failed != 0))
