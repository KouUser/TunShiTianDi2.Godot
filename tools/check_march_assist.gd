extends "res://tools/check_system.gd"
## 从行军菜单切换，按正常输入入口走格。存档和配置都在本次测试的隔离目录。
const OPTION = preload("res://game/ui/field_options.gd").Option.FAST_MARCH
const STEP := 1. / 60.


func press(code: Key, down: bool):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func touch_point(point: Vector2, down: bool):
	var finger := InputEventScreenTouch.new()
	finger.index = 4
	finger.position = point
	finger.pressed = down
	app._input(finger)


func open_assist():
	key(KEY_X)
	choose(7)
	choose(2)
	check(field.current.id == "settings" and field.current.title == "游戏辅助", "real assist menu")
	field.current.pos = field.current.rows.find(OPTION)
	check(field.current.pos == 4, "additional row after existing multipliers")
	field.queue_redraw()


func ready_at_start():
	app.open_map(app.by_code["02"])
	app.place_test(18, 22)
	app.gate_delay = 0.
	app.fly = false
	app.noclip = false
	field.encounters = false
	ui.change(ui.Mode.FIELD)
	check(not ui.busy() and app.walk_clock == 0., "ready for movement")


func measure(frames: int, shift: bool, source: String):
	ready_at_start()
	var start: Vector2 = app.pos
	var label := "%s %df shift=%s" % [source, frames, shift]
	press(KEY_SHIFT, shift)
	check(Input.is_key_pressed(KEY_SHIFT) == shift, "shift input state")
	var point: Vector2 = ui.touch._center(ui.touch._pad) + Vector2.RIGHT * ui.touch._pad_unit * 125.
	match source:
		"touch":
			touch_point(point, true)
		"keyboard":
			press(KEY_D, true)
		_:
			Input.action_press("ui_right")
	check(app.walking_direction() == Vector2.RIGHT, "direction " + label)
	for tick in range(1, frames + 1):
		app._process(STEP)
		# 松手后应按同一速度走完本格。
		if tick == 1:
			match source:
				"touch":
					touch_point(point, false)
					ui.touch._process(STEP)
				"keyboard":
					press(KEY_D, false)
				_:
					Input.action_release("ui_right")
		check(app.pos == start + Vector2.RIGHT * (16. * tick / frames), "distance " + label)
	check(app.pos == app.dest and app.gait == 0x80, "step and gait " + label)
	var landed: Vector2 = app.pos
	app._process(STEP)
	check(app.pos == landed and app.gait == 0x81, "no drift or accelerated idle " + label)
	press(KEY_SHIFT, false)
	print("MARCH ", label, " distance=", (landed - start).length())


func check_landing():
	# 入口同时触发烟遁、杀毒到期，提示结束后仍须恰好过一次门。
	app.open_map(app.by_code["00"])
	app.place_test(347, 89)
	app.gate_delay = 0.
	field.s.smoke = 1
	field.s.smoke_source = 50
	field.s.antidote = 1
	Input.action_press("ui_right")
	for frame in 4:
		app._process(STEP)
		if frame < 3:
			check(field.s.smoke == 1 and field.s.antidote == 1, "no countdown mid-cell")
	Input.action_release("ui_right")
	check(ui.mode == ui.Mode.TALK and app.maps[app.index].code == "00", "timer messages before transfer")
	finish_text()
	check(not ui.busy() and app.maps[app.index].code == "03", "one transfer after messages")
	check(not field.s.smoke and not field.s.antidote, "both expired")


func check_frame_rates():
	# 1/3 秒共 20 个普通行军帧或 40 个加速帧。先预热一帧，以匹配切图后的计时保护。
	for hz in [30, 60, 120, 144]:
		ready_at_start()
		app.place_test(10, 15)
		app._process(STEP)
		var start: Vector2 = app.pos
		Input.action_press("ui_down")
		for tick in range(hz / 3):
			app._process(1. / hz)
		Input.action_release("ui_down")
		var distance := 80 if field.fast_march else 40
		check(app.pos == start + Vector2.DOWN * distance, "same real time distance at %d Hz" % hz)


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	if shots:
		out_folder = "res://build/hulu_cast_1228/march/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	party.reset()
	ui.xuzhou()
	field.update_walk()
	ready_at_start()
	var path: String = field.records.folder.path_join("preferences.cfg")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(field.records.folder))
	field.prefs = path
	check(not field.fast_march, "off by default")
	var legacy := ConfigFile.new()
	legacy.set_value("ui", "gold_mult", 4)
	field._apply_prefs(legacy)
	check(not field.fast_march and field.gold_mult == 4, "older config")
	legacy.set_value("ui", "fast_march", "false")
	field._apply_prefs(legacy)
	check(not field.fast_march, "invalid value stays off")
	measure(8, false, "keyboard")
	measure(8, true, "keyboard")
	check_frame_rates()
	ready_at_start()
	check(field.records.write(1), "save at normal speed")
	open_assist()
	check(field.option(OPTION) == ["行军加速", "关闭"], "normal speed label")
	await snap("off")
	key(KEY_RIGHT)
	check(field.option(OPTION) == ["行军加速", "开启"], "enabled by right")
	field.MenuInput.keyboard(field, KEY_RIGHT, true)
	check(field.fast_march, "held key does not toggle repeatedly")
	key(KEY_LEFT)
	check(not field.fast_march, "disabled by left")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	app._input(pad)
	pad.pressed = false
	app._input(pad)
	check(field.fast_march, "controller confirm toggles")
	check(
		(
			not field.fast
			and not field.encounters
			and not app.noclip
			and field.gold_mult == 4
			and field.xp_mult == 1
		),
		"other settings preserved"
	)
	await snap("on")
	if shots:
		var at: Vector2 = field.get_global_transform() * Vector2(640, 558)
		touch_point(at, true)
		touch_point(at, false)
		check(field.fast_march, "direct touch cannot change march speed")
		for state in [false, true]:
			ui.touch_key(KEY_ENTER, false)
			check(field.fast_march == state, "virtual A changes speed once")
	field.chinese.select(field.chinese.TRADITIONAL)
	check(field.chinese.display(field.option(OPTION)[0]) == "行軍加速", "traditional label")
	field.queue_redraw()
	await snap("traditional")
	field.chinese.select(field.chinese.SIMPLIFIED)
	for i in 3:
		key(KEY_X)
	check(ui.mode == ui.Mode.FIELD, "resume movement")
	check(field.records.restore(1) and field.fast_march, "loading a slot keeps the option")
	check(not field.records.snapshot().state.has("fast_march"), "preference outside save data")
	measure(4, false, "keyboard")
	measure(4, true, "keyboard")
	measure(4, false, "action")
	check_frame_rates()
	check_landing()
	field.touch_style = field.Options.TouchStyle.DISC
	ui.refresh_touch()
	await process_frame
	measure(4, false, "touch")
	party.reset()
	check(field.fast_march, "party reset keeps the option")
	var stored := ConfigFile.new()
	check(stored.load(path) == OK and stored.get_value("ui", "fast_march", false), "option saved")
	app.queue_free()
	await process_frame
	await process_frame
	load_game()
	field.prefs = path
	field.load_prefs()
	check(field.fast_march and field.gold_mult == 4, "cold start")
	party.reset()
	ui.xuzhou()
	field.update_walk()
	measure(4, false, "action")
	open_assist()
	key(KEY_Z)
	check(not field.fast_march, "confirm switches off")
	for i in 3:
		key(KEY_X)
	measure(8, true, "action")
	check(stored.load(path) == OK and stored.get_value("ui", "fast_march", true) == false, "off saved")
	app.queue_free()
	await process_frame
	await process_frame
	print("MARCH ASSIST ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
