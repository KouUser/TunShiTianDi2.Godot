extends "res://tools/check_wu_campaign.gd"
## 只看渡口、步行和读档。孟津直达夷陵，收复南郡后才由樊城驶往江夏。


func change_officer(id: int, joining: bool):
	field.open_commands()
	select("编成")
	select("调入部将" if joining else "调回营中")
	select(field.army.who(id))
	for i in 4:
		if ui.mode == ui.Mode.FIELD:
			break
		press(KEY_X)
	check(ui.mode == ui.Mode.FIELD and (id in field.s.order) == joining, "camp transfer")


func check_camp_lineup():
	var spent: int = field.s.spent
	var saved_hp: int = field.army.member(11).hp
	field.army.set_troops(11, 1)
	change_officer(11, false)
	check(field.army.loadout(11).is_empty() and field.army.bag(11).is_empty(), "return gear to camp")
	check(field.s.form == 3 and field.s.advisor == 8, "four at camp keep formation")
	change_officer(11, true)
	check(field.army.worn(11, 0) == WEAPONS[1] and field.army.worn(11, 1) == 42, "equip on deployment")
	check(field.army.bag(11).is_empty() and field.s.armory.has([88, 9, false]), "camp retains medicine")
	check(field.s.form == 3 and field.s.advisor == 8, "five at camp keep adviser")
	check(field.army.member(11).hp == 1, "camp transfer does not refill troops")
	field.army.set_troops(11, saved_hp)
	change_officer(8, false)
	change_officer(8, true)
	check(field.s.form == 3 and not field.s.advisor, "returning adviser needs appointment")
	field.open_commands()
	select("队列")
	select("军师")
	select(field.army.who(8))
	field.close()
	field.open_commands()
	select("队列")
	select("队列")
	for id in TEAM:
		select(field.army.who(id))
	press()
	check(field.s.order == TEAM and field.s.form == 3 and field.s.advisor == 8, "march order in Wu")
	check(field.s.spent == spent, "camp changes cost no TP")
	field.open_commands()
	select("编成")
	select("调回营中")
	press(KEY_DOWN)
	press(KEY_DOWN)
	press(KEY_RIGHT)
	check(field.current.pos == 2, "single page keeps selection on page turn")
	field.close()


func check_blocked_retreat():
	var at := cell()
	var location: int = host.index
	var spent: int = field.s.spent
	var history: Array = host.history.duplicate(true)
	field.open_commands()
	select("谋略")
	select("计 策")
	var index: int = field.current.extra.spells.find(51)
	check(index >= 0 and field.army.available() >= 8, "expedition adviser knows Suodi")
	if index >= 0:
		field.current.pos = index
		press()
		check(field.info == "此处无法施展缩地计", "blocked in Wu campaign")
		check(
			field.s.spent == spent and host.index == location and cell() == at and host.history == history,
			"no TP or travel consumed in Wu campaign"
		)
	for i in 5:
		if ui.mode == ui.Mode.FIELD:
			break
		press(KEY_X)
	check(ui.mode == ui.Mode.FIELD, "leave expedition camp")


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	attach(app)
	main = ui
	records = field.records
	folder = "user://wu_crossing_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	records.folder = folder
	main.wu.archive.enabled = true
	prepare_files(source())
	load_normal(15)
	drain()
	before = str(
		[JSON.stringify(main.field.s), app.index, app.pos, app.history, app.spots, main.field.army.rng.state]
	)
	depart()
	if not is_instance_valid(main.wu.session):
		check(false, "start expedition")
		await finish()
		return
	attach(main.wu.session)
	drain()
	check_camp_lineup()
	check_blocked_retreat()
	await from_luoyang()
	if not errors:
		drain()
		select("否")
		drain()
		check(ui.mode == ui.Mode.FIELD and wu.road.key == "yiling", "decline at the riverbank")
		# 在同一队伍的后段单独核对樊城航道，避免重打夷陵和南郡。
		wu.progress.won = 2
		wu.road.open("fan")
		march("fan", 97)
		await sailing("fan", Vector2i(245, 209))
		check(wu.road.key == "jiangxia" and wu.progress.stage == 3, "Fan to Jiangxia for the siege")
		check(wu.road.leg.goal == Vector2i(247, 202), "gate ahead")
		check(not field.combat and script_turns == 0, "port is not a battle")
	await finish()
