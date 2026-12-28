extends SceneTree
## 核对徐州训练所的输入和站位。--shots 另存关键帧。
const START := Vector2(27, 5) * 16 + Vector2(8, 8)
const YARD := START + Vector2(-18, 2) * 16
const DIR := "res://build/fc2-run/services/training/"
var app
var ui
var field
var army
var t
var shots := false
var checks := 0
var failures := 0
var cues := []
var pages := []
var changes := []
var shot_times := {
	0: "01_offer",
	78: "02_invite",
	234: "03_walk",
	418: "04_yard",
	457: "05_fade",
	575: "06_shout",
	712: "06b_shout",
	851: "07_level",
	946: "08_army",
	1138: "09_learn",
	1334: "10_tp",
	3120: "11_light",
	3336: "12_return",
	3550: "13_thanks"
}


func _initialize():
	call_deferred("run")


func check(ok: bool, what: String):
	checks += 1
	if ok:
		return
	failures += 1
	if failures <= 20:
		printerr("FAIL ", what)


func key(k: Key):
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	app._input(e)


func shot(name: String):
	if not shots:
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(DIR + name + ".png") == OK, "save " + name)


func enter():
	app.open_map(app.by_code["02"])
	app.place_test(13, 6)
	app.route_step(Vector2.UP, "P41-20")
	for i in 9:
		app.route_step(Vector2.UP, "P41-20")
	check(app.people.town == 2 and app.pos == START and app.facing[0] == Vector2.UP, "walk to trainer")
	check(app.bgm.current_track == 0x0a, "shop music")
	key(KEY_Z)
	if not field.fast_text:
		key(KEY_X)
		check(t.line == 0x98 and not t.ready, "B leaves the training quote printing")
	ui.advance(3.)
	check(t.line == 0x98 and ui.words.text == "这里是训练所。\n费用为500金，\n要接受训练吗？", "quote")
	check(field.current.rows == ["是", "否"] and ui.box.visible and not ui.box.arrow.visible, "yes/no")
	var panel: Rect2 = ui.box.text_rect()
	var choices: Rect2 = ui.box.choice_bounds()
	check(
		(
			choices.position.x > panel.end.x
			and is_equal_approx(choices.position.y, panel.position.y)
			and is_equal_approx(choices.end.y, panel.end.y)
		),
		"training choice matches the dialogue height"
	)


func check_route(f: int):
	var p := START
	if f < 3072:
		p += Vector2.DOWN * clampi(f - 98, 0, 32) + Vector2.LEFT * clampi(f - 130, 0, 288)
	else:
		p = YARD + Vector2.RIGHT * clampi(f - 3182, 0, 288) + Vector2.UP * clampi(f - 3470, 0, 32)
	check(app.pos == p, "frame %s position %s wanted %s" % [f, app.pos, p])
	if f in [122, 234, 415, 3288, 3495]:
		check(app.spots[1].distance_to(app.spots[0]) == 16., "follower " + str(f))
	if f >= 419 and f <= 480 or f >= 3087 and f <= 3148:
		var a := .5 - .5 * cos(PI * (f - 419.) / 61.) if f <= 480 else .5 + .5 * cos(PI * (f - 3087.) / 61.)
		check(is_equal_approx(apply_alpha(), a), "fade " + str(f) + " alpha " + str(apply_alpha()))
	if f == 506:
		check(apply_alpha() == 0., "solid backdrop takes over")
	if f in [140, 346, 436, 3120, 3210, 3497]:
		check(not ui.box.visible and field.current.id == "train", "movement input locked " + str(f))


func apply_alpha() -> float:
	return field.curtain.color.a if field.curtain.visible else 0.


func session():
	army.reset()
	army.state.order = [1, 2]
	army.state.gold = 1500
	army.rng.seed = 24
	field.update_walk()
	ui.box.present("辛苦了！", "", null)
	var ordinary: Rect2 = ui.box.text_rect()
	enter()
	var history: Array = app.history.duplicate(true)
	var sfx = app.sfx
	var turned: int = sfx._turn
	var song: int = app.bgm.current_track
	var old_stream = app.bgm.get_stream_playback()
	var old_line := -1
	for f in 3600:
		if f == 0:
			await shot(shot_times[0])
		if f in [0, 80, 600] or (f >= 768 and f <= 3072 and (f - 768) % 96 == 0):
			key(KEY_Z)
		if f in [135, 355, 440, 3120, 3235, 3399]:
			key(KEY_UP)
			key(KEY_Z)
			key(KEY_X)
		ui.advance(1. / 60.)
		check_route(f)
		var state := [army.state.gold, army.state.xp, army.state.level, army.state.tp]
		if not changes or changes.back().slice(1) != state:
			changes.append([f] + state)
		if f and shot_times.has(f):
			await shot(shot_times[f])
		if field.current.get("id", "") != "train":
			check(false, "left training too early at " + str(f))
			return
		while sfx._turn != turned:
			var clip = sfx.players[turned].stream
			var bank = sfx.enhanced if sfx.stereo else sfx.original
			var n: int = bank.find(clip) + 0x1a
			cues.append([f, n])
			check(n in [0x29, 0x2c, 0x1f, 0x20, 0x21, 0x22, 0x27], "unexpected sound " + str(n))
			turned = (turned + 1) % sfx.VOICES
		if song != app.bgm.current_track or (app.bgm.playing and app.bgm.get_stream_playback() != old_stream):
			old_stream = app.bgm.get_stream_playback() if app.bgm.playing else null
			song = app.bgm.current_track
			cues.append([f, song])
		if not t.ready:
			old_line = -1
		if t.line and t.frame >= t._printing.start and ui.box.visible:
			var letters: int = ui.words.text.replace("\n", "").length()
			var printed: int = ui.words.text.left(ui.words.visible_characters).replace("\n", "").length()
			check(
				printed == mini(letters, (t.frame - t._printing.start + 1) / 2),
				"two-frame training text " + str([f, t.line, printed])
			)
		if t.ready and old_line != t.line:
			old_line = t.line
			pages.append([f, t.line, ui.words.text])
			if t.line == 0x2a:
				check(app.bgm.training and song == 0x17, "level jingle")
				app.bgm._on_finished()
				check(app.bgm.current_track == 0x17, "hold between pages")
		if t.ready and t.line in [0x9a, 0x2a, 0x2b, 0xa0, 0x7d]:
			check(
				ui.black.visible and ui.box.visible and ui.box.text_rect() == ordinary,
				"training keeps ordinary bottom panel " + str(f)
			)
		if f == 100:
			check(
				army.state.level == 1 and army.state.gold == 1000 and army.state.xp == 180,
				"charge and XP before walk"
			)
		if f == 25:
			check(army.state.gold == 1500, "no premature charge")
		if f == 26:
			check(army.state.gold == 1000 and army.state.xp != 180, "fee before XP")
		if f in [38, 39]:
			check((army.state.xp == 180) == (f == 39), "XP at end of invitation")
		if f == 3085:
			check(app.spots[0] == app.spots[1] and app.facing[0] == Vector2.DOWN, "reform")
		if f == 3170:
			check(song == 0x0a and not app.bgm.training, "resume shop")
	var expected := [0x99, 0x9a, 0x9a]
	for lv in 4:
		expected.append_array([0x2a, 0x2b, 0x2b, 0xa0, 0xa0, 0x7d])
	expected.append(0x9b)
	# 邀请末尾写经验，每个等级与谋略点在各自公告的前一页结束时写入。
	var times := []
	for i in pages.size() - 1:
		if pages[i][1] == 0x99 or pages[i + 1][1] in [0x2a, 0x7d]:
			times.append(pages[i][0])
	check(
		times.size() == 9 and changes.filter(func(a): return a[2] == 180).map(func(a): return a[0]) == times,
		"training writes at page ends " + str(changes)
	)
	check(pages.map(func(a): return a[1]) == expected, "full page sequence " + str(pages))
	var sounds := cues.filter(func(a): return a[1] != 0x29)
	var typing := 0
	for shown in pages:
		typing += (shown[2].replace("\n", "").length() - 1) / 3
	check(
		sounds.size() == 36 and cues.size() - sounds.size() == typing,
		"one sound per three letters, all other cues preserved"
	)
	check(sounds.filter(func(a): return a[1] == 0x17).size() == 4, "four jingles " + str(sounds))
	check(sounds.filter(func(a): return a[1] == 0x2c).size() == 26, "confirmations " + str(sounds))
	check(
		(
			sounds.filter(func(a): return a[1] in [31, 32, 33, 34, 39])
			== [[507, 31], [525, 32], [548, 33], [636, 34], [659, 39]]
		),
		"training blows"
	)
	check(sounds.back()[1] == 0x0a, "ends with shop music")
	check(
		(
			army.state.gold == 1000
			and army.state.level == 5
			and army.maximum(1) == 490
			and army.maximum(2) == 325
		),
		"training result"
	)
	check(army.member(1).hp == 250 and army.member(2).hp == 185, "current troops unchanged")
	check(
		app.history == history and app.pos == START and app.dest == app.pos and app.facing[0] == Vector2.UP,
		"return to counter"
	)
	check(ui.words.text == "辛苦了！" and not ui.black.visible and not field.curtain.visible, "goodbye")
	key(KEY_Z)
	check(
		ui.mode == ui.Mode.FIELD and not ui.box.visible and not app.people.speaker and not app.bgm.training,
		"released controls"
	)
	var trace := DIR + "game.json" if shots else ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trace="):
			trace = arg.trim_prefix("--trace=")
	if trace != "":
		var file := FileAccess.open(trace, FileAccess.WRITE)
		file.store_string(JSON.stringify({"cues": cues, "pages": pages, "changes": changes}))
	print("TRAINING ", pages.size(), " pages, ", cues.size(), " cues, major cues ", sounds)


func declines():
	for example in [[1, 1500, 1, 0x41], [1, 499, 0, 0x9c], [5, 0, 0, 0x9d], [8, 900, 0, 0x9d]]:
		army.state.level = example[0]
		army.state.gold = example[1]
		enter()
		var before: Array = [army.state.level, army.state.xp, army.state.tp, army.state.gold]
		if example[2]:
			key(KEY_DOWN)
		key(KEY_Z)
		ui.advance(4.)
		if example[3] == 0x9d:
			check(t.ready and ui.words.text == "很抱歉，\n在这间训练所已经不能\n再让您有所长进了。", "cap first page")
			key(KEY_Z)
			ui.advance(2.)
			check(t.ready and ui.words.text == "请另找一家训练所吧。", "cap second page")
		else:
			check(
				t.line == example[3] and ui.words.text == ui.campaign.text_all["%x" % example[3]],
				"response " + str(example)
			)
		check(
			(
				before == [army.state.level, army.state.xp, army.state.tp, army.state.gold]
				and app.pos == START
				and not ui.black.visible
			),
			"no effect"
		)
		await shot("decline_%x" % example[3])
		key(KEY_X)
		check(ui.mode == ui.Mode.COMMAND and t.ready, "B leaves the reply visible")
		key(KEY_Z)
		check(ui.mode == ui.Mode.FIELD, "leave")


func cap():
	field.fast_text = true
	field.pixel = true
	app.bgm.set_versions(true, true)
	army.reset()
	army.state.level = 4
	army.state.xp = 179
	army.state.gold = 500
	army.state.tp = 254
	army.state.spent = 5
	army.member(1).hp = 133
	army.member(2).hp = 100
	army.member(3).hp = 0
	field.update_walk()
	enter()
	key(KEY_Z)
	key(KEY_Z)
	ui.advance(8.5)
	check(t.ready and ui.words.text == "呀——\n嘿呀——\n嗬啊——", "fast mode still walks")
	key(KEY_Z)
	ui.advance(2.)
	check(t.ready and ui.words.text == "喝呀——\n喝呀呀呀呀——", "second exercise page")
	key(KEY_Z)
	check(app.bgm.stream == app.bgm.enhanced[0x17], "enhanced level music")
	check(
		app.sfx.players[(app.sfx._turn + 7) % 8].stream == app.sfx.enhanced[0x2c - 0x1a],
		"enhanced confirmation"
	)
	var history := []
	for i in 16:
		if t.line == 0:
			break
		history.append(ui.words.text)
		if t.line == 0x2b:
			await shot("pixel_" + str(i))
		key(KEY_X)
		check(t.ready and ui.words.text == history.back(), "B keeps each training notice")
		key(KEY_Z)
	check(
		(
			history
			== [
				"刘备军的水平增长了",
				"刘备的士兵数\n变成了490",
				"关羽的士兵数\n变成了325",
				"张飞的士兵数\n变成了388",
				"刘备学会了\n嘲骂计",
				"关羽学会了\n嘲骂计",
				"谋略点255"
			]
		),
		"cap pages " + str(history)
	)
	check(army.state.tp == 255 and army.state.spent == 5 and army.state.gold == 0, "TP cap and full fee")
	check(
		army.member(3).hp == 0 and army.member(2).hp == 100 and army.member(1).hp == 133,
		"training is not rest"
	)
	for i in 1100:
		ui.advance(1. / 144.)
	check(t.line == 0x9b and app.pos == START, "144Hz return")
	key(KEY_Z)
	check(ui.mode == ui.Mode.FIELD and app.bgm.current_track == 0x0a and app.bgm.orchestral, "cap close")


func late_game():
	field.fast_text = false
	army.reset()
	army.state.level = 47
	army.state.xp = army.db.xp[46]
	army.state.gold = 65000
	army.state.tp = 255
	for id in [8, 15, 11, 7, 16]:
		ui.campaign.roster.join(id)
	field.update_walk()
	check(army.state.order.size() == 7 and army.state.reserve == [16], "seven slots and one reserve")
	app.open_map(app.by_code["80"])
	app.place_test(35, 8)
	app.route_step(Vector2.UP, "P41-20")
	for i in 9:
		app.route_step(Vector2.UP, "P41-20")
	key(KEY_Z)
	ui.advance(3.)
	check(ui.words.text == "这里是训练所。\n费用为60000金，\n要接受训练吗？" and t.ready, "five-digit price")
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	app._input(button)
	ui.advance(1.5)
	key(KEY_Z)
	for frame in 260:
		ui.advance(1. / 30.)
	check(
		t.line == 0x9a and t.ready and app.pos == YARD and app.spots[2] == YARD + Vector2(32, 0),
		"three sprites at 30Hz"
	)
	var learned := []
	var officers := []
	for page in 20:
		key(KEY_Z)
		if t.line == 0:
			break
		ui.advance(2.)
		check(t.ready and ui.words.visible_characters == ui.words.text.length(), "all glyphs visible")
		if t.line == 0x2b:
			officers.append(ui.words.text)
		if t.line == 0xa0:
			learned.append(ui.words.text)
		check(t.line != 0x7d, "skip TP at 255")
	check(officers.size() == 7 and officers[3] == "诸葛亮的士兵数\n变成了3423", "all seven, no reserve")
	check(learned == ["诸葛亮学会了\n八卦阵", "庞统学会了\n八卦阵"], "two officers learn formation " + str(learned))
	for frame in 960:
		ui.advance(1. / 120.)
	check(t.line == 0x9b and app.pos == START and app.spots[2] == START + Vector2(0, 32), "120Hz return")
	check(army.state.level == 48 and army.state.gold == 5000 and army.state.xp == 1120000, "Chang'an result")
	key(KEY_Z)
	check(ui.mode == ui.Mode.FIELD and not field.curtain.visible, "leave Chang'an trainer")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_training"
	app.set_process(false)
	ui = app.front
	field = ui.field
	t = field.training
	army = field.army
	field.encounters = false
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	ui.xuzhou()
	var path := "res://tools/fixtures/training-growth.json"
	if FileAccess.file_exists(path):
		var growth: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
		for roll in 16:
			for previous in 256:
				check(
					army.tp_after_roll(previous, 0x80 | roll) == growth[roll][previous],
					"JP +TP " + str([roll, previous])
				)
	await session()
	await declines()
	await cap()
	late_game()
	print("TRAINING ", checks, " checks, ", failures, " failures")
	quit(int(failures != 0))
