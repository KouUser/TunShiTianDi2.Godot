extends "res://tools/ui/check_fc_commands.gd"
## 固定出手队列逐帧检查每一击。--rendered 读取实际绘制的出招、命中和受击位移。
var strikes_seen := 0
var doubles := 0
var dodge_count := 0
var rendered := false
var frames := 0


func verify_round(rate: int, quick: bool, held: bool) -> Array:
	rush_fixture()
	field.fast = quick
	for u in b.sides[0]:
		if u.id in [1, 2]:
			u.weaponId = 0x3b
		elif not u.weaponId:
			u.weaponId = 0x17
	choose(1)
	if held:
		var down := InputEventKey.new()
		down.keycode = KEY_Z
		down.pressed = true
		Input.parse_input_event(down)
		Input.flush_buffered_events()
	var fx = ui.battlefield.strike
	var first := []
	var seen := []
	var expected := []
	var offsets := []
	var directions := []
	var begin := 0
	var updates := 0
	var duration := 0.
	var label := str([rate, quick, held])
	while b.round_no == 1 and updates < 3000 and field.current.id == "play":
		var events: Array = b.playback.swings
		if not events.is_empty() and not is_same(first, events[0]):
			first = events[0]
			begin = expected.size()
			duration += b.playback.ticks / 60. * (.0575 if quick else .18)
			doubles += int(events.size() > 1)
			for j in events.size():
				var dodge: bool = b.strikes[j].x == 0x3d
				dodge_count += int(dodge)
				seen.append(0)
				offsets.append([])
				directions.append(0 if dodge else (2 if b.actor.side else -2))
				var want := int(events[j][3] > 0)
				if not dodge:
					want |= 2
					if b.strikes[j].y:
						want |= 4
				expected.append(want)
		if rendered:
			field.queue_redraw()
			await RenderingServer.frame_post_draw
		else:
			fx.sample(b, true, 0., field.playback_tick(), field.on_front_line, field.timer)
		if fx.index >= 0 and not events.is_empty():
			var index: int = begin + fx.index
			if fx.origin.x >= 0:
				seen[index] |= 1
			if fx.visible:
				seen[index] |= 2
			if fx.damage:
				seen[index] |= 4
			if fx.recoil:
				offsets[index].append(fx.recoil)
				if rendered:
					var slot: int = b.victim.side * 5 + b.victim.slot
					var card = ui.battlefield.units[slot]
					var dx: float = card.position.x + card.pivot_offset.x - fx.position.x
					check(dx == fx.recoil * ui.battlefield.CARD_PIXEL, "fixed impact point " + label)
		updates += 1
		field.advance(1. / rate)
	if held:
		var up := InputEventKey.new()
		up.keycode = KEY_Z
		Input.parse_input_event(up)
		Input.flush_buffered_events()
	check(b.round_no == 2 and seen.size() >= 12, "complete double attacks " + label)
	check(updates == ceili(duration * rate - .00001), "round time " + label)
	for i in expected.size():
		check(
			seen[i] == expected[i],
			"weapon, impact and number " + label + " " + str([i, seen[i], expected[i]])
		)
		var dx: int = directions[i]
		var motion: Array = offsets[i]
		if not dx:
			check(motion.is_empty(), "no recoil on dodge " + label)
		else:
			check(dx in motion and -dx in motion, "both directions " + label + str([i, motion]))
			if rate == 60:
				check(motion == [dx, -dx, dx, -dx], "four recoil frames " + label + str([i, motion]))
			elif rate == 30:
				check(motion == [dx, -dx], "two visible poses " + label + str([i, motion]))
			elif rate == 120:
				check(motion == [dx, dx, -dx, -dx, dx, dx, -dx, -dx], "stable high refresh " + label)
	strikes_seen += seen.size()
	frames += updates
	return snapshot()


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	for id in [8, 7]:
		ui.campaign.roster.join(id)
	b = field.fight
	field.begin_combat(7)
	rendered = "--rendered" in OS.get_cmdline_user_args()
	var baseline := []
	for quick in [false, true]:
		for held in [false, true]:
			for rate in [60, 30] if rendered else [120, 60, 40, 30, 24, 20]:
				var state := await verify_round(rate, quick, held)
				if baseline.is_empty():
					baseline = state
				check(baseline == state, "same casualties and RNG state")
	check(doubles > 0, "verified consecutive swings")
	print(
		"RUSH VISIBILITY rendered=",
		rendered,
		" strikes=",
		strikes_seen,
		" double=",
		doubles,
		" dodges=",
		dodge_count,
		" frames=",
		frames,
		" checks=",
		checks,
		" failures=",
		failed
	)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
