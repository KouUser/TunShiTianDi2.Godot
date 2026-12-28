extends "res://tools/check_system.gd"
## 用实际结算、翻页和退场验证升级明细。--shots 另存每页画面。
const Results = preload("res://tools/support/result_pages.gd")


func setup_win(level: int, multiple: int, officers := []):
	party.reset()
	party.state.level = level
	party.state.xp = party.db.xp[level - 1]
	for id in officers:
		ui.campaign.roster.join(id)
	party.rest()
	party.rng.seed = 0x888
	field.xp_mult = multiple
	field.update_walk()
	field.begin_combat(0)
	for foe in field.fight.sides[1]:
		field.fight.set_hp(foe, 0)
	field.fight.ended = "win"


func read_pages(label: String):
	var before: Dictionary = party.state.duplicate(true)
	var rng: int = party.rng.state
	var rows: PackedStringArray = field.fight.result.split("　", false)
	field.fight.finish()
	check(before == party.state and rng == party.rng.state, label + " no repeated prize")
	var i := 0
	var page := 0
	var previous_cue
	while i < rows.size():
		if field.current.get("id") != "result":
			check(false, label + " missing result page")
			return
		var expected: String = rows[i]
		var code: int = field.fight.result_codes[i] if i < field.fight.result_codes.size() else -1
		check(
			field.current.title == expected and field.current.extra.code == code, label + " page " + str(page)
		)
		if code == 0x2a:
			check(expected == "刘备军的水平增长了", "original level line")
			var cue = app.bgm.get_stream_playback()
			check(
				app.bgm.current_track == app.bgm.LEVEL_UP and not is_same(previous_cue, cue), "new level cue"
			)
			previous_cue = cue
		elif previous_cue:
			check(app.bgm.current_track == app.bgm.LEVEL_UP, "no map song on detail")
			if app.bgm.playing:
				check(is_same(previous_cue, app.bgm.get_stream_playback()), "no restart on detail")
		var voice: int = app.sfx._turn
		if field.visible_letters() >= 0:
			key(KEY_Z)
			check(field.visible_letters() < 0 and field.current.title == expected, label + " reveal")
			check(app.sfx._turn == voice, "reveal never doubles the page cue")
		var repeat := InputEventKey.new()
		repeat.keycode = KEY_Z
		repeat.pressed = true
		repeat.echo = true
		app._input(repeat)
		check(
			app.sfx._turn == voice and field.current.title == expected, "held key cannot turn a result page"
		)
		await snap(label + "-" + str(page))
		check(before == party.state and rng == party.rng.state, label + " read only")
		match page % 4:
			0:
				key(KEY_Z)
			1:
				var tap_point := InputEventScreenTouch.new()
				tap_point.position = Vector2(root.size) * .5
				for down in [true, false]:
					tap_point.pressed = down
					app._input(tap_point)
				check(app.sfx._turn == voice and field.current.title == expected, "tap leaves results open")
				ui.touch_key(KEY_ENTER, false)
			2:
				key(KEY_SPACE)
			3:
				ui.touch_key(KEY_Z, false)
		check(app.sfx._turn == (voice + 1) % app.sfx.VOICES, "one confirmation per result press")
		check(
			app.sfx.players[voice].stream == app.sfx.clip(app.sfx.CONFIRM),
			"original result confirmation clip"
		)
		i += 1
		page += 1
	check(not field.combat, label + " closed after last page")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	var b = field.fight
	field.fast_text = false
	# 中文卡 $D297。相同战位，剩余士兵数和上限分别检查。
	setup_win(1, 1)
	b.set_hp(b.sides[0][0], 111)
	var prize: Array = b.rewards()
	var start_tp: int = party.state.tp
	field.show_result()
	print("Level 2 ", b.result)
	var pages := PackedStringArray(
		[
			"刘备军在和纪灵\n的战斗中取胜",
			"得到了\n经验点  %d\n金      %d" % prize,
			"刘备军的水平增长了",
			"刘备的士兵数\n变成了310",
			"关羽的士兵数\n变成了220",
			"张飞的士兵数\n变成了232",
			"刘备学会了\n赤心计",
			"关羽学会了\n赤心计",
			"谋略点%d" % party.state.tp,
		]
	)
	check(
		b.result_codes == PackedInt32Array([0x3b, 0x3d, 0x2a, 0x2b, 0x2b, 0x2b, 0xa0, 0xa0, 0x7d]),
		"ROM text calls"
	)
	check(b.result.split("　", false).slice(0, 9) == pages, "original Chinese pages")
	check(party.state.tp > start_tp and not party.state.advisor, "raw TP without advisor")
	check(party.member(1).hp == 111 and b.sides[0][0].hp == 111, "leveling never heals")
	check(b.sides[0][0].max_hp == 310, "new maximum")
	await read_pages("level")
	field.fast_text = true
	app.sfx.stereo = true
	setup_win(4, 8, [8])
	party.state.advisor = 8
	party.state.spent = 2
	party.state.xp = party.db.xp[5] - 100
	party.state.tp = 251
	var hp: int = party.member(1).hp
	b.set_hp(b.sides[0][2], 0)
	field.show_result()
	print("Multi ", b.result)
	check(party.state.level == 6 and b.result.count("刘备军的水平增长了") == 2, "successive levels")
	check(b.result.contains("刘备的士兵数\n变成了490") and b.result.contains("刘备的士兵数\n变成了550"), "each maximum")
	check(party.member(1).hp == hp, "no healing between levels")
	check(b.result.count("谋略点255") == 1 and b.result_codes.count(0x7d) == 1, "cap displayed once")
	check(party.state.tp == 255 and party.state.spent == 2, "TP pool not advisor capacity")
	check(b.result.contains("张飞的士兵数\n变成了440") and party.member(3).hp == 0, "fallen officer remains fallen")
	for title in ["刘备", "关羽", "诸葛亮"]:
		for tactic in ["嘲骂计", "鹤翼阵"]:
			check(b.result.count(title + "学会了\n" + tactic) == 1, "individual " + title + " " + tactic)
	await read_pages("multi")
	setup_win(1, 2, [8, 16, 18, 7, 6])
	party.state.tp = 255
	field.show_result()
	check(b.result_codes.count(0x2b) == 7 and not b.result.contains("谋略点"), "all seven, TP already capped")
	for id in party.state.order:
		if 16 in party.skills(id):
			check(b.result.contains(party.who(id) + "学会了\n赤心计"), "learned by " + party.who(id))
	for id in party.state.reserve:
		check(not b.result.contains(party.who(id)), "no reserve rewards")
	await read_pages("roster")
	for spec in [[1, 0], [99, 8]]:
		setup_win(spec[0], spec[1])
		field.show_result()
		check(b.result_codes == PackedInt32Array([0x3b, 0x3d]), "no level gain")
		Results.read_all(field, key, check)
	print("LEVEL REPORT ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
