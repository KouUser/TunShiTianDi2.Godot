extends "res://tools/check_system.gd"
## 只使用测试配置。检查实际按键、触摸、窗口比例和重启后的布局。
const Options = preload("res://game/ui/field_options.gd")
const Geometry = preload("res://game/ui/touch_layout.gd")
const Editor = preload("res://game/ui/touch_layout_editor.gd")
const LayoutAction = Editor.Action
var touch
var config_path: String


func contact(id: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	app._input(event)


func drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	app._input(event)


func tap(point: Vector2) -> void:
	# 在同一窗口的输入队列中送入一对原生触点，避免窗口焦点变动取消触摸。
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func button(action: int) -> Vector2:
	return touch.editor.get_global_transform() * Editor.BUTTONS[action].get_center()


func positions() -> Array:
	var result := []
	for node in [touch._pad, touch._keys[touch.A], touch._keys[touch.B]]:
		result.append([touch._center(node), node.scale])
	return result


func open_display() -> void:
	field.open_settings(true)
	choose(1)
	field.current.pos = field.current.rows.find(Options.Option.TOUCH_LAYOUT)
	check(field.current.pos >= 0, "layout command on display page")
	field.queue_redraw()


func check_setting_touches() -> void:
	var swap_pos: int = field.current.rows.find(Options.Option.SWAP_TOUCH)
	var style_pos: int = field.current.rows.find(Options.Option.TOUCH_STYLE)
	var points := {}
	for area in field.touch_options:
		if area[2] == 1:
			points[area[1]] = field.get_global_transform() * (area[0].get_center() + Vector2.RIGHT * 128.)
	check(points.size() == 3, "only control settings accept taps")
	var swap: Vector2 = points[swap_pos]
	var style: Vector2 = points[style_pos]
	var initial: bool = field.swap_touch_ab
	var current: int = field.current.pos
	contact(0, swap, true)
	drag(0, style)
	contact(0, swap, false)
	check(field.swap_touch_ab == initial, "no change after dragging between rows")
	contact(0, style, true)
	contact(1, swap, true)
	contact(0, style, false)
	contact(1, swap, false)
	check(field.swap_touch_ab == initial and field.current.pos == current, "two touches do not edit settings")
	await tap(swap)
	check(field.swap_touch_ab != initial, "single tap swaps A and B")
	await tap(swap)
	check(field.swap_touch_ab == initial, "swap back")
	key(KEY_F1)
	contact(0, style, true)
	contact(1, swap, true)
	contact(0, style, false)
	contact(1, swap, false)
	check(touch.visible and field.touch_style == Options.TouchStyle.DISC, "restore without cycling style")
	check(field.swap_touch_ab == initial and not touch.editor, "restore does not edit A/B")
	field.current.pos = current


func check_controls() -> void:
	var g: Geometry = touch.geometry
	for i in 3:
		check(g.safe.grow(-g.radii[i]).has_point(g.centers[i]), "complete control within safe area " + str(i))
		for j in i:
			check(g.centers[i].distance_to(g.centers[j]) > g.radii[i] + g.radii[j], "separate hit areas")
	for k in [touch.A, touch.B]:
		var where: Vector2 = touch._center(touch._keys[k])
		check(touch._hit(where) == k, "button center " + str(k))
		var reach: float = touch.geometry.radii[touch.slot_for(k)]
		check(touch._hit(where + Vector2.UP * (reach - 2.)) == k, "inside resized button " + str(k))
		check(touch._hit(where + Vector2.UP * (reach + 2.)) != k, "outside resized button " + str(k))
	for i in 4:
		var where: Vector2 = (
			touch._center(touch._pad) + Vector2.UP.rotated(i * PI / 2.) * touch._pad_unit * 125.
		)
		check(touch._hit(where) == i, "resized direction " + str(i))


func check_interrupted_input() -> void:
	var plus := button(LayoutAction.LARGER)
	var before := positions()
	contact(1, plus, true)
	touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	contact(1, plus, false)
	check(positions() == before, "losing focus cancels a pending action")
	contact(3, button(LayoutAction.SAVE), true)
	var canceled := InputEventScreenTouch.new()
	canceled.index = 3
	canceled.canceled = true
	app._input(canceled)
	contact(3, button(LayoutAction.SAVE), false)
	check(touch.editor != null and positions() == before, "canceled tap cannot save")
	for action in [LayoutAction.SMALLER, LayoutAction.LARGER]:
		var point := button(action)
		contact(5, point, true)
		contact(5, point, false)
	check(positions() == before and touch._down == 0, "next actions work after interruption")


func check_corner() -> void:
	var editor: Editor = touch.editor
	var where := editor.get_global_transform() * editor._selection_rect().end
	var center: Vector2 = touch.geometry.centers[0]
	var larger := center + (where - center) * 1.10
	var expected := editor.factor() * 1.10
	contact(0, where, true)
	drag(0, larger)
	check(absf(editor.factor() - expected) <= .0051, "resize by dragging the selection corner")
	contact(0, larger, false)
	check(touch._down == 0, "resize never sends input to the game")


func check_screen_shapes() -> void:
	var g := Geometry.new()
	var custom := Geometry.read({"pad": Vector3(NAN, 0., 1.), "lower": "bad", "upper": Vector3(-2., 3., 4.)})
	check(custom == {"upper": Vector3(0., 1., Geometry.MAX_SCALE)}, "invalid preference fallback")
	for extent in [
		Vector2(640, 360), Vector2(1024, 768), Vector2(1920, 1080), Vector2(2480, 1080), Vector2(720, 1280)
	]:
		var area := Rect2(Vector2(56., 22.), extent)
		for phone in [false, true]:
			for point in [Vector2.ZERO, Vector2(.5, .5), Vector2.ONE]:
				for label in Geometry.NAMES:
					custom[label] = Vector3(point.x, point.y, Geometry.MAX_SCALE)
				g.arrange(area, phone, custom)
				for i in 3:
					check(area.grow(-g.radii[i]).has_point(g.centers[i]), "safe zone " + str(extent))
					for j in i:
						check(
							g.centers[i].distance_to(g.centers[j]) > g.radii[i] + g.radii[j],
							"overlap protection"
						)


func run() -> void:
	AudioServer.set_bus_mute(0, true)
	check_screen_shapes()
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/touch_layout"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	load_game()
	await process_frame
	touch = ui.touch
	config_path = "user://touch_editor_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	field.prefs = config_path
	field.touch_style = Options.TouchStyle.DISC
	ui.home()
	open_display()
	var base := positions()
	await snap("01-settings")
	if shots:
		await check_setting_touches()
	var before_edit := FileAccess.get_sha256(config_path) if FileAccess.file_exists(config_path) else ""
	if shots:
		for area in field.touch_options:
			if area[1] == field.current.pos:
				await tap(field.get_global_transform() * area[0].get_center())
				break
	else:
		key(KEY_ENTER)
	check(touch.editor != null and not field.visible, "open editor and hide underlying settings")
	if not touch.editor:
		quit(1)
		return
	check(positions() == base, "preview starts in live coordinates")
	await snap("02-editor")
	var g: Geometry = touch.geometry
	var target := g.safe.position + g.safe.size * Vector2(.22, .57)
	contact(0, g.centers[0], true)
	drag(0, target)
	contact(0, target, false)
	check(g.centers[0].distance_to(target) < 1., "move direction pad")
	await tap(button(LayoutAction.SMALLER))
	check(is_equal_approx(touch.editor.factor(), .95), "minus fires once %s" % touch.editor.factor())
	var end := g.safe.position + g.safe.size * Vector2(.84, .47)
	contact(1, g.centers[1], true)
	drag(1, end)
	var reach := g.radii[1] * .6
	contact(2, end + Vector2.RIGHT * reach, true)
	drag(2, end + Vector2.RIGHT * reach * 1.25)
	await snap("03-dragging")
	contact(2, end + Vector2.RIGHT * reach * 1.25, false)
	contact(1, end, false)
	check(is_equal_approx(touch.editor.factor(), 1.25), "pinch resizes only A")
	check(g.centers[1].distance_to(end) < 1., "pinch keeps position")
	await snap("03-pinch")
	var b_end := g.safe.position + g.safe.size * Vector2(.72, .78)
	contact(0, g.centers[2], true)
	drag(0, b_end)
	contact(0, b_end, false)
	check(g.centers[2].distance_to(b_end) < 1., "move B with a finger")
	var slider: Vector2 = (
		touch.editor.get_global_transform() * (Editor.TRACK.position + Vector2(Editor.TRACK.size.x * .25, 3.))
	)
	contact(0, button(LayoutAction.SLIDER), true)
	drag(0, slider)
	contact(0, slider, false)
	check(absf(touch.editor.factor() - .825) < .01, "slider sets B only")
	await tap(button(LayoutAction.LARGER))
	check(absf(touch.editor.factor() - .875) < .01, "plus fires once")
	check(
		touch._down == 0 and touch._fingers.is_empty() and app.walking_direction() == Vector2.ZERO,
		"no gameplay actions"
	)
	var during_edit := FileAccess.get_sha256(config_path) if FileAccess.file_exists(config_path) else ""
	check(field.touch_layout.is_empty() and during_edit == before_edit, "draft not saved")
	var preview := positions()
	check_controls()
	await snap("04-adjusted")
	await tap(button(LayoutAction.SAVE))
	check(
		not touch.editor and field.visible and field.current.id == "settings", "save returns to display page"
	)
	check(positions() == preview and field.touch_layout.size() == 3, "save exact preview")
	var digest := FileAccess.get_sha256(config_path)
	check(not digest.is_empty(), "configuration written")
	check_controls()
	key(KEY_ENTER)
	await tap(button(LayoutAction.RESET))
	check(positions() == base, "default preview")
	await tap(button(LayoutAction.CANCEL))
	check(positions() == preview and FileAccess.get_sha256(config_path) == digest, "cancel changes nothing")
	key(KEY_ENTER)
	key(KEY_F1)
	check(
		touch.editor != null and touch.visible and field.virtual_buttons,
		"visibility shortcut cannot hide editor"
	)
	contact(0, g.centers[0], true)
	drag(0, Vector2(-100., -500.))
	contact(0, Vector2.ZERO, false)
	check_controls()
	check_corner()
	check_interrupted_input()
	key(KEY_ESCAPE)
	check(positions() == preview and not touch.editor, "back discards movement")
	field.swap_touch_ab = true
	ui.refresh_touch()
	check(positions() == [preview[0], preview[2], preview[1]], "swapping exchanges the two footprints")
	field.swap_touch_ab = false
	field.touch_style = Options.TouchStyle.CROSS
	ui.refresh_touch()
	field.save_prefs()
	app.queue_free()
	await process_frame
	await process_frame
	load_game()
	await process_frame
	touch = ui.touch
	field.prefs = config_path
	field.load_prefs()
	ui.refresh_touch()
	check(positions() == preview and touch._pad.cross, "restart with positions, sizes and style")
	check_controls()
	await check_in_game(preview, base)
	print("TOUCH LAYOUT ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))


func check_in_game(preview: Array, base: Array) -> void:
	party.reset()
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	await snap("05-field")
	ui.change(ui.Mode.TALK)
	ui.box.present("请问，可否同行？", "", null)
	ui.box.show()
	check(positions() == preview, "opening dialogue never shifts controls")
	ui.box.offer_choice()
	ui.box.layout()
	check(positions() == preview, "dialogue choices never shift controls")
	await snap("06-dialogue")
	ui.change(ui.Mode.FIELD)
	check(positions() == preview, "closing dialogue never shifts controls")
	key(KEY_X)
	choose(7)
	choose(1)
	choose(field.current.rows.find(Options.Option.TOUCH_LAYOUT))
	check(touch.editor != null and not field.home_load, "in-game editor")
	await snap("07-game-editor")
	ui.field.chinese.toggle()
	ui.refresh_language()
	touch.editor.queue_redraw()
	await snap("08-traditional")
	await tap(button(LayoutAction.RESET))
	check(touch.editor.draft.is_empty() and positions() == base, "reset applies before save in the field")
	await tap(button(LayoutAction.SAVE))
	check(field.touch_layout.is_empty() and positions() == base, "restore default independent of cross style")
	field.load_prefs()
	ui.refresh_touch()
	check(positions() == base, "reset persists")
	key(KEY_F1)
	key(KEY_ENTER)
	check(touch.visible and touch.editor and not field.virtual_buttons, "preview when normally hidden")
	key(KEY_ESCAPE)
	check(not touch.visible and not touch.editor, "hidden setting survives preview")
