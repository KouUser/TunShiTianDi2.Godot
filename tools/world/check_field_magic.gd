extends "res://tools/check_system.gd"
## 行军菜单实按，临时存档。缩地计从双向入口、层间楼梯、禁止地图分别调用。
const Formation = preload("res://game/battle/formation_rules.gd")
var doors_checked := 0


func prepare():
	field.close()
	party.reset()
	party.state.advisor = 1
	party.state.level = 55
	party.state.tp = 240
	party.rest()
	field.update_walk()


func cast(k: int, index := -1):
	field.open_commands()
	choose(4)
	choose(1 if k in range(21, 31) else 0)
	check(field.current.id == "magic", "magic menu " + str(k))
	var pos: int = field.current.extra.spells.find(k)
	check(pos >= 0, "learned " + str(k))
	if pos < 0:
		return
	choose(pos)
	if index >= 0:
		check(field.current.id == "members", "members " + str(k))
		choose(index)


func last_cue() -> int:
	var audio = app.sfx
	var last = audio.players[posmod(audio._turn - 1, audio.VOICES)].stream
	var list = audio.enhanced if audio.stereo else audio.original
	return audio.FIRST + list.find(last)


func field_spells():
	prepare()
	app.open_map(0)
	cast(20)
	key(KEY_X)
	check(party.state.spent == 0, "cancel before target")
	field.close()
	cast(20, 1)
	check(
		party.state.spent == 4 and party.member(2).hp == party.maximum(2) and last_cue() == 0x33,
		"full target pays"
	)
	field.close()
	party.set_troops(2, 0)
	cast(20, 1)
	check(party.state.spent == 8 and not party.standing(2), "dead target pays")
	field.close()
	cast(52, 0)
	check(party.state.spent == 40, "living target pays for revive")
	field.close()
	cast(52, 1)
	check(party.state.spent == 72 and party.member(2).hp == 400 and last_cue() == 0x37, "revive")
	field.close()
	cast(20, 1)
	check(
		(
			party.state.spent == 76
			and party.member(2).hp == mini(party.maximum(2), 400 + 10000 * 200 / 256)
			and last_cue() == 0x33
		),
		"heal by adviser"
	)
	field.close()
	cast(49)
	check(party.state.spent == 80 and party.state.antidote == 128, "antidote")
	field.close()
	cast(50)
	check(party.state.spent == 88 and party.state.smoke == 64 and party.state.smoke_source == 50, "smoke")
	field.close()
	cast(51)
	check(party.state.spent == 88 and app.index == 0 and last_cue() != 0x2a, "overworld")
	field.close()
	cast(22)
	check(party.state.spent == 88 and party.state.form == 0, "cannot form with fewer than five")
	field.close()
	ui.campaign.roster.join(8)
	ui.campaign.roster.join(11)
	party.rest()
	for k in range(22, 28):
		var spent: int = party.state.spent
		cast(k)
		check(
			party.state.spent == spent + party.spell(k).cost and party.state.form == k - 21,
			"march formation " + str(k)
		)
		for i in 12:
			key(KEY_Z)
		check(
			party.state.spent == spent + party.spell(k).cost and party.state.form == k - 21,
			"repeat confirm only pays once " + str(k)
		)
		field.close()
	party.state.spent = party.capacity()
	cast(27)
	check(field.info == "已经是" + party.formation(), "current formation even with no points")
	field.close()
	cast(21)
	check(party.state.form == 0, "scatter")
	field.close()


func activate(k: int, index := -1):
	field.close()
	var bag: Array = party.bag(1)
	bag.clear()
	check(party.give(bag, k), "carry " + str(k))
	field.open_commands()
	choose(3)
	choose(0)
	choose(0)
	choose(0)
	if index >= 0:
		choose(index)


func supplies():
	prepare()
	app.open_map(0)
	for k in [84, 85, 86, 87, 89, 90]:
		party.set_troops(2, 10)
		activate(k, 1)
		var amount: int = {84: 100, 85: 500, 86: 1000, 87: 4500, 89: 1000, 90: 4500}[k]
		check(
			party.member(2).hp == mini(10 + amount, party.maximum(2)) and last_cue() == 0x33,
			"field medicine " + str(k)
		)
	party.rest()
	activate(98, 1)
	check(not party.bag(1).is_empty() and last_cue() != 0x37, "revive not consumed on living")
	party.set_troops(2, 0)
	activate(98, 1)
	check(party.member(2).hp == 400 and last_cue() == 0x37 and party.bag(1).is_empty(), "field revive")
	for k in [95, 96, 97]:
		party.state.spent = 61
		activate(k)
		check(party.state.spent == 31 and party.bag(1).is_empty(), "field restore " + str(k))
	activate(94)
	check(
		party.state.smoke == 64 and party.state.smoke_source == 94 and party.bag(1).is_empty(), "field smoke"
	)
	for k in [63, 88, 91, 102, 103, 104, 105]:
		var hp: int = party.member(2).hp
		activate(k)
		check(not party.bag(1).is_empty() and party.member(2).hp == hp, "combat only " + str(k))
	for k in [92, 93]:
		app.open_map(app.by_code["02"])
		activate(k)
		check(not field.inn.active and not party.bag(1).is_empty(), "cannot camp inside")
		app.open_map(0)
		party.state.spent = 42
		party.set_troops(2, 15)
		party.set_troops(3, 0)
		var gold: int = party.state.gold
		activate(k)
		check(field.inn.active and party.bag(1).is_empty() and party.member(2).hp == 15, "camp begins")
		var fade := false
		var heal := -1
		for i in 600:
			if not field.inn.active:
				break
			field.advance(1. / 60.0988)
			if field.curtain.color.a >= .99:
				fade = true
			if heal < 0 and party.state.spent == 0:
				heal = field.inn.frame
		check(fade and heal == int(field.inn._rest.heal), "camp fade and recovery timing %d %d" % [k, heal])
		check(
			not field.inn.active and ui.mode == ui.Mode.FIELD and party.member(2).hp == party.maximum(2),
			"camp recovery"
		)
		check(party.member(3).hp == 0 and party.state.gold == gold, "camp neither revives nor charges")


func locations():
	prepare()
	app.open_map(app.by_code["55"])
	cast(51)
	check(
		party.state.spent == 0 and app.history.is_empty() and app.maps[app.index].code == "55",
		"no world exit, no cost"
	)
	field.close()
	for code in ["11", "12", "52", "5D", "02", "1F", "32"]:
		app.open_map(app.by_code[code], true)
		app.history = [[0, Vector2(137.5, 125.5) * 16, Vector2.DOWN]]
		var spent: int = party.state.spent
		cast(51)
		check(
			(
				party.state.spent == spent
				and app.maps[app.index].code == code
				and app.history.size() == 1
				and last_cue() != 0x2a
			),
			"blocked " + code
		)
		field.close()
	for code in ["54", "55", "56", "67", "3D", "P125-27", "P65-5", "V3D-16-25"]:
		app.open_map(app.by_code[code], true)
		app.history = [
			[0, Vector2(137.5, 125.5) * 16, Vector2.DOWN],
			[app.by_code["54"], Vector2(12.5, 1.5) * 16, Vector2.DOWN]
		]
		var spent: int = party.state.spent
		cast(51)
		check(
			party.state.spent == spent + 8 and app.index == 0 and app.history.is_empty(),
			"direct world return " + code
		)
		check(app.pos == Vector2(137.5, 125.5) * 16 and last_cue() == 0x2a, "exact cell " + code)
		check(ui.mode == ui.Mode.FIELD and app.facing[0] == Vector2.DOWN, "facing after retreat " + code)


func exit_cost():
	prepare()
	var price: int = party.spell(51).cost
	check(price == 8, "listed retreat cost")
	var home := Vector2(137.5, 125.5) * 16
	var limit: int = party.capacity()
	for code in ["02", "55"]:
		app.open_map(app.by_code[code])
		# 同一支队伍已有支出，含恰好能施展一次、少一点和没有世界返回记录。
		for test in [[7, true], [8, false], [8, true], [9, true]]:
			var left: int = test[0]
			var exits: bool = code == "55" and left >= price and test[1]
			app.history.clear()
			if test[1]:
				app.history.append([0, home, Vector2.DOWN])
			var path: Array = app.history.duplicate(true)
			var here: Vector2 = app.pos
			party.state.spent = limit - left
			cast(51)
			if exits:
				check(app.index == 0 and app.pos == home and app.history.is_empty(), "exit when affordable")
				check(
					party.available() == left - price and party.state.spent == limit - left + price,
					"charge once on exit"
				)
				app.open_map(app.by_code[code])
			else:
				check(
					app.maps[app.index].code == code and app.pos == here and app.history == path,
					"failed return stays in place"
				)
				check(party.available() == left and party.state.spent == limit - left, "no charge on failure")
				check(field.info == ("谋略值不足" if left < price else "此处无法施展缩地计"), "failure message")
			field.close()


func entrances():
	prepare()
	for row in app.doors.values():
		if row[1] < 1020 or row[1] >= 1380:
			continue
		var map: int = app.by_code[row[2]]
		if not Formation.allows_exit(int(app.maps[map].source)):
			continue
		var label := str(row)
		party.state.spent = 0
		var src := int(row[1] >= 1200)
		app.open_map(src)
		var point := Vector2(row[0] + .5, row[1] - 1020 + .5) * 16
		app.pos = point
		app.step_from = point + Vector2.DOWN * 16
		app.pending = row
		app.facing.fill(Vector2.UP)
		app.arrive(true)
		check(app.index == map and app.history.size() == 1, "enter " + label)
		if int(row[5]) != 0:
			check(app.history[0].size() == 4 and app.history[0][3] == point, "separate exit " + label)
			var saved: Dictionary = field.records.snapshot()
			check(field.records.valid(saved), "valid save " + label)
			var original: Array = saved.retreat
			saved.retreat = [0, 2, 1]
			check(not field.records.valid(saved), "reject malformed retreat " + label)
			saved.retreat = original
			check(field.records.write(14) and field.records.restore(14), "reload " + label)
		cast(51)
		check(
			app.index == src and app.pos == point and app.history.is_empty(),
			"door landing " + label + " vs " + str(app.pos)
		)
		check(party.state.spent == 8 and last_cue() == 0x2a, "door cost " + label)
		doors_checked += 1
	check(doors_checked == 24, "entrance sample size " + str(doors_checked))
	field.records.erase(14)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	field.encounters = false
	field_spells()
	supplies()
	locations()
	exit_cost()
	entrances()
	print("JP FIELD MAGIC checks=", checks, " failures=", failed, " entrances=", doors_checked)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
