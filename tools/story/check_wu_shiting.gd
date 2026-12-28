extends "res://tools/check_wu_campaign.gd"
## 分别从旧档与东村出发，覆盖先查井、先发军令、错过支线和战后重访。
const OLD_SEEN := [
	"lu", "han", "zhou", "gan", "ding", "cheng", "meng", "su", "yu", "huang", "ci", "sun", "ji"
]


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	attach(app)
	main = ui
	records = field.records
	records.folder = "user://shiting_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	main.wu.archive.enabled = true
	var party := source()
	prepare_files(party)
	for index in 4:
		var slot := index + 3
		check(records.store_file(records.path(slot), party), "test slot")
		old_hashes[slot] = FileAccess.get_sha256(records.path(slot))
		await legacy_stage(index, slot)
		if errors:
			await finish()
			return
	for stage in [Stage.JIANGXIA, Stage.CHAISANG]:
		var slot: int = stage + 5
		check(records.store_file(records.path(slot), party), "old town slot")
		old_hashes[slot] = FileAccess.get_sha256(records.path(slot))
		await legacy_gate(stage, slot)
	await out_of_order()
	if not errors:
		await old_battlefields()
	await finish()


func write_v1(slot: int, data: Dictionary):
	var signature := Archive.fingerprint(records.read(slot))
	var body := JSON.stringify({"version": 1, "serial": 1, "source": signature, "data": data})
	var out := FileAccess.open(records.path(slot) + ".wu.a", FileAccess.WRITE)
	out.store_line(body.sha256_text())
	out.store_string(body)
	out.close()


func legacy_stage(i: int, slot: int):
	var data := {
		"stage": [5, 6, 6, 7][i],
		"won": [5, 5, 6, 6][i],
		"victory": [true, false, true, false][i],
		"road": "",
		"cell": [],
		"party": records.read(slot),
		"rain": i == 3,
		"clues": 3 if i == 3 else 0,
		"seen": OLD_SEEN.slice(0, [11, 11, 12, 13][i])
	}
	write_v1(slot, data)
	var original: String = records.path(slot) + ".wu.a"
	var hash_before := FileAccess.get_sha256(original)
	load_normal(slot)
	var stage: int = [Stage.CHAISANG, Stage.PALACE, Stage.PALACE, Stage.MARKET][i]
	check(not wu.progress.party.is_empty(), "read v1")
	check(wu.progress.stage == stage and wu.progress.won == [5, 7, 8, 8][i], "preserve battlefield")
	check(wu.progress.seen == data.seen and "fang" not in wu.progress.seen, "original roster only")
	check(wu.progress.intel == Stage.Intel.NONE and not wu.progress.oath, "no unearned order")
	check(FileAccess.get_sha256(original) == hash_before, "read does not update old file")
	drain()
	depart()
	attach(main.wu.session)
	check(
		wu.progress.stage == stage and ui.campaign.code == ["37", "3A", "3A", "37"][i], "load correct scene"
	)
	check(wu.progress.victory == data.victory and wu.progress.rain == data.rain, "rain and victory")
	check(wu.progress.clues == data.clues and not wu.archive.disk_error, "clues and checkpoint")
	check(FileAccess.get_sha256(original) == hash_before, "first save rotates to second file")
	match i:
		0:
			check(wu.town.needs_east(), "old Chaisang save unlocks village")
		1:
			check(wu.town.present(wu.chapter.points.back()), "court alive")
			cross_edge(Vector2i(7, 29), Vector2.DOWN)
			drain()
			check(not wu.town.needs_east(), "leave court and come right back")
			cross_edge(Vector2i(22, 9), Vector2.UP)
			drain()
			check(wu.progress.stage == Stage.PALACE, "court still open")
		2:
			check(not host.people.at_cell(wu.center(Vector2i(7, 7))), "court remains conquered")
		3:
			check(wu.progress.rain and wu.progress.clues == 3, "Yu Ji saved")
			press(KEY_X)
			select("图鉴")
			var pos: int = field.current.extra.roles.find("fang")
			check(pos >= 0 and field.current.rows[pos] == "？？？", "don't grant missing Zhou")
			press(KEY_X)
			press(KEY_X)
	print("V1 ", data.stage, " -> ", wu.progress.stage, " cleared=", data.victory, " rain=", wu.progress.rain)
	close_book()
	await process_frame


func legacy_gate(stage: int, slot: int):
	var old_cell := [23, 14, 0, -1] if stage == Stage.JIANGXIA else [22, 42, 0, -1]
	write_v1(
		slot,
		{
			"stage": stage,
			"won": stage - 1,
			"victory": false,
			"road": "",
			"cell": old_cell,
			"party": records.read(slot),
			"rain": false,
			"clues": 0,
			"seen": []
		}
	)
	resume_book(slot)
	var outside := cell()
	check(ui.campaign.code == "00" and wu.road.active and not wu.progress.victory, "old save outside city")
	check(wu.road.guarded(outside + Vector2i(host.facing[0])), "outside facing the defended gate")
	check(wu.road.can_resume(outside) and outside != wu.road.leg.goal, "valid dry approach to gate")
	press()
	drain()
	check(field.current.get("id") == "confirm", "old town save can challenge")
	select("否")
	drain()
	close_book()
	await process_frame
	resume_book(slot)
	check(cell() == outside and wu.road.guarded(cell() + Vector2i(host.facing[0])), "resumes at same gate")
	close_book()
	await process_frame


func out_of_order():
	resume_book(3)
	for intel in range(Stage.Intel.SENT + 1):
		wu.shiting.reset()
		wu.shiting.enter_village()
		drain()
		if intel >= Stage.Intel.TIP:
			visit(156)
			drain()
		if intel >= Stage.Intel.ORDER:
			read_orders()
		if intel >= Stage.Intel.SENT:
			visit(158)
			drain()
			select("是")
			drain()
		check(wu.progress.intel == intel and not wu.progress.oath, "before oath " + str(intel))
		close_book()
		await process_frame
		resume_book(3)
		check(not wu.progress.oath and wu.progress.intel == intel, "reload before meeting")
		visit(157)
		var last_line: String = wu.cast.village.depart[intel][1]
		check(last_line in "".join(ui.pages).replace("\n", ""), "oath follows branch " + str(intel))
		if intel == Stage.Intel.ORDER:
			press(KEY_X)
			check(ui.mode == ui.Mode.TALK, "B keeps the oath visible")
		drain()
		check(wu.progress.oath and wu.progress.intel == intel, "oath preserved after reading")
		cross_edge(Vector2i(47, 7), Vector2.RIGHT)
		drain()
		check(
			wu.road.key == "east_in" and ui.campaign.code == "26" and cell() == Vector2i(47, 7),
			"village edge never leads to camp"
		)
		visit(157)
		drain()
		check(field.current.get("id") == "confirm", "optional mission never gates the ambush")
		select("否")
		drain()
		check(
			("空车" in wu.encounter_text.prompt) == (intel == Stage.Intel.SENT), "initiative requires dispatch"
		)
		if intel == Stage.Intel.SENT:
			await approaches()
		if errors:
			return
		print("OATH confirmed at intel=", intel)
	close_book()
	await process_frame


func approaches():
	var origin := Vector2i(40, 7)
	var tested := 0
	for direction in STEPS:
		var next: Vector2i = origin + direction
		if not wu.road.can_resume(next):
			continue
		go(next)
		var villagers: int = host.people.active.size()
		wu.town.reveal_ambush()
		wu.town.reveal_ambush()
		verify_flanks()
		check(host.people.active.size() == villagers + 2, "no duplicate soldiers")
		check(host.people.at_cell(wu.center(origin)).data.name == "周鲂", "leader kept")
		tested += 1
		await snap("approach-%d" % tested)
		wu.shiting.populate()
	check(tested >= 2, "multiple approaches")
	print("SHITING legal ambush approaches=", tested)


func old_battlefields():
	for target in ["石亭", "夹石道", "柴桑宫殿"]:
		resume_book(6)
		visit(213)
		drain()
		visit(213)
		drain()
		select("是")
		check(field.current.id == "wu_route" and field.current.rows.size() == 8, "all old battlefields")
		press(KEY_RIGHT)
		check(field.current.pos == 7, "keyboard reaches the last battlefield")
		press(KEY_PAGEUP)
		check(field.current.pos == 0, "page up returns to the first battlefield")
		var right := InputEventJoypadButton.new()
		right.button_index = JOY_BUTTON_DPAD_RIGHT
		right.pressed = true
		host._input(right)
		right.pressed = false
		host._input(right)
		check(field.current.pos == 7, "controller uses the same page size")
		press(KEY_LEFT)
		ui.touch_key(KEY_RIGHT, false)
		check(field.current.pos == 7, "virtual right reaches the last battlefield")
		ui.touch_key(KEY_LEFT, false)
		check(field.current.pos == 0, "virtual left returns to the first battlefield")
		if not target in field.current.rows:
			check(false, "missing " + target + " in " + str(field.current.rows))
			return
		field.current.pos = field.current.rows.find(target)
		await snap("replay-%d" % field.current.pos)
		select(target)
		drain()
		match target:
			"石亭":
				check(
					wu.road.key == "dongcun" and not wu.progress.oath, "replay Zhou with no preselected path"
				)
				check(wu.progress.intel == Stage.Intel.NONE, "no stale orders")
			"夹石道":
				check(
					wu.progress.stage == Stage.JIASHI and not wu.progress.victory,
					"optional battle still playable"
				)
				for y in [5, 7, 9]:
					cross_edge(Vector2i(16, y), Vector2.LEFT)
					check(
						(
							ui.campaign.code == "26"
							and cell() == Vector2i(16, y)
							and wu.road.key == "east_guard"
						),
						"west exit locked while grain blocked"
					)
					drain()
			"柴桑宫殿":
				check(
					wu.progress.stage == Stage.CHAISANG and not wu.town.needs_east(),
					"direct replay via bridge"
				)
		check(wu.progress.rain and wu.progress.clues == 3, "side progress unchanged")
		print("REPLAY ", target, " ", ui.campaign.code)
		close_book()
		await process_frame
		if target != "柴桑宫殿":
			# 下一项仍从同一份首版旧市进度开始，不依赖前一项的战斗。
			var latest: Dictionary = main.wu.archive.progress
			latest.stage = Stage.MARKET
			latest.road = ""
			latest.cell = []
			latest.victory = false
			check(main.wu.archive.save(), "return to market fixture")
