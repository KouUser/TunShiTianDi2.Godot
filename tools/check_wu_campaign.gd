extends SceneTree
## 真实输入、门格、对话、过渡和 Battle.step。测试档单独放在 user:// 下，绝不进入玩家记录目录。
const Stage = preload("res://game/wu/wu_stages.gd")
const Army = preload("res://game/state/army.gd")
const Archive = preload("res://game/wu/wu_archive.gd")
const Six = preload("res://game/story/chapter_six.gd")
const DefeatProbe = preload("res://tools/support/defeat_probe.gd")
const TEAM := [18, 11, 70, 123, 8]
const WEAPONS := [59, 66, 76, 66, 59]
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var app
var main
var host
var ui
var wu
var field
var records
var folder: String
var errors := 0
var checks := 0
var old_hashes := {}
var before := ""
var book_hash := ""
var shot_dir := ""
var have_legacy := false
var script_turns := 0
var sailing_ticks := 0
var test_losses := "--loss-paths" in OS.get_cmdline_user_args() or DefeatProbe.enabled()
var dialogue_only := "--dialogue-only" in OS.get_cmdline_user_args() and not DefeatProbe.enabled()
var direct := "--direct" in OS.get_cmdline_user_args()
var test_touch := "--touch-controls" in OS.get_cmdline_user_args()
var losses := {}


func _initialize():
	call_deferred("run")


func check(condition: bool, why: String):
	checks += 1
	if not condition:
		printerr("FAIL ", why)
		errors += 1


func press(key := KEY_Z):
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = key
	host._input(ev)


func select(label: String):
	if ui.mode == ui.Mode.MENU:
		var at: int = ui.title_screen.rows.find(label)
		check(at >= 0, "title missing " + label)
		ui.title_screen.cursor = maxi(0, at)
	else:
		var idx: int = field.current.get("rows", []).find(label)
		check(idx >= 0, "menu missing %s in %s" % [label, field.current.get("rows", [])])
		if idx < 0:
			return
		field.current.pos = idx
	press()


func attach(node):
	host = node
	host.set_process(false)
	host.set_process_input(false)
	ui = host.front
	field = ui.field
	wu = ui.wu
	field.fast_text = true
	field.fast = true


func snap(key: String):
	if wu.active:
		check(not host.caption_label.visible, "no expedition map caption " + key)
	if shot_dir.is_empty():
		return
	host.refresh()
	field.queue_redraw()
	ui.title_screen.queue_redraw()
	for k in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(shot_dir.path_join(key + ".png")) == OK, "shot " + key)


func source() -> Dictionary:
	var army = main.field.army
	main.xuzhou()
	army.reset(true)
	var s: Dictionary = army.state
	s.order = TEAM.duplicate()
	s.reserve = [1]
	s.chapter = 6
	s.flags = {"chapter_six": Six.Step.COMPLETE, "end_done": true, "luoyang_rest": true}
	s.level = 60
	s.advisor = 8
	s.form = 3
	s.tp = 160
	s.spent = 0
	for i in 5:
		var id: int = TEAM[i]
		var wear := [WEAPONS[i], 42, 48, 75].map(func(k): return [k, 1, true])
		wear.append(army.wear_row(81, army.TREASURE))
		s.members[str(id)] = {"hp": army.maximum(id), "bag": [[88, 9, false], [87, 3, false]], "wear": wear}
	main.field.update_walk()
	var sample: Dictionary = records.snapshot().duplicate(true)
	check(records.valid(sample), "valid test party")
	return sample


func prepare_files(sample: Dictionary):
	var old: String = ""
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--old="):
			old = opt.trim_prefix("--old=")
		elif opt.begins_with("--wu-shots="):
			shot_dir = opt.trim_prefix("--wu-shots=")
			DirAccess.make_dir_recursive_absolute(shot_dir)
	have_legacy = not old.is_empty()
	var invalid: Dictionary = sample.duplicate(true)
	invalid.state.flags.chapter_six = Six.Step.EPILOG
	check(records.store_file(records.path(1), invalid), "old epilog")
	invalid.state.flags.chapter_six = Six.Step.COMPLETE
	invalid.state.flags.erase("end_done")
	check(records.store_file(records.path(2), invalid), "old incomplete")
	main.home()
	check(not "挑战模式" in main.title_screen.rows, "main timeline must not unlock early")
	for slot in range(3, 15):
		var r: Dictionary = sample if slot == 9 else invalid
		if slot == 13:
			r = sample.duplicate(true)
			r.state.order = [239, 234, 70, 123, 8]
			r.state.reserve = [1, 18, 11]
			r.state.advisor = 239
			for id in [239, 234]:
				r.state.members[str(id)] = {"hp": 1, "wear": [], "bag": [[88, 3, false]]}
		if old and slot <= 9:
			var path := old.path_join("%02d.sav" % (slot - 2))
			r = records.parse(path)
			check(not r.is_empty(), "read unmodified old slot %d" % slot)
			check(Archive.complete(r.state) == (slot == 9), "only complete legacy slot qualifies")
		check(records.store_file(records.path(slot), r), "write test %d" % slot)
	check(records.store_file(records.path(15), sample), "old clear in last slot")
	for i in range(1, 16):
		old_hashes[i] = FileAccess.get_sha256(records.path(i))
	main.field.army.reset()
	main.xuzhou()
	main.field.s.gold = 438
	main.home()
	check("挑战模式" not in main.title_screen.rows, "no new command for a cleared save")


func load_normal(slot: int, cleared := true, on_field := false):
	if on_field:
		press(KEY_X)
		select("读取")
	else:
		if ui.mode != ui.Mode.MENU:
			main.home()
		select("读取记录")
	check(field.current.id == "slots", "normal slot list")
	field.current.pos = slot - 1
	press()
	select("确定")
	if not cleared:
		check(ui.mode == ui.Mode.FIELD and not is_instance_valid(wu.session), "incomplete record")
		return
	check(
		ui.mode == ui.Mode.TALK and wu.speaking and not is_instance_valid(wu.session), "dialogue before map"
	)
	if wu.speaking:
		music(11, "post-credits save")
		check(
			ui.campaign.code == "9A" and cell() == Vector2i(7, 6) and host.facing[0] == Vector2.UP,
			"Luoyang audience"
		)
		check(
			(
				host.history.size() == 2
				and host.history[0][0] == host.by_code["00"]
				and host.history[1][0] == host.by_code["8C"]
			),
			"palace exit route"
		)
		check(
			host.history[0][1] == Vector2(4600, 1944) and host.history[1][1] == Vector2(376, 152),
			"original city and world entrances"
		)
		check(wu._speakers[0][0] == "刘备" and wu._speakers[0][1] != null, "Liu Bei always opens")
	book_hash = FileAccess.get_sha256(records.collection_path())
	before = str(
		[JSON.stringify(main.field.s), app.index, app.pos, app.history, app.spots, main.field.army.rng.state]
	)


func verify_files():
	for i in old_hashes:
		check(FileAccess.get_sha256(records.path(i)) == old_hashes[i], "unchanged main save %d" % i)
	check(
		FileAccess.get_sha256(records.collection_path()) == book_hash,
		"no challenge officer in main collection"
	)
	check(
		(
			before
			== str(
				[
					JSON.stringify(main.field.s),
					app.index,
					app.pos,
					app.history,
					app.spots,
					main.field.army.rng.state
				]
			)
		),
		"main in-memory progression, map and RNG preserved"
	)


func finish():
	print(
		"WU INTEGRATION ",
		checks,
		" checks, ",
		errors,
		" failures, ",
		script_turns,
		" rounds, ",
		sailing_ticks,
		" sailing frames"
	)
	if is_instance_valid(main.wu.session):
		main.wu.session.queue_free()
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)


func drain():
	for i in 64:
		if ui.mode == ui.Mode.APPROACH:
			for tick in 960:
				if ui.mode != ui.Mode.APPROACH:
					break
				ui.advance(1. / 60.)
			check(ui.mode != ui.Mode.APPROACH, "village departure ends")
		if ui.mode != ui.Mode.TALK:
			return
		press()
	check(false, "dialogue stalled")


func cell() -> Vector2i:
	return Vector2i(host.pos / 16.)


func music(track: int, where: String):
	var bgm = host.bgm
	check(
		(
			bgm.playing
			and not bgm.finale
			and bgm.current_track == track
			and bgm.field_track() == track
			and bgm.stream == bgm.song(track)
		),
		"BGM %s expected %d got %d" % [where, track, bgm.current_track]
	)
	if wu.active:
		check(not app.bgm.playing, "only one music player " + where)
		check(
			(
				[bgm.orchestral, bgm.sfx.stereo, bgm.music_level, bgm.effects_level, bgm.muted]
				== [
					app.bgm.orchestral,
					app.bgm.sfx.stereo,
					app.bgm.music_level,
					app.bgm.effects_level,
					app.bgm.muted
				]
			),
			"keep audio preferences " + where
		)


func go(goal: Vector2i, beside := false):
	var start := cell()
	var via := {start: start}
	var todo := [start]
	var end := Vector2i(-1, -1)
	while todo:
		var here: Vector2i = todo.pop_front()
		if (beside and here.distance_squared_to(goal) == 1) or (not beside and here == goal):
			end = here
			break
		for d in STEPS:
			var q: Vector2i = here + d
			if q in via or host.people.occupied(wu.center(q)):
				continue
			if not (wu.road.can_resume(q) if wu.road.active else wu.town.can_resume(q)):
				continue
			via[q] = here
			todo.append(q)
	if end.x < 0:
		check(false, "unreachable " + str(goal) + " in " + str(wu.chapter.title))
		return
	var path := []
	var spot := end
	while spot != start:
		path.push_front(spot)
		spot = via[spot]
	for q in path:
		host.gate_delay = 0.
		host.walk(Vector2(q - cell()), 8. / 60., 1)
		if cell() != q or host.pos != host.dest:
			check(false, "walk blocked %s -> %s on %s %s" % [cell(), q, wu.chapter.scene, ui.mode])
			return
	if beside and ui.mode == ui.Mode.FIELD:
		var dir := Vector2(goal - end)
		host.gate_delay = 0.
		host.walk(dir, 1. / 60., 1)
		check(host.pos == host.dest, "interact from adjacent tile")
		if ui.mode == ui.Mode.FIELD:
			press()


func visit(slot: int):
	var point := Vector2i(-1, -1)
	for actor in host.people.active:
		if actor.id == slot:
			point = Vector2i(actor.cell / 16.)
	check(point.x >= 0, "missing actor %d" % slot)
	if point.x != -1:
		go(point, true)
	check(ui.mode == ui.Mode.TALK, "NPC %d begin" % slot)


func orders():
	plan_orders()
	field.play_round()
	script_turns += 1


func plan_orders():
	var b = field.fight
	var army = field.army
	var victim: Dictionary = b.live(1)[0]
	var priority := [
		"lu", "fang", "su", "ji", "yu", "meng", "ci", "gan", "ding", "han", "cheng", "huang", "sun", "zhou"
	]
	# 赤壁水战优先击退周瑜、甘宁、黄盖，减少伏兵连续出手的机会。
	if not b.jp_orders and wu.wave == "04":
		priority = ["yu", "gan", "huang", "meng", "han"]
	for key in priority:
		var matches: Array = b.live(1).filter(func(v): return v.wu_id == key)
		if matches:
			victim = matches[0]
			break
	var can_form: bool = not b.jp_orders and b.live(0).size() == 5
	var against_ji: bool = not b.jp_orders and wu.wave.begins_with("07")
	var points: int = army.available()
	var skills: Array = b.tactics()
	for u in b.live(0):
		if b.controlled(u):
			continue
		var cmd: Dictionary = b.choice("hit", victim)
		var k := 0
		var ally := {}
		var cleanse: bool = (
			b.buffs[1].has(32) or not b.live(0).filter(func(f): return b.controlled(f)).is_empty()
		)
		if u.id == 18:
			if cleanse:
				k = 34
			elif can_form and b.city_siege and b.buffs[0].form != 9:
				# 江夏、柴桑攻城时用八卦阵，队首守阵眼。
				k = 30
				ally = b.sides[0][0]
			elif can_form and b.round_no == 1 and wu.wave == "06":
				k = 29
			elif can_form and against_ji and b.round_no == 1 and b.buffs[0].form != 4:
				# 于吉两阵不能休整，以鱼鳞阵和免策计抵御离间。
				k = 25
			elif b.city_siege and b.buffs[0].form == 3:
				k = 21
		if u.id == 8:
			var lowest: Dictionary = b.live(0)[0]
			for a in b.live(0):
				if a.hp * lowest.max_hp < lowest.hp * a.max_hp:
					lowest = a
			if cleanse and (not b.fielded(b.sides[0][0]) or b.controlled(b.sides[0][0])):
				k = 34
			elif b.live(0).filter(func(a): return a.hp * 4 < a.max_hp * 3).size() >= 2:
				k = 20
				ally = b.targets(0, "spell", k).units[-1]
			elif lowest.hp * 2 < lowest.max_hp:
				k = 20
				ally = lowest
			elif against_ji:
				if not b.buffs[0].has(33):
					k = 33
			elif b.buffs[1].form:
				k = 48
		if k and k in skills and b.eligible(k, 0) and points >= army.spell(k).cost:
			points -= army.spell(k).cost
			cmd = b.choice("spell", ally, k)
		elif army.bag_index(u.id, 88) >= 0:
			cmd = b.choice("item", victim, 88)
		b.plans[u.slot] = cmd


func verify_flanks():
	var ids := []
	var cells := []
	for a in host.people.active:
		check(a.id not in ids and a.cell not in cells, "unique soldier")
		ids.append(a.id)
		cells.append(a.cell)
		if a.id in [271, 272]:
			check(a.cell not in host.spots, "safe flanking spot")
	check(271 in ids and 272 in ids, "flanking pair appeared")


func verify_ambush():
	verify_flanks()
	check(host.people.at_cell(wu.center(Vector2i(17, 10))).data.name == "吕蒙", "merchant unveiled")


func test_disguise():
	var image: Image = wu.cast.merchant(host.people).flat.get_image()
	var source_art: Image = host.people.atlas.get_region(Rect2i(0, 19 * 16, 96, 16))
	var shades := {}
	var changed := 0
	for y in 16:
		for x in 96:
			var a := source_art.get_pixel(x, y)
			var b := image.get_pixel(x, y)
			check(a.a == b.a and shades.get(a, b) == b, "FC2 merchant silhouette and palette")
			shades[a] = b
			changed += int(a != b)
	check(changed > 0 and image.get_size() == source_art.get_size(), "white robe original frames")
	for step in STEPS:
		var place: Vector2i = Vector2i(17, 10) + step
		if not wu.town.can_resume(place):
			continue
		go(place)
		wu.town.reveal_ambush()
		verify_ambush()
		wu.town.populate()


func challenge_again(key: String):
	if key == "04":
		check(ui.campaign.ferry.aboard() and not host.party_member_visible(0), "still aboard after defeat")
		press()
	elif key in ["01", "03", "05"]:
		check(wu.road.active and ui.campaign.code == "00", "retry outside " + key)
		check(wu.road.guarded(cell() + Vector2i(host.facing[0])), "retry faces gate " + key)
		press()
	else:
		visit({"02": 269, "ST": 157, "JS": 176, "06": 231, "07A": 211, "07B": 211}[key])
	drain()


func gate_choice(key: String):
	var spot := cell()
	check(wu.road.active and ui.campaign.code == "00", "outside before battle " + key)
	check(ui.mode == ui.Mode.TALK and wu.speaking, "gate intro " + key)
	var intro := "".join(ui.pages).replace("\n", "")
	for word in {"01": ["夷陵城东", "渡船", "三声闷响", "跟我来"], "03": ["薄酒", "酒壶"], "05": ["行刑", "守了半辈子门"]}[key]:
		check(word in intro, "original gate lines " + word)
	await snap(key + "-gate")
	drain()
	select("否")
	drain()
	check(cell() == spot and ui.mode == ui.Mode.FIELD and not wu.progress.victory, "declined outside")
	host.gate_delay = 0.
	host.walk(host.facing[0], 8. / 60., 1)
	check(cell() == spot and ui.mode == ui.Mode.FIELD, "held direction does not challenge twice")
	host.walk(Vector2.ZERO, 1. / 60., 1)
	host.walk(host.facing[0], 1. / 60., 1)
	check(ui.mode == ui.Mode.TALK and cell() == spot, "tap again to attack " + key)
	drain()


func read_battle_speech(event: String) -> String:
	var script := ""
	var count := 0
	var b = field.fight
	while field.current.get("id") == "battle_text" and count < 48:
		check(field.current.extra.event == event and b.story_page, "battle speech phase " + event)
		check(
			field.combat and ui.mode == ui.Mode.COMMAND and not wu.speaking and not ui.box.visible,
			"battle background only"
		)
		check(
			(ui.siege.part == ui.siege.Part.OPENING) == (event == "opening"),
			"before muster or after fighting"
		)
		var lines: PackedStringArray = b.message.split("　")
		check(not b.message.is_empty() and lines.size() <= 3, "battle speech fits battle panel")
		for line in lines:
			check(line.length() <= ui.box.Metrics.COLUMNS, "battle speech width " + line)
		if not b.actor.is_empty():
			check(b.actor.side == 1 if b.actor.has("wu_id") else b.actor.side == 0, "battle portrait side")
		script += b.message.replace("　", "")
		count += 1
		if field.current.has("text_length"):
			press()
		press()
	check(
		count > 0 and count < 48 and not b.story_page and b.actor.is_empty(),
		"finished battle dialogue " + event
	)
	print("WU TEXT ", wu.wave, " ", event, " pages=", count)
	if event != "opening":
		check(field.current.id == "result" and b.done, "dialogue straight to results " + wu.wave)
	return script


func fight(key: String, skip := false, expect_win := true, force_loss := false):
	# --loss-paths 快速归零。--play-losses 逐回合承伤。两种模式均走相同结算及重战。
	if test_losses and expect_win and not losses.has(key):
		await fight(key, skip, false, true)
		if errors:
			return
		if key == "07B":
			check(wu.progress.clues == 3 and not wu.between, "restart from the bowl, not the second duel")
			challenge_again("07A")
			await fight("07A")
			wu.town.update_rain(2.)
		challenge_again(key)
	drain()
	check(field.current.get("id") == "confirm", "challenge " + key)
	if key != "07B":
		field.army.rng.seed = (
			int({"ST": 91001, "06": 91002, "07A": 91012}.get(key, 91000)) if expect_win else 91000
		)
	await snap(key + "-question")
	var site: String = host.maps[host.index].code
	var safe := cell() if key != "07B" else Vector2i(wu.progress.cell[0], wu.progress.cell[1])
	var before_won: int = wu.progress.won
	var before_clues: int = wu.progress.clues
	var before_seen: Array = wu.progress.seen.duplicate()
	select("是")
	var checkpoint: Dictionary = wu.progress.party.state.duplicate(true)
	if key == "01":
		check(
			wu.road.chasing_lu and ui.mode == ui.Mode.APPROACH and not field.combat, "follow Lu before battle"
		)
		for tick in 130:
			if ui.mode != ui.Mode.APPROACH:
				break
			ui.advance(1. / 60.)
		check(
			ui.campaign.code == "41" and ui.mode == ui.Mode.ENCOUNTER and not field.combat,
			"enter city straight into encounter"
		)
		check(cell() == Vector2i(9, 28) and not wu.voyage.ferryboat.visible, "south gate on foot")
		check(not wu.speaking and not ui.box.visible, "no pre-battle city speech")
		await snap("01-lure")
	if key == "02":
		verify_ambush()
		await snap("02-revealed")
	if key == "ST" and not skip:
		for i in 12:
			if host.people.active.any(func(a): return a.id == 271) or ui.mode != ui.Mode.TALK:
				break
			press()
		verify_flanks()
		check(
			host.people.at_cell(wu.center(Vector2i(40, 7))).data.name == "周鲂", "Zhou commands flanking party"
		)
		await snap("ST-reveal")
	if key == "06":
		await snap("06-register")
		for line in ["曹丕", "木牌", "许贡", "白马"]:
			check(line in "".join(ui.pages).replace("\n", ""), "court accusation " + line)
		for i in 6:
			press()
		await snap("06-betrayal")
	if skip and ui.mode == ui.Mode.TALK:
		var at: int = ui.page
		press(KEY_X)
		check(ui.mode == ui.Mode.TALK and ui.page == at, "B keeps encounter speech " + key)
	drain()
	check(ui.mode == ui.Mode.ENCOUNTER, "encounter " + key)
	ui.advance(1.2)
	check(field.combat and field.current.get("id") == "siege", "deploy " + key)
	if not field.combat:
		return
	check(ui.siege.part == ui.siege.Part.OPENING, "battle background before speech " + key)
	ui.advance(2.)
	await snap(key + "-opening")
	if key in ["07A", "07B"]:
		check(field.fight.actor == {"side": 1, "wu_id": "ji"}, "Yu Ji opens battle with portrait " + key)
		check(
			field.fight.sides[1].all(func(unit): return unit.wu_id == "ji"),
			"Yu Ji and shadows share one portrait " + key
		)
	var words := read_battle_speech("opening")
	if key == "01":
		check("两边一齐放火" in words and "中计了" in words, "fire order on battlefield")
	if key == "06":
		check("拔剑" in words, "Sun Quan gives battle order")
	check(ui.siege.part == ui.siege.Part.MUSTER, "muster only after dialogue")
	var b = field.fight
	var expected_jp := (
		OS.has_feature("fc2_jp_rev1")
		or "--jp-rev1" in OS.get_cmdline_user_args()
		or OS.get_environment("FC2_BATTLE_RULES") == "jp-rev1"
	)
	check(b.fixed == 127 and b.jp_orders == expected_jp, "postgame uses selected order rules")
	check((b.enemy_squad == null) == expected_jp, "postgame uses selected enemy AI")
	var siege := key in ["03", "05"]
	check(b.city_siege == siege, "siege targeting " + key)
	check(field.army.db.rules.siege[127] == 255, "shared table unchanged")
	if siege or key in ["01", "02", "06"]:
		var canvas = ui.battlefield
		check(
			(
				canvas.kind == canvas.CITY
				and canvas.light.get_shader_parameter("panorama") == canvas.BACKGROUNDS[canvas.CITY]
			),
			"live city panorama " + key
		)
	if key == "01":
		check(b.near_trees and not b.near_water and ui.battlefield.scenario == "01", "Yiling city tactics")
		check(
			b.field_fire and b.scripted_fire == 0x47 and not ui.battlefield.deck.visible, "active enemy fire"
		)
	else:
		check(b.scripted_fire == -1, "no carryover of Yiling fire " + key)
	if siege:
		check(
			ui.battlefield.kind == ui.battlefield.CITY and b.terrain == b.CITY_TERRAIN, "city terrain " + key
		)
		check(
			not b.near_water and b.rules.siege[127] == b.rules.siege[25] and b.rules.siege[127] < 255,
			"actual city defense " + key
		)
		check(b.hit_threshold(47, 255, 1, 1, 1) == 0, "siege stratagem restrictions")
	else:
		check(b.rules.siege[127] == 255, "no leaked siege defense " + key)
	check(wu.wave == key and b.sides[1].size() == 5, "five enemies")
	for i in 5:
		var foe: Dictionary = b.sides[1][i]
		check(foe.title == wu.cast.waves[key].units[i].name and foe.slot == i, "battle identity")
		if key.begins_with("07"):
			check(foe.strength == 20 and foe.iq == 255 and foe.wu_shadow == (i > 0), "Yu Ji")
			for j in i:
				check(not is_same(foe.status, b.sides[1][j].status), "clone status")
	var surprise := key in ["02", "04"] or (key == "ST" and direct)
	if key in ["ST", "JS"]:
		check(
			ui.campaign.code == "26" and ui.battlefield.kind == ui.battlefield.PLAINS,
			"village field without camp or river"
		)
	if key == "ST":
		check(wu.cast.sheet("fang").poses != null, "Zhou has sword stances")
		check((ui.siege.first_move == field.Battle.Opening.ALLIES) != direct, "counterattack initiative")
		check(b.sides[1][0].wu_id == "fang", "Zhou Fang commands")
	check((ui.siege.first_move == field.Battle.Opening.ENEMIES) == surprise, "ambush")
	ui.advance(2.)
	await snap(key + "-start")
	ui.advance(8.)
	if key == "ST" and not direct:
		check(b.initiative_bonus, "ally opening bonus")
		if field.current.id == "battle_text":
			press()
	if surprise:
		check(field.current.id == "play" and field.current.extra.has("ambush"), "enemy first")
		await snap(key + "-ambush")
	for j in 200:
		if field.current.id != "play":
			break
		ui.advance(10.)
		if b.actor:
			check(b.actor.side == 1, "only enemies act during ambush")
	check(b.round_no == (2 if surprise else 1), "exactly one opening")
	ui.advance(2.)
	await snap(key + "-battle")
	var battle_music := 6 if key == "06" else 0x0d
	check(
		(
			host.bgm.current_track == battle_music
			and host.bgm.playing
			and host.bgm.stream == host.bgm.song(battle_music)
		),
		"battle BGM " + key
	)
	check(host.bgm.stream.loop and host.bgm.in_battle_music(), "looping battle track " + key)
	if key == "01" and expect_win:
		var enhanced: bool = host.bgm.orchestral
		var stereo: bool = host.bgm.sfx.stereo
		var playing = host.bgm.stream
		host.bgm.set_versions(not enhanced, stereo)
		check(
			(
				host.bgm.current_track == 0x0d
				and host.bgm.playing
				and host.bgm.stream != playing
				and host.bgm.stream == host.bgm.song(0x0d)
				and host.bgm.stream.loop
			),
			"alternate music bank keeps East Wu track"
		)
		host.bgm.set_versions(enhanced, stereo)
		check(host.bgm.stream == playing and host.bgm.playing, "restore active version")
	if field.current.id == "battle" and key in ["01", "ST", "07A"]:
		select("部将")
		field.current.pos = b.sides[0].size() + (0 if key == "ST" else 1)
		press()
		check(field.current.id == "inspect", "inspect")
		check(not field.current.extra.has("drops"), "Wu encounters do not award main campaign loot")
		await snap(key + "-inspect")
		press(KEY_X)
		press(KEY_X)
	# 流程检查走真实转场、对话、入阵及结算。到首个指令页才指定胜败，省去重复下令。
	if dialogue_only or (force_loss and not DefeatProbe.enabled()):
		for member in b.sides[1 if expect_win else 0]:
			b.set_hp(member, 0)
		b._check_defeat()
		check(b.ended == ("win" if expect_win else "lose"), "test outcome recognized " + key)
		field.settle()
	var rounds := 0
	var down_recorded := false
	var heard_outcome := false
	for step in 1600:
		if field.current.id == "battle_text" and b.done:
			await snap(key + "-after-fight")
			check(not heard_outcome, "single outcome dialogue " + key)
			read_battle_speech("victory" if expect_win else "loss")
			heard_outcome = true
		if field.current.id == "result":
			break
		if field.current.id == "battle":
			# 败退复归用例都实际防御。于吉首战也不能靠进攻时恰好落败。
			if not expect_win:
				DefeatProbe.defend_round(field)
			else:
				orders()
			rounds += 1
		elif field.current.id != "play":
			check(false, "unexpected page " + str(field.current.id))
			break
		ui.advance(12.)
		if (
			not down_recorded
			and expect_win
			and key in ["07A", "07B"]
			and b.live(1).size() in [1, 2, 3, 4]
			and field.current.id == "battle"
		):
			down_recorded = true
			await snap(key + "-down")
	check(heard_outcome and field.current.id == "result", "result follows outcome dialogue " + key)
	check(
		host.bgm.current_track == (host.bgm.VICTORY if expect_win else host.bgm.DEFEAT),
		"settlement BGM " + key
	)
	print(
		"BATTLE ", key, " ", b.ended, " rounds=", rounds, " result=", b.result, " enemies=", b.live(1).size()
	)
	check((b.ended == "win") == expect_win, "outcome " + key)
	if key == "01":
		check(wu.archive._valid(wu.progress) and not wu.archive.disk_error, "valid river checkpoint")
		check(
			wu.progress.road == ("" if expect_win else "yiling"), "only victory unlocks free movement in city"
		)
	if siege:
		check(wu.archive._valid(wu.progress) and not wu.archive.disk_error, "valid gate checkpoint " + key)
		check((wu.progress.road == "") == expect_win, "victory alone unlocks entry " + key)
		check(ui.campaign.code == "00", "remain outside until settlement " + key)
	if not expect_win and DefeatProbe.enabled():
		check(rounds > 0 and b.defeated(0), "defeat by enemy actions " + key)
		print(
			"DEFEAT ",
			key,
			" round=",
			rounds,
			" survivors=",
			b.live(0).map(func(u): return [u.id, u.hp, u.status.keys()])
		)
	await snap(key + ("-outcome" if expect_win else "-defeat"))
	var ambush := {}
	for actor in host.people.active:
		if actor.data.name in ["陆逊", "韩当", "周泰", "吕蒙", "丁奉", "周鲂", "甘宁"]:
			ambush[actor.id] = [actor.cell, actor.face, actor.data.name]
	press()
	check(not field.combat and not wu.archive.disk_error, "stable after " + key)
	await check_departure(key, expect_win, ambush)
	if expect_win and key not in ["04", "06", "07A", "07B"]:
		check(ui.mode == ui.Mode.FIELD and not wu.speaking, "free movement after settlement " + key)
	if expect_win and key in ["01", "02"]:
		var vacated := Vector2i(9, 25) if key == "01" else Vector2i(17, 10)
		check(
			not host.people.at_cell(wu.center(vacated)) and wu.town.can_resume(vacated),
			"defeated commander vacates town " + key
		)
		check(
			not host.people.active.any(func(a): return a.id in [266, 269]),
			"no defeated commander left in town"
		)
	if siege and expect_win:
		check(ui.campaign.code == wu.chapter.scene and not wu.road.active, "enter after gate victory " + key)
		check(cell() == Vector2i(wu.chapter.entry[0], wu.chapter.entry[1]), "town spawn " + key)
	if expect_win and key == "06":
		var confession := "".join(ui.pages).replace("\n", "")
		for phrase in ["孙策", "就是我孙权", "曹丕", "孙权气绝", "东吴，至此覆亡", "天下一统"]:
			check(phrase in confession, "fall of Wu " + phrase)
		for n in 2:
			press()
		var throne: Vector2 = wu.center(Vector2i(7, 7))
		check(host.people.at_cell(throne) != null, "Sun Quan present for last words")
		await snap("09-confession")
		if test_touch:
			press(KEY_X)
			check(ui.mode == ui.Mode.TALK and host.people.at_cell(throne) != null, "B keeps last words")
		for page in 48:
			if ui.mode != ui.Mode.TALK or "气绝" in ui.pages[ui.page].replace("\n", ""):
				break
			press()
		check(ui.mode == ui.Mode.TALK and "气绝" in ui.pages[ui.page].replace("\n", ""), "last moment")
		await snap("09-death")
		check(not host.people.at_cell(throne), "Sun Quan gone when sword drops")
	if not expect_win or key != "07B":
		var normal_map: int = 9 if key in ["ST", "JS"] else 7
		if (key == "01" or siege) and not expect_win:
			normal_map = 2
		music(18 if key == "04" else (11 if key == "06" else normal_map), "after " + key)
	drain()
	if not expect_win:
		check(b.ended == "lose" and ui.mode == ui.Mode.FIELD, "loss returns control " + key)
		check(
			host.maps[host.index].code == site and cell() == safe and host.pos == host.dest,
			"recovery cell " + key
		)
		check(
			(
				(wu.road.can_resume(cell()) if wu.road.active else wu.town.can_resume(cell()))
				and not host.people.occupied(host.pos)
			),
			"walkable recovery " + key
		)
		check(
			not wu.between and before_won == wu.progress.won and before_clues == wu.progress.clues,
			"no lost clues or extra wins " + key
		)
		check(wu.progress.seen == before_seen and not wu.progress.rain, "no false discovery " + key)
		for k in ["order", "reserve", "members", "form", "advisor", "spent", "gold", "armory"]:
			check(field.s[k] == checkpoint[k], "restore " + key + " " + k)
		losses[key] = [site, safe.x, safe.y]
		await snap(key + "-returned")
		print(
			"WU RECOVERY ",
			key,
			" ",
			losses[key],
			" party=",
			field.s.order,
			" boat=",
			ui.campaign.ferry.aboard()
		)
		verify_files()


func check_departure(key: String, won: bool, ambush: Dictionary):
	const Exit = preload("res://game/world/story_exit.gd")
	var walk = ui.campaign.walk_scene
	var cast_ids := {"02": [269, 271, 272], "ST": [157, 271, 272]}
	if not won or not cast_ids.has(key):
		check(not walk.active and ui.mode != ui.Mode.APPROACH, "no map rout " + key)
		if won and key in ["01", "03", "05"]:
			check(ui.mode == ui.Mode.FIELD and not ui.battlefield.visible, "immediate field control " + key)
			if key == "01":
				check(
					not host.people.active.any(func(a): return a.id in [266, 267, 268]),
					"no Yiling chase after the fire"
				)
			await snap(key + "-map-clear")
			if key == "03":
				var origin: Vector2 = host.pos
				check(host.caption_label.text.is_empty(), "no stale caption at Jiangxia gate")
				press(KEY_X)
				check(
					field.current.get("id") == "root" and wu.objective() == "出南门去江夏渡",
					"Jiangxia directions in menu"
				)
				await snap("03-march-menu")
				press(KEY_X)
				check(
					ui.mode == ui.Mode.FIELD and host.pos == origin and not host.caption_label.visible,
					"close menu to clear map"
				)
		return
	var anchor: Vector2 = host.pos
	var saved := str(wu.progress)
	var rng_state: int = field.army.rng.state
	var actors := []
	var routes := []
	check(
		ui.mode == ui.Mode.APPROACH and not ui.battlefield.visible, "return to town before departure " + key
	)
	check(walk.paths.size() == 3 and walk.active, "only three visible ambushers " + key)
	for path in walk.paths:
		var actor = path[0]
		actors.append(actor)
		routes.append([actor.data.name, path[1], path[2]])
		check(path[4] and actor.id in cast_ids[key] and actor.exiting, "ambusher leaves " + key)
		check(
			ambush.get(actor.id) == [actor.cell, actor.face, actor.data.name],
			"ambusher starts where seen " + key
		)
		var tile := Vector2i(actor.cell / 16.)
		for direction in path[1]:
			tile += Exit.DELTA[direction]
			var p: Vector2 = wu.center(tile)
			if host.in_bounds(p):
				check(host.valid(p) and host.grid.get_pixelv(tile).g8 != 8, "walkable %s %s" % [key, tile])
			check(p != anchor, "avoid player " + key)
		check(Exit.outside(host, tile), "final sprite outside view %s %s" % [key, tile])
	print("WU MAP EXIT ", key, " frames=", walk.end_tick, " ", routes)
	press()
	press(KEY_X)
	check(ui.mode == ui.Mode.APPROACH and walk.active and not walk.ticks, "map exit not interrupted")
	for tick in walk.end_tick:
		if tick in [0, 24, 48, 72, 96, 120, 144, 168]:
			await snap(key + "-map-run-" + str(tick))
		for actor in actors:
			if actor in host.people.active:
				for other in host.people.active:
					if actor != other and actor.at.distance_squared_to(other.at) < 12. * 12.:
						check(false, "crowded %s %s %s %s" % [key, actor.id, other.id, tick])
		ui.advance(1. / 60.)
	check(
		not walk.active and ui.mode == ui.Mode.FIELD and host.pos == anchor,
		"restore control without moving " + key
	)
	check(not host.people.active.any(func(a): return a.id in cast_ids[key]), "no ghost ambusher " + key)
	check(
		saved == str(wu.progress) and rng_state == field.army.rng.state,
		"departure does not change save or RNG"
	)
	await snap(key + "-map-clear")


func south_exit(scene: String, spot: Vector2i, route: String):
	check(ui.campaign.code == scene and ui.mode == ui.Mode.FIELD, "still in " + scene)
	go(spot)
	host.gate_delay = 0.
	host.walk(Vector2.DOWN, 8. / 60., 1)
	check(wu.road.key == route and ui.mode == ui.Mode.FIELD, "south exit to " + route)
	if wu.road.key != route:
		return
	check(cell() == wu.road.leg.start, "correct exit location " + route)
	music(7 if route == "luoyang" else 2, "exit " + route)


func march(key: String, distance: int, stop := -1):
	check(wu.road.key == key and ui.mode == ui.Mode.FIELD, "on road " + key)
	if errors:
		return
	var from := cell()
	var count := 0
	var fork: Vector2i = wu.road.leg.goal
	music(2, "field " + key)
	while wu.road.key == key and ui.mode == ui.Mode.FIELD and count < 300:
		var here := cell()
		var next: Vector2i = wu.road.directions.get(here, Vector2i.ZERO)
		if next not in STEPS:
			check(false, "missing direction at %s on %s" % [here, key])
			return
		check(wu.road.HEADINGS[next] in wu.objective(), "direction remains in march menu")
		check(not host.caption_label.visible, "no overworld direction overlay " + key)
		host.gate_delay = 0.
		var prev: Vector2 = host.pos
		if here + next == fork and key in ["yiling", "jiangxia", "chaisang"]:
			host.walk(Vector2(next), 8. / 60., 1)
			check(
				cell() == here and host.pos == host.dest and ui.mode == ui.Mode.TALK,
				"gate blocks entry " + key
			)
			check(count + 1 == distance, "siege distance " + key)
			music(2, "outside " + key)
			return
		host.walk(Vector2(next), 7. / 60., 1)
		check(host.pos == prev + Vector2(next) * 14., "two pixels/frame " + key)
		host.walk(Vector2(next), 1. / 60., 1)
		count += 1
		if here + next == fork:
			break
		check(host.pos == prev + Vector2(next) * 16. and host.pos == host.dest, "walk one cell " + key)
		check(ui.campaign.code == "00" and host.grid.get_pixelv(cell()).g8 != 10, "dry ground " + key)
		if count == stop or errors:
			return
	print(
		"WALK ",
		key,
		" ",
		from,
		" -> ",
		fork,
		" steps=",
		count,
		" map=",
		ui.campaign.code,
		" music=",
		host.bgm.current_track
	)
	check(count == distance, "road length " + key)
	if ui.mode == ui.Mode.SAIL:
		check(cell() == fork and ui.campaign.ferry.embarking, "board at exact pier")
	else:
		check(ui.mode == ui.Mode.FIELD and not wu.speaking, "quiet arrival " + key)
		if key == "dongcun":
			check(wu.road.key == "east_in" and ui.campaign.code == "26", "village on foot")
		else:
			check(not wu.road.active and ui.campaign.code == wu.chapter.scene, "enter next town on foot")
		music(9 if key == "dongcun" else 7, "arrived " + key)
		drain()


func sailing(key: String, landing: Vector2i):
	check(ui.mode == ui.Mode.SAIL, "automatic sailing " + key)
	var moved := 0
	var crossings := 0
	var previous: Vector2 = host.pos
	var heard_ship := false
	var lu = host.people.at_cell(wu.center(wu.road.YILING_BANK)) if key == "mengjin" else null
	for frame in 4200:
		if ui.mode != ui.Mode.SAIL or errors:
			break
		ui.advance(1. / 60.)
		var ferry = ui.campaign.ferry
		check(ui.campaign.code == "00" and not host.fleet.visible, "open river only")
		if host.pos.distance_to(previous) > 2.001:
			crossings += 1
			check(
				key in ["mengjin", "homeward"] and ferry.portal_left > 0 and ui.shade.color.a == 1.,
				"river cut only during blackout"
			)
			if key == "homeward":
				check(
					previous == wu.center(Vector2i(304, 202)) and cell() == Vector2i(280, 76),
					"Chaisang to Mengjin water"
				)
			else:
				check(
					previous == wu.center(Vector2i(280, 76)) and cell() == Vector2i(209, 257),
					"Mengjin to Yiling water"
				)
		if host.pos != previous:
			moved += 1
		previous = host.pos
		if ferry.aboard():
			check(host.grid.get_pixelv(cell()).g8 == 10, "water " + str(cell()))
			if not heard_ship:
				music(18, "aboard " + key)
				heard_ship = true
			if not ferry.portal_left:
				check(host.bgm.current_track == 18, "ship song " + key)
		if frame == (274 if key == "mengjin" else 170):
			if key == "mengjin":
				check(
					lu and lu.id == wu.road.LU_XUN and wu.voyage.ferryboat.visible,
					"Lu and captive boat visible on approach"
				)
				check(
					ferry.aboard() and (not wu.voyage.transport or not wu.voyage.transport.visible),
					"single arrival ship before landing"
				)
			await snap("sail-" + key)
	sailing_ticks += moved
	print("SAIL ", key, " ", moved, " frames, ", cell(), " mode ", ui.mode, " music=", host.bgm.current_track)
	check(heard_ship and moved > 190 and ui.mode != ui.Mode.SAIL, "automatic arrival")
	check(crossings == (1 if key in ["mengjin", "homeward"] else 0), "river crossings " + key)
	check(cell() == landing and host.pos == wu.center(landing), "landing " + key)
	if key == "mengjin":
		check(
			host.grid.get_pixelv(landing) == host.grid.get_pixel(125, 168),
			"original west bank pier and terrain"
		)
		check(
			host.grid.get_pixelv(landing + Vector2i.RIGHT).g8 == 10 and host.facing[0] == Vector2.LEFT,
			"walk west from boat"
		)
		check(lu and host.people.at_cell(wu.center(wu.road.YILING_BANK)) == lu, "same Lu after landing")
		check(
			wu.voyage.transport.visible and wu.voyage.ferryboat.visible and not ui.campaign.ferry.visible,
			"two distinct moored ships"
		)
	elif key != "chibi":
		var ports = ui.campaign.ferry.db.shore
		check(
			ports.any(func(p): return Vector2i(p[0], p[1]) == landing),
			"only land at an existing ferry " + key
		)
		check(host.grid.get_pixelv(landing).r8 == 0x41, "visible quay " + key)
	if key == "homeward":
		check(
			not ui.campaign.ferry.aboard() and not ui.campaign.ferry.sailing,
			"party on Mengjin shore before reporting"
		)
		return
	music(18 if key == "chibi" else 2, "landing " + key)
	if key != "chibi":
		check(ui.mode == ui.Mode.FIELD and not wu.speaking and not ui.box.visible, "silent landing " + key)
		if key in ["fan", "chaisang"]:
			await snap(key + "-landing")
	drain()


func from_luoyang():
	south_exit("9A", Vector2i(7, 29), "luoyang")
	await snap("road-luoyang")
	south_exit("8C", Vector2i(23, 43), "mengjin")
	await snap("road-mengjin")
	march("mengjin", 39)
	await sailing("mengjin", Vector2i(198, 257))
	check(wu.road.key == "yiling" and wu.progress.stage == 1, "one ship straight to Yiling")
	if errors:
		return
	await snap("yiling-landing")
	march("yiling", 3, 1)
	var spot := cell()
	var facing: Vector2 = host.facing[0]
	close_book()
	await process_frame
	resume_book()
	check(wu.road.key == "yiling" and cell() == spot and host.facing[0] == facing, "resume on Yiling bank")
	check(host.grid.get_pixel(198, 257).r8 == 0x40, "Yiling pier survives resume")
	march("yiling", 2)
	check(wu.progress.stage == 1 and ui.campaign.code == "00" and wu.road.key == "yiling", "outside Yiling")
	check(cell() == Vector2i(197, 258) and not wu.progress.victory, "standing on the riverbank")
	check(wu.voyage.ferryboat.visible and not ui.campaign.ferry.aboard(), "moored boat, party on foot")
	check(host.grid.get_pixelv(wu.road.YILING_BANK + Vector2i.RIGHT).g8 == 10, "boat on open water")
	check(host.people.at_cell(wu.center(wu.road.YILING_BANK)).id == 266, "Lu Xun guards boat")
	check(not wu.road.directions.has(wu.road.YILING), "no detour into city before victory")


func close_book():
	press(KEY_X)
	select("回朝")
	var voice: int = app.sfx._turn
	select("回朝")
	attach(app)
	check(app.sfx._turn == (voice + 1) % app.sfx.VOICES and app.sfx.players[voice].stream == app.sfx.clip(0x36),
		"return save plays on the main scene")
	check(main.mode == main.Mode.FIELD, "return to original location")
	music(11, "back at court")
	if test_touch:
		check(
			(
				main.touch.visible
				and main.touch._pad.cross == (main.field.touch_style == main.field.Options.TouchStyle.CROSS)
			),
			"one matching pad on return"
		)
		check(main.touch._fingers.is_empty() and main.touch._down == 0, "return without held keys")
	verify_files()


func depart():
	check(
		field.current.get("id") == "confirm" and not is_instance_valid(main.wu.session),
		"offer before sailing"
	)
	if test_touch:
		field.current.pos = field.current.rows.find("是")
		var tap := InputEventScreenTouch.new()
		tap.index = 8
		tap.pressed = true
		tap.position = ui.touch._center(ui.touch._keys[ui.touch.A])
		check(ui.touch.capture(tap), "confirm expedition by touch")
	else:
		select("是")
	check(is_instance_valid(main.wu.session), "accepted departure")
	if is_instance_valid(main.wu.session):
		var child = main.wu.session
		var parent = main.host
		check(
			(
				child.front.field.chinese.language == main.field.chinese.language
				and child.front.field.fight.jp_orders == main.field.fight.jp_orders
			),
			"same language and independent battle rule selection"
		)
		check(
			child.map_library != parent.map_library and child.map_library.images == parent.map_library.images,
			"shared original maps, independent layouts"
		)
		check(
			child.map_library.textures == parent.map_library.textures and child.grid != parent.grid,
			"shared textures and isolated live grid"
		)
		check(
			(
				child.bgm != parent.bgm
				and is_same(child.bgm.original, parent.bgm.original)
				and is_same(child.bgm.enhanced, parent.bgm.enhanced)
			),
			"shared audio cache, distinct players"
		)
		check(
			(
				child.front.field.remember == main.field.remember
				and child.front.field.mapping == main.field.mapping
				and not is_same(child.front.field.mapping, main.field.mapping)
			),
			"current controls copied without aliasing"
		)
		check(
			(
				child.front.field.prefs.is_empty()
				and child.front.field.records.folder != main.field.records.folder
			),
			"read-only main preferences and saves"
		)
	if test_touch and is_instance_valid(main.wu.session):
		var other = main.wu.session.front
		main.refresh_touch()
		check(not main.touch.visible and not main.touch._pad.is_visible_in_tree(), "no duplicate main pad")
		check(main.touch._fingers.is_empty() and main.touch._down == 0, "expedition releases main key")
		check(
			(
				other.touch.visible
				and other.touch._pad.cross == (main.field.touch_style == main.field.Options.TouchStyle.CROSS)
			),
			"match direction style"
		)
		check(other.touch.swapped == main.field.swap_touch_ab, "match AB layout")
		check(other.field.chinese.language == main.field.chinese.language, "match current language")
		check(other.touch._fingers.is_empty() and other.touch._down == 0, "no tap forwarded to new scene")


func resume_book(slot := 15):
	load_normal(slot)
	drain()
	depart()
	attach(main.wu.session)
	check(ui.mode == ui.Mode.FIELD and wu.active, "resume")


func cross_edge(tile: Vector2i, direction: Vector2):
	go(tile)
	host.gate_delay = 0.
	host.walk(direction, 8. / 60., 1)


func read_orders():
	go(Vector2i(29, 5), true)
	check(ui.mode == ui.Mode.TALK, "investigate the well")
	drain()


func sail_home(rain: bool):
	check(
		wu.progress.rain == rain and ui.campaign.code == "37" and not wu.between,
		"ready to sail from Chaisang"
	)
	south_exit("37", Vector2i(24, 43), "homeward")
	if errors:
		return
	check(wu.road.moored_port() == 5 and wu.road.leg.goal == Vector2i(304, 218), "Chaisang quay only")
	march("homeward", 17, 3)
	var before := cell()
	close_book()
	await process_frame
	resume_book()
	check(wu.road.key == "homeward" and cell() == before, "resume return trip on foot")
	var first: Vector2i = wu.road.directions[wu.road.CHAISANG]
	cross_edge(wu.road.CHAISANG + first, -Vector2(first))
	check(ui.campaign.code == "37" and cell() == Vector2i(24, 43), "turn back into market before boarding")
	south_exit("37", Vector2i(24, 43), "homeward")
	march("homeward", 17)
	if errors:
		return
	await sailing("homeward", Vector2i(280, 91))
	attach(app)
	check(ui.campaign.code == "9A" and ui.mode == ui.Mode.TALK and wu.speaking, "fleet reports at Luoyang")
	var speech := "".join(ui.pages).replace("\n", "")
	check(
		ui.pages.size() == 24 and wu._speakers.size() == 24,
		"19 audience pages plus poem title and four stanzas"
	)
	check(
		(
			speech.find("曹魏") >= 0
			and speech.find("曹魏") < speech.find("平定了东吴")
			and speech.find("平定了东吴") < speech.find("真正的天下一统")
		),
		"Wei before Wu"
	)
	check(
		not speech.contains("{self}") and speech.contains("施行仁政") and speech.contains("洗耳恭听"),
		"translated court exchange"
	)
	if ui.pages.size() == 24 and wu._speakers.size() == 24:
		for i in 24:
			var speaker := "旁白" if i >= 16 else ("诸葛亮" if i in range(6, 13) else "刘备")
			check(
				wu._speakers[i][0] == speaker and (wu._speakers[i][1] != null) == (i < 16),
				"epilogue portrait %d" % i
			)
		check(ui.pages[17] == ui.pages[18] and ui.pages[17] == "刘备大人万岁！\n孔明先生万岁！", "both cheers")
		check(ui.pages[19].contains("杨慎") and ui.pages[19].contains("临江仙"), "poem credit")
		check(
			(
				"".join(ui.pages.slice(20)).replace("\n", "")
				== "滚滚长江东逝水，浪花淘尽英雄。是非成败转头空。青山依旧在，几度夕阳红。白发渔樵江渚上，惯看秋月春风。一壶浊酒喜相逢。古今多少事，都付笑谈中。"
			),
			"entire poem before credits"
		)
	music(11, "return to Luoyang")
	await snap("10A-rain-palace" if rain else "09C-plain-palace")
	if test_touch:
		check(
			ui.touch.visible and ui.touch._pad.cross and ui.touch.swapped, "cross and AB restored in Luoyang"
		)
	drain()
	check(
		ui.mode == ui.Mode.ENDING and host.bgm.finale and not is_instance_valid(wu.session),
		"credits after Wu"
	)
	ui.advance((ui.ending.data.end + ui.ending.data.wait - 180.) / 60.)
	check(ui.ending.visible and ui.ending.title.visible, "final staff card")
	ui.advance(4.)
	check(ui.mode == ui.Mode.TITLE and not host.bgm.finale and not ui.ending.visible, "finish at title")
	verify_files()
	await process_frame
	resume_book()
	check(
		wu.progress.rain == rain and ui.campaign.code == "37" and wu.road.key.is_empty(),
		"revisit market without boarding loop"
	)


func check_east():
	check(wu.town.needs_east() and not host.people.at_cell(wu.center(Vector2i(21, 9))), "no premature envoy")
	cross_edge(Vector2i(22, 9), Vector2.UP)
	check(
		ui.mode == ui.Mode.FIELD and cell() == Vector2i(22, 9) and wu.progress.stage == Stage.CHAISANG,
		"rear guard before palace"
	)
	drain()
	for id in [210, 211, 213]:
		visit(id)
		var local_name: String = {210: "药铺伙计", 211: "补网人", 213: "守桥人"}[id]
		check(wu._speakers[0][0] == local_name, "town speaker " + local_name)
		drain()
	south_exit("37", Vector2i(24, 43), "dongcun")
	march("dongcun", 65)
	if errors:
		return
	check(wu.road.key == "east_in" and cell() == Vector2i(16, 7), "village west entrance")
	await snap("east-arrival")
	read_orders()
	check(wu.progress.intel == Stage.Intel.NONE, "no discovery before carter")
	cross_edge(Vector2i(47, 7), Vector2.RIGHT)
	check(
		ui.mode == ui.Mode.FIELD and wu.road.in_village() and cell() == Vector2i(47, 7),
		"see Zhou before leaving"
	)
	visit(159)
	check("周太守就在井旁" in "".join(ui.pages).replace("\n", ""), "villager gives directions")
	drain()
	visit(157)
	check("断发为誓" in "".join(ui.pages).replace("\n", ""), "hair oath in campaign")
	var magistrate = host.people.at_cell(wu.center(Vector2i(32, 6)))
	check(magistrate and magistrate.sheet.flat == wu.cast.sheet("fang_bound").flat, "before oath, hair bound")
	check(ui.portrait.texture == wu.cast.portrait("fang_bound"), "hairpin portrait")
	await snap("east-zhou")
	for idx in 30:
		if ui.mode != ui.Mode.TALK or "割断" in ui.pages[ui.page].replace("\n", ""):
			break
		press()
	check(magistrate.sheet.flat == wu.cast.sheet("fang").flat, "cut hair in village")
	await snap("east-sword")
	if test_touch:
		press(KEY_X)
	else:
		for idx in 3:
			if "断发为誓" in ui.pages[ui.page].replace("\n", ""):
				break
			press()
		check(ui.portrait.texture == wu.cast.portrait("fang"), "after oath, hair cut")
		await snap("east-sworn")
	drain()
	check(
		wu.progress.oath and host.people.at_cell(wu.center(Vector2i(40, 7))) == magistrate,
		"same Zhou waits east of well"
	)
	check(
		(
			ui.campaign.code == "26"
			and wu.road.key == "east_in"
			and magistrate.sheet.flat == wu.cast.sheet("fang").flat
		),
		"white scarf at east house"
	)
	await snap("east-meeting")
	if not direct:
		visit(156)
		drain()
		check(wu.progress.intel == Stage.Intel.TIP, "carter clue")
		go(Vector2i(29, 5), true)
		check("夹石军令" in "".join(ui.pages).replace("\n", ""), "look in well")
		await snap("east-well")
		for i in 10:
			if "夹石军令" in ui.pages[ui.page].replace("\n", ""):
				break
			press()
		check(ui.box._page.marked, "letter is a key item")
		await snap("east-found")
		drain()
		read_orders()
		check(wu.progress.intel == Stage.Intel.ORDER, "cannot collect twice")
		visit(158)
		drain()
		select("否")
		drain()
		check(wu.progress.intel == Stage.Intel.ORDER, "decline keeps letter")
		close_book()
		await process_frame
		resume_book()
		check(wu.progress.intel == Stage.Intel.ORDER and wu.progress.oath, "letter restored")
		visit(158)
		drain()
		check(ui.box._page.marked, "order handoff uses key item ink")
		await snap("east-order")
		select("是")
		drain()
		check(Stage.warned(wu.progress), "guard pass")
		check(not host.people.active.any(func(a): return a.id == 158), "scout leaves")
	cross_edge(Vector2i(47, 7), Vector2.RIGHT)
	drain()
	check(
		wu.road.key == "east_in" and cell() == Vector2i(47, 7) and ui.campaign.code == "26",
		"no camp east of village"
	)
	if errors:
		return
	visit(157)
	drain()
	await snap("shiting-question")
	select("否")
	drain()
	check(not field.combat and not wu.progress.victory and wu.road.key == "east_in", "may still investigate")
	visit(157)
	var east := cell()
	await fight("ST")
	if errors:
		return
	check("fang" in wu.progress.seen, "Zhou entered in register")
	check(Stage.passed_east(wu.progress) == (not direct), "pass seizure only with orders")
	check(ui.campaign.code == "26" and cell() == east, "stay beside blue house after victory")
	check(not host.people.active.any(func(a): return a.id in [157, 271, 272]), "ambush party left village")
	await snap("east-cleared")
	close_book()
	await process_frame
	resume_book()
	check(
		cell() == east and ui.campaign.code == "26" and Stage.warned(wu.progress) != direct,
		"same village checkpoint"
	)
	check(not host.people.active.any(func(a): return a.id == 157), "Zhou gone after reload")
	if direct:
		check(wu.road.key == "east_guard" and ui.campaign.code == "26", "hard route holds the west exit")
		cross_edge(Vector2i(16, 7), Vector2.LEFT)
		check(
			wu.progress.stage == Stage.JIASHI and ui.mode == ui.Mode.FIELD and cell() == Vector2i(16, 7),
			"blocked until fought"
		)
		drain()
		visit(176)
		var west := cell()
		await snap("jiashi-guard")
		await fight("JS")
		if errors:
			return
		check(
			cell() == west and ui.campaign.code == "26" and ui.mode == ui.Mode.FIELD,
			"same west road after victory"
		)
	else:
		check(
			not host.people.active.any(func(a): return a.id == 176), "counterattack already secured the road"
		)
	check(wu.road.key == "east_back" and ui.campaign.code == "26", "return via village")
	for id in [161, 159, 156]:
		visit(id)
		if id == 161:
			check("从西口回柴桑" in "".join(ui.pages).replace("\n", ""), "woodcutter gives return route")
		check(wu._speakers[0][0] != "军士", "villagers have individual news")
		drain()
	close_book()
	await process_frame
	resume_book()
	check(wu.road.key == "east_back" and Stage.passed_east(wu.progress), "village checkpoint")
	cross_edge(Vector2i(16, 7), Vector2.LEFT)
	march("huichai", 65)
	check(wu.progress.stage == Stage.CHAISANG and wu.progress.victory, "back in Chaisang")
	print(
		"SHITING ",
		"strong assault" if direct else "counterattack",
		" intel=",
		wu.progress.intel,
		" through=",
		wu.progress.won
	)


func use_old_river_record():
	# 老版本没有 road 字段，允许玩家自行行船并把位置存在江面。
	var side = main.wu.archive
	var disk: String = side._file(side._serial)
	var record: Dictionary = Army.integers(JSON.parse_string(Archive.Records._payload(disk).body))
	check(record.data.stage == 4 and not record.data.victory, "river fixture")
	record.version = 1
	record.data.erase("road")
	record.data.erase("oath")
	record.data.erase("intel")
	record.data.cell = [302, 188, 1, 0]
	var upgraded: Dictionary = record.data.duplicate(true)
	check(Archive._upgrade(upgraded) and side._valid(upgraded), "load legacy river save")
	var invalid: Dictionary = upgraded.duplicate()
	invalid.road = "mengjin"
	check(not side._valid(invalid), "reject mismatched road and stage")
	invalid.road = "missing"
	check(not side._valid(invalid), "reject unknown road")
	var body := JSON.stringify(record)
	var out := FileAccess.open(disk, FileAccess.WRITE)
	out.store_line(body.sha256_text())
	out.store_string(body)
	out.close()


# 在隔离槽测试旧主档、原生备份、当前灭吴节点损坏、换槽和取消读档。
func test_old():
	if have_legacy:
		for i in range(3, 9):
			load_normal(i, false)
			check(not FileAccess.file_exists(records.path(i) + ".wu.a"), "no side record until clear")
	main.home()
	select("读取记录")
	field.current.pos = 8
	press()
	select("取消")
	press(KEY_X)
	check(not wu.speaking and not is_instance_valid(main.wu.session), "cancel normal load")
	press(KEY_X)
	check(ui.mode == ui.Mode.FIELD and not wu.speaking, "ordinary resume never launches Wu")
	load_normal(9, true, true)
	check(host.people.at_cell(Vector2(120, 88)) != null, "Liu Bei on original square")
	check(wu.progress.party.is_empty(), "first visit")
	await snap("00-legacy")
	var report := "".join(ui.pages).replace("\n", "")
	for clue in ["背盟", "夷陵", "曹丕", "孙策遇刺", "再取江东"]:
		check(clue in report, "opening: " + clue)
	press()
	await snap("00-attack")
	drain()
	depart()
	attach(main.wu.session)
	drain()
	check(wu.progress.stage == 1 and wu.progress.won == 0, "first chapter only")
	check(wu.road.key == "hall" and cell() == Vector2i(7, 6), "start on original audience tile")
	music(11, "legacy audience")
	var real: Dictionary = records.read(9).state
	check(field.s.level == real.level and field.s.order == real.order, "exact party on old record")
	check(field.s.gold == real.gold and field.s.xp == real.xp, "no progression granted")
	var entry := cell()
	visit(479)
	drain()
	var stop := cell()
	check(stop != entry, "walk before close")
	close_book()
	await process_frame
	var disk: String = records.path(9)
	var clean := FileAccess.get_file_as_bytes(disk)
	var tmp := FileAccess.open(disk + ".bak", FileAccess.WRITE)
	tmp.store_buffer(clean)
	tmp.close()
	tmp = FileAccess.open(disk, FileAccess.WRITE)
	tmp.store_string("interrupted main save")
	tmp.close()
	check(records.read(9).get("from_backup", false), "offered backup")
	load_normal(9)
	check(wu.progress.cell.slice(0, 2) == [stop.x, stop.y], "same record loaded via .bak")
	tmp = FileAccess.open(disk, FileAccess.WRITE)
	tmp.store_buffer(clean)
	tmp.close()
	drain()
	depart()
	attach(main.wu.session)
	check(cell() == stop and ui.mode == ui.Mode.FIELD, "backup resume")
	close_book()
	await process_frame
	tmp = FileAccess.open(disk + ".wu.b", FileAccess.WRITE)
	tmp.store_string("interrupted march")
	tmp.close()
	load_normal(9)
	check(wu.archive._serial == 3 and wu.progress.stage == 1, "recover last good node")
	drain()
	depart()
	attach(main.wu.session)
	close_book()
	await process_frame
	# 同槽换一份完成记录时，不能继承之前的行军坐标或阵容。
	var alternate: Dictionary = records.read(9)
	alternate.state.gold = 1 if alternate.state.gold != 1 else 2
	check(records.store_file(disk, alternate), "replacement fixture")
	load_normal(9)
	check(wu.progress.party.is_empty() and wu.archive._serial == 0, "ignore unrelated journey")
	tmp = FileAccess.open(disk, FileAccess.WRITE)
	tmp.store_buffer(clean)
	tmp.close()
	drain()
	depart()
	attach(main.wu.session)
	drain()
	close_book()
	await process_frame
	load_normal(13)
	drain()
	depart()
	attach(main.wu.session)
	check(field.s.order == [70, 123, 8] and field.s.advisor == 0, "no mirror or inactive advisor")
	for id in [239, 234]:
		check(id in field.s.reserve and field.army.bag(id) == [[88, 3, false]], "guest keeps supplies")
		check(id not in wu.menu.available(field.s), "cannot recruit mirror")
	drain()
	press(KEY_X)
	select("编成")
	select("调入部将")
	select("姜维")
	press(KEY_X)
	press(KEY_X)
	check(18 in field.s.order, "temporary reinforcement")
	close_book()
	await process_frame
	check(239 in main.field.s.order and 234 in main.field.s.order, "main guests restored")
	print("OLD normal slots=", 7 if have_legacy else 1, " level=", real.level, " clear party=", real.order)


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	attach(app)
	main = ui
	if "--hant" in OS.get_cmdline_user_args():
		field.chinese.select(field.chinese.TRADITIONAL)
		ui.refresh_language()
	records = field.records
	folder = "user://check_wu_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	records.folder = folder
	main.wu.archive.enabled = true
	prepare_files(source())
	await snap("00-menu")
	load_normal(1, false)
	load_normal(2, false)
	await test_old()
	if errors:
		await finish()
		return
	load_normal(15)
	if test_touch:
		host.bgm.set_versions(true, true)
		host.bgm.set_levels(63, 71)
		field.touch_style = field.Options.TouchStyle.CROSS
		field.swap_touch_ab = true
		field.chinese.select(field.chinese.TRADITIONAL)
		ui.refresh_touch()
		ui.refresh_language()
	check(wu.progress.party.is_empty(), "slot 15 starts independently")
	await snap("01-liubei")
	drain()
	select("否")
	drain()
	check(
		ui.mode == ui.Mode.FIELD and not is_instance_valid(main.wu.session) and wu.progress.party.is_empty(),
		"stay at Luoyang"
	)
	for direction in [Vector2.DOWN, Vector2.RIGHT, Vector2.RIGHT]:
		host.gate_delay = 0.
		host.walk(direction, 8. / 60., 1)
	check(cell() == Vector2i(9, 7), "walk to eastern guard")
	host.walk(Vector2.DOWN, 1. / 60., 1)
	press()
	drain()
	check(
		cell() == Vector2i(9, 7) and main.field.s.order == wu._loaded_party.order,
		"palace walk preserves deployed officers"
	)
	before = str(
		[JSON.stringify(main.field.s), app.index, app.pos, app.history, app.spots, main.field.army.rng.state]
	)
	depart()
	if not is_instance_valid(main.wu.session):
		check(false, "launch")
		await finish()
		return
	attach(main.wu.session)
	check(wu.active and ui.campaign.code == "9A" and cell() == Vector2i(9, 7), "no messenger warp")
	music(11, "launch")
	check(not wu.archive.disk_error, "checkpoint at entry")
	check(field.s.order == TEAM and field.s.form == 3, "carry party")
	print("START ", ui.mode, "  ", field.s.order, "   ", wu.progress.cell, "  ", ui.pages)
	await snap("04-orders")
	verify_files()
	drain()
	var voice: int = host.sfx._turn
	check(wu.checkpoint() and host.sfx._turn == voice, "automatic checkpoint stays silent")
	press(KEY_X)
	voice = host.sfx._turn
	select("记录")
	check(host.sfx._turn == (voice + 1) % host.sfx.VOICES and host.sfx.players[voice].stream == host.sfx.clip(0x36),
		"manual camp save plays once")
	press(KEY_X)
	await from_luoyang()
	if errors:
		await finish()
		return
	await snap("05-yiling")
	await gate_choice("01")
	await snap("07-lu")
	await fight("01")
	if errors:
		await finish()
		return
	check(not wu.road.active and wu.progress.victory and cell() == Vector2i(9, 28), "Yiling secured")
	close_book()
	await process_frame
	resume_book()
	check(
		ui.campaign.code == "41" and wu.progress.victory and not wu.road.active, "resume in Yiling after win"
	)
	check(not host.people.at_cell(wu.center(Vector2i(9, 25))), "Lu Xun stays away on reload")
	check(not wu.voyage.ferryboat or not wu.voyage.ferryboat.visible, "no stranded boat")
	press(KEY_X)
	check(field.current.id == "root" and "保存" not in field.current.rows, "no main save/load commands")
	await snap("06-camp")
	press(KEY_X)
	visit(262)
	drain()
	visit(265)
	drain()
	south_exit("41", Vector2i(9, 28), "nanjun")
	march("nanjun", 81)
	if errors:
		await finish()
		return
	check(wu.progress.stage == 2, "Nan commandery")
	visit(273)
	drain()
	test_disguise()
	visit(269)
	await fight("02", true)
	close_book()
	await process_frame
	resume_book()
	check(not host.people.at_cell(wu.center(Vector2i(17, 10))), "Lu Meng stays gone after reload")
	visit(268)
	drain()
	south_exit("42", Vector2i(17, 28), "fan")
	march("fan", 97)
	await sailing("fan", Vector2i(245, 209))
	march("jiangxia", 9)
	if errors:
		await finish()
		return
	check(wu.progress.stage == 3, "Jiangxia")
	await gate_choice("03")
	await fight("03")
	if errors:
		await finish()
		return
	visit(214)
	drain()
	south_exit("38", Vector2i(15, 28), "chibi")
	march("chibi", 9)
	await sailing("chibi", Vector2i(304, 183))
	if errors:
		await finish()
		return
	select("否")
	drain()
	await snap("08-river")
	check(host.front.campaign.ferry.aboard() and not host.party_member_visible(0), "player aboard")
	host.gate_delay = 0.
	host.walk(Vector2.LEFT, 8. / 60., 1)
	check(cell() == Vector2i(304, 183), "no manual steering")
	close_book()
	await process_frame
	if test_touch:
		use_old_river_record()
	load_normal(15)
	if test_touch:
		check(wu.progress.cell[0] == 302 and wu.progress.stage == 4, "old sailing position read")
		check(records.valid(wu.progress.party), "valid persisted party")
	drain()
	depart()
	attach(main.wu.session)
	check(cell() == Vector2i(304, 183) and ui.campaign.ferry.aboard(), "resume river")
	music(18, "resume river")
	await fight("04")
	check(host.index == host.by_code["00"] and ui.campaign.ferry.aboard(), "still aboard")
	await sailing("chaisang", Vector2i(304, 218))
	await snap("road-chaisang")
	march("chaisang", 17)
	if errors:
		await finish()
		return
	check(wu.progress.stage == 5, "Chaisang")
	await gate_choice("05")
	check(not host.people.at_cell(wu.center(Vector2i(21, 9))), "no envoy during standoff")
	await fight("05")
	if errors:
		await finish()
		return
	await check_east()
	if errors:
		await finish()
		return
	visit(212)
	check("令旗" in "".join(ui.pages).replace("\n", ""), "Lu Su escorts the delegation")
	await snap("05-envoy")
	drain()
	go(Vector2i(22, 9))
	host.gate_delay = 0.
	host.walk(Vector2.UP, .14, 1)
	check(ui.mode == ui.Mode.FIELD and not wu.speaking, "quiet palace entry")
	await snap("palace-arrival")
	drain()
	check(wu.progress.stage == Stage.PALACE, "palace")
	music(11, "palace")
	for id in [232, 233, 234, 235]:
		visit(id)
		drain()
	visit(231)
	check("大魏已亡" in "".join(ui.pages).replace("\n", ""), "Sun Quan speaks when addressed")
	await snap("09-sun")
	await fight("06")
	if errors:
		await finish()
		return
	check(wu.progress.won == Stage.PALACE and wu.progress.seen.size() == 13, "conquest")
	check(
		ui.campaign.code == "3A" and ui.mode == ui.Mode.FIELD and not wu.speaking,
		"palace free without choice after conquest"
	)
	check(not host.people.at_cell(wu.center(Vector2i(7, 7))), "Sun Quan removed")
	await snap("09A-palace")
	visit(233)
	check("柴桑渡" in "".join(ui.pages).replace("\n", ""), "NPC points to ferry")
	await snap("09B-boat-hint")
	drain()
	close_book()
	await process_frame
	resume_book()
	check(ui.campaign.code == "3A" and not host.people.at_cell(wu.center(Vector2i(7, 7))), "no resurrection")
	go(Vector2i(7, 29))
	host.gate_delay = 0.
	host.walk(Vector2.DOWN, 8. / 60., 1)
	check(ui.mode == ui.Mode.FIELD and not wu.speaking, "quiet palace exit")
	await snap("market-arrival")
	drain()
	check(ui.campaign.code == "37" and wu.progress.stage == Stage.MARKET, "walk into market")
	music(7, "market")
	await sail_home(false)
	if errors:
		await finish()
		return
	visit(209)
	drain()
	visit(213)
	drain()
	visit(211)
	drain()
	check(wu.progress.clues == 0, "decoys")
	visit(212)
	drain()
	visit(212)
	drain()
	check(wu.progress.clues == 2, "one clue")
	close_book()
	await process_frame
	resume_book()
	check(wu.progress.clues == 2 and wu.progress.stage == Stage.MARKET, "clue saved")
	visit(210)
	drain()
	check(wu.progress.clues == 3, "both clues")
	visit(211)
	drain()
	select("否")
	drain()
	check(wu.progress.clues == 3 and not wu.between, "declining keeps rumors")
	visit(211)
	await fight("07A", false, false)
	check(wu.progress.clues == 3 and not wu.progress.rain and not wu.between, "loss at bowl")
	visit(211)
	await fight("07A")
	if errors:
		await finish()
		return
	check(wu.between, "two stages")
	var resources := str([field.s.members, field.s.spent, field.army.rng.state])
	wu.town.update_rain(1.8)
	press(KEY_X)
	check(field.current.id == "wu_rain", "no rest")
	press(KEY_X)
	visit(210)
	drain()
	visit(211)
	var water: Texture2D = wu.cast.portrait("ji")
	check(
		water.get_size() == Vector2(48, 48) and water.has_meta("faces_right"), "Shui Jing from the first game"
	)
	check(
		ui.portrait.texture == water and ui.portrait.visible and ui.portrait.flip_h and ui.box.right_side,
		"Yu Ji faces the pond dialogue"
	)
	await snap("10-pond")
	check(
		resources == str([field.s.members, field.s.spent, field.army.rng.state]),
		"unchanged HP inventory TP RNG"
	)
	await fight("07B")
	if test_losses:
		check(losses.size() == (10 if direct else 9), "all recovery points")
	check(
		wu.progress.rain and wu.progress.won == Stage.PALACE and wu.progress.seen.size() == 14,
		"rain achievement"
	)
	check(
		ui.campaign.code == "37" and ui.mode == ui.Mode.FIELD and not wu.speaking,
		"rain also leaves the choice of sailing to player"
	)
	await sail_home(true)
	if errors:
		await finish()
		return
	visit(210)
	check("碗里还有水" in "".join(ui.pages).replace("\n", ""), "rain epilogue")
	drain()
	press(KEY_X)
	select("图鉴")
	press(KEY_DOWN)
	press(KEY_DOWN)
	press(KEY_PAGEDOWN)
	check(field.current.pos == 9, "Wu book keeps row on the second page")
	press(KEY_LEFT)
	check(field.current.pos == 2, "Wu book keeps row on the first page")
	field.current.pos = field.current.rows.find("周鲂")
	check(field.current.pos >= 0, "Zhou in collection")
	await snap("11-zhou-fang")
	field.current.pos = field.current.rows.find("于吉")
	check(wu.cast.book.ji.wu_id == "ji" and wu.cast.portrait("ji") == water, "same portrait in the book")
	await snap("11-book")
	check(field.current.rows.count("于吉") == 1 and "？？？" not in field.current.rows, "one Yu Ji")
	press(KEY_X)
	press(KEY_X)
	close_book()
	await process_frame
	resume_book()
	check(wu.progress.rain and wu.progress.stage == Stage.MARKET, "rain persists")
	visit(213)
	drain()
	visit(213)
	drain()
	select("是")
	select("夷陵")
	drain()
	check(ui.campaign.code == "9A" and wu.road.key == "hall", "replay begins in Luoyang")
	check(
		wu.progress.won == Stage.PALACE and wu.progress.rain and wu.progress.stage == 1,
		"replay does not regress"
	)
	close_book()
	await process_frame
	verify_files()
	resume_book(13)
	check(wu.progress.won == 0 and wu.progress.seen.is_empty(), "no progress leak")
	press(KEY_X)
	select("图鉴")
	check(
		field.current.rows.count("于吉") == 1 and "？？？" not in field.current.rows, "shared Wu collection only"
	)
	press(KEY_X)
	press(KEY_X)
	close_book()
	await process_frame
	await finish()
