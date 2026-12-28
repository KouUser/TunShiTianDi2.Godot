extends "res://tools/check_system.gd"
## 用引擎输入事件检查菜单改键和行军轮询是否一致。配置只写入本次测试文件。
const Bindings = preload("res://game/ui/field_input.gd")
const DIRECTIONS := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const BUTTONS := [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_X, JOY_BUTTON_Y]
const KEYS := [KEY_PAGEUP, KEY_PAGEDOWN, KEY_BACKSPACE, KEY_HOME]


func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func button(code: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 6
	event.button_index = code
	event.pressed = down
	send(event)


func tap(code: JoyButton) -> void:
	button(code, true)
	button(code, false)


func press(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	send(event)


func listen(row: int) -> void:
	field.current.pos = row
	key(KEY_ENTER)
	check(field.listening == row, "listen for row %d" % row)


func check_capture() -> void:
	var visible: bool = field.virtual_buttons
	key(KEY_F1)
	check(field.virtual_buttons != visible, "F1 remains available outside capture")
	key(KEY_F1)
	tap(JOY_BUTTON_A)
	key(KEY_F1)
	check(field.listening == 0 and field.virtual_buttons == visible, "F1 cannot interrupt capture")
	tap(JOY_BUTTON_B)
	check(field.listening == -1 and field.current.id == "mapping", "cancel keyboard by pad")
	key(KEY_RIGHT)
	listen(4)
	key(KEY_F1)
	check(field.virtual_buttons == visible and field.listening == 4, "F1 cannot interrupt pad capture")
	tap(JOY_BUTTON_B)
	check(field.pad[4] == JOY_BUTTON_B and field.pad[5] == JOY_BUTTON_A, "swap A and B")
	listen(1)
	tap(JOY_BUTTON_DPAD_UP)
	check(field.pad[1] == JOY_BUTTON_DPAD_UP and app.walking_direction() == Vector2.ZERO, "no stuck direction")
	key(KEY_LEFT)
	listen(0)
	tap(JOY_BUTTON_A)
	check(field.listening == -1 and field.mapping == Bindings.DEFAULT_KEYS, "use current pad back")
	for i in 4:
		listen(i)
		key(KEYS[i])
	key(KEY_RIGHT)
	for i in 4:
		listen(i)
		tap(BUTTONS[i])
	check(field.pad.slice(0, 4) == BUTTONS and field.mapping.slice(0, 4) == KEYS, "saved directions")


func check_failed_save() -> void:
	var path: String = field.prefs
	var before := FileAccess.get_file_as_bytes(path)
	field.prefs = path.path_join("unwritable.cfg")
	listen(0)
	tap(BUTTONS[1])
	check(field.pad[0] == BUTTONS[0] and "未写入" in field.info, "failed pad change")
	key(KEY_LEFT)
	listen(1)
	key(KEY_U)
	check(field.mapping[1] == KEYS[1] and "未写入" in field.info, "failed key change")
	field.current.pos = 6
	key(KEY_ENTER)
	check("未写入" in field.info and field.pad[4] == JOY_BUTTON_B, "failed reset")
	check(field.mapping.slice(0, 4) == KEYS and field.pad.slice(0, 4) == BUTTONS, "keep live bindings")
	check(FileAccess.get_file_as_bytes(path) == before, "last good config unchanged")
	field.prefs = path


func check_field() -> void:
	field.close()
	ui.change(ui.Mode.FIELD)
	app.noclip = true
	app.manual_zoom = true
	app.history.append([app.index, app.pos, Vector2.DOWN])
	var map: int = app.index
	var depth: int = app.history.size()
	for i in 4:
		button(Bindings.DEFAULT_PAD[i], true)
		check(app.walking_direction() == Vector2.ZERO, "old pad disabled %d" % i)
		button(Bindings.DEFAULT_PAD[i], false)
		button(BUTTONS[i], true)
		check(app.walking_direction() == DIRECTIONS[i], "new pad direction %d" % i)
		button(BUTTONS[i], false)
		press(KEYS[i], true)
		check(app.walking_direction() == DIRECTIONS[i], "new key direction %d" % i)
		press(KEYS[i], false)
		check(app.manual_zoom and app.index == map and app.history.size() == depth, "no shortcut %d" % i)
		press(Bindings.BASE_KEYS[i], true)
		check(app.walking_direction() == DIRECTIONS[i], "arrow retained %d" % i)
		press(Bindings.BASE_KEYS[i], false)
		check(app.walking_direction() == Vector2.ZERO, "release %d" % i)
	for value in [1.0, 0.0]:
		var stick := InputEventJoypadMotion.new()
		stick.axis = JOY_AXIS_LEFT_X
		stick.axis_value = value
		send(stick)
		check(app.walking_direction() == Vector2(value, 0), "left stick retained")


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	party.reset()
	ui.xuzhou()
	field.prefs = "user://key_mapping_%d.cfg" % OS.get_process_id()
	field.start()
	field.open_settings()
	field.settings(3)
	check_capture()
	check_failed_save()
	var saved: String = field.prefs
	field.prefs = saved + ".reset"
	field.current.pos = 6
	key(KEY_ENTER)
	check(field.mapping == Bindings.DEFAULT_KEYS and field.pad == Bindings.DEFAULT_PAD, "reset both")
	button(JOY_BUTTON_DPAD_RIGHT, true)
	check(app.walking_direction() == Vector2.RIGHT, "default pad restored")
	button(JOY_BUTTON_DPAD_RIGHT, false)
	var reset := ConfigFile.new()
	check(reset.load(field.prefs) == OK and reset.get_value("ui", "controller") == Bindings.DEFAULT_PAD, "reset saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(field.prefs))
	# 恢复默认后，从刚才的配置重建按键和行军方向。
	field.prefs = saved
	field.load_prefs()
	check_field()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(field.prefs))
	app.queue_free()
	await process_frame
	await process_frame
	print("KEY MAPPING ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
