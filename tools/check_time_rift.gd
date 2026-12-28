extends "res://tools/story/check_chapter_audit.gd"
## 独立存档、实按对话与调查。章节全流程另用 check_chapter_{four,five,six} -- --rift。
const Rift = preload("res://game/story/time_rift.gd")


func guest():
	return app.people.by_role(Rift.LIN)


func checkpoint(slot := 1):
	check(f.records.write(slot), "write checkpoint")
	check(f.records.restore(slot), "read checkpoint")
	app.gate_delay = 0.


# 对照实际字库，避免出现缺字、标点单独换行或文字变更后提示提前完成。
func check_words():
	var art = f.chinese
	var previous: String = art.language
	var texts: Array = []
	for command in Rift.greeting(c):
		if command[0] == "rift_line":
			texts.append(command[1])
	for id in Rift.LETTERS:
		texts.append_array(Rift.LETTERS[id])
		texts.append("邀请%s加入吗？" % army.who(id))
	for lang in [art.SIMPLIFIED, art.TRADITIONAL]:
		art.select(lang)
		var font: Font = art.pixel_font()
		var seen: Dictionary = {}
		for source in texts:
			var visible: String = art.display(source)
			check(source.length() == visible.length(), "same length " + lang)
			for ch in visible:
				if ch in ["\n", "\f"] or seen.has(ch):
					continue
				seen[ch] = true
				check(font.has_char(ch.unicode_at(0)), "missing glyph " + lang + " " + ch)
			for row in source.replace("\f", "\n").split("\n"):
				var width: String = row.get_slice("：", 1) if "：" in row else row
				check(width.length() <= ui.box.Metrics.COLUMNS, "line width " + row)
		print("RIFT GLYPHS ", lang, " ", seen.size(), " characters")
	art.select(previous)


func check_letter():
	reset(Step.LETTER)
	place("1E", 8, 4)
	check_words()
	for n in 11:
		key()
		pages()
	check(not f.s.flags.has("zheng_visits") and not guest(), "no map, no counter")
	f.s.found["59,272"] = true
	key()
	key()
	pages()
	check(
		c.step == Step.FERRY and c.roster.carries(Chapter.LETTER) and not f.s.flags.has("zheng_visits"),
		"letter event is not a repeat"
	)
	for n in 9:
		key()
		check(
			ui.mode == ui.Mode.TALK and not guest() and f.s.flags.get("zheng_visits", 0) == n,
			"only completed talks count"
		)
		pages()
	check(f.s.flags.get("zheng_visits", 0) == 9 and not guest(), "ninth talk")
	checkpoint()
	key()
	pages()
	check(guest() != null and not f.s.flags.get("rift_letter", false), "tenth talk reveals guest only")
	if not guest():
		return
	var actor = guest()
	check(
		actor.home.distance_to(app.people.by_role(260).home) == 16. and app.people.active.size() == 2,
		"next to Zheng"
	)
	check(
		(
			actor.sheet.flat.get_image().get_data()
			== preload("res://assets/characters/walk/lin_ke_si.png").get_data()
		),
		"six unmodified frames"
	)
	check(
		(
			app.people.portrait(Rift.LIN).get_image().get_data()
			== preload("res://assets/characters/portraits/lin_ke_si.png").get_data()
		),
		"original portrait"
	)
	check(
		(
			actor.body.material.get_shader_parameter("actor_opacity") == Rift.ALPHA
			and is_equal_approx(actor.flat.self_modulate.a, Rift.ALPHA)
		),
		"two camera modes"
	)
	checkpoint(2)
	check(guest() != null, "guest survives reload")
	if not guest():
		return
	place("1E", int(guest().cell.x / 16), 4)
	app.tilted = true
	key()
	check(
		ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "林克斯" and ui.words.text.contains("屏幕"),
		"fourth wall"
	)
	check(not ui.box.portrait.flip_h, "first remake portrait direction")
	await snap("lin")
	app.tilted = false
	await snap("lin_flat")
	app.tilted = true
	pages()
	check(
		(
			f.s.flags.get("rift_letter", false)
			and quantity(Chapter.LETTER) == 1
			and f.s.flags.zheng_visits == 10
		),
		"one letter plus privilege"
	)
	key()
	check(ui.words.text.contains("柴桑"), "return hint")
	pages()
	place("1E", 8, 4)
	key()
	pages()
	check(app.people.active.size() == 2 and f.s.flags.zheng_visits == 10, "no duplication")
	checkpoint(3)
	check(f.s.flags.get("rift_letter", false), "reward persists")
	check(
		f.records.restore(1) and not guest() and not f.s.flags.get("rift_letter", false), "slots independent"
	)
	check(f.records.restore(3), "return to unlocked slot")
	c.init_chapter_two()
	place("16", 7, 6)
	key()
	pages()
	check(
		not ui.busy() and c.roster.carries(Chapter.LETTER) and f.s.flags.get("rift_letter", false),
		"greeting keeps both letters"
	)
	checkpoint(3)
	key()
	pages()
	check(
		(
			f.current.get("id", "") == "confirm"
			and f.current.get("extra", {}).get("items", []) == [Chapter.LETTER]
		),
		"Yuan Shao reads original"
	)
	key()
	pages()
	check(
		(
			f.s.members.has("32")
			and not c.roster.carries(Chapter.LETTER)
			and f.s.flags.get("rift_letter", false)
		),
		"normal Yan Liang"
	)
	reset(Step.FERRY)
	place("1E", 9, 3, Vector2.LEFT)
	for n in 10:
		key()
		pages()
	check(
		guest() != null and guest().cell != app.pos and not f.s.flags.get("rift_letter", false),
		"side visit doesn't block leader, new game resets reward"
	)
	var tile: Vector2 = guest().cell
	place("1E", 9, 4)
	checkpoint()
	check(guest().cell == tile, "guest keeps side after save")


func recruit(id: int, screen := ""):
	var who: String = army.who(id)
	key()
	check(ui.mode == ui.Mode.TALK and not "".join(ui.pages).contains("颜良"), "bespoke letter " + who)
	if screen:
		if ui.pages.size() > 1:
			key()
		await snap(screen)
	pages()
	check(ui.mode == ui.Mode.COMMAND and f.current.get("id", "") == "confirm", "offer " + who)
	if ui.mode != ui.Mode.COMMAND:
		return
	if screen:
		await snap(screen + "_choice")
	key()
	pages()
	check(
		(
			Rift.recruited(f.s.flags, id)
			and f.s.members.has(str(id))
			and (f.s.order + f.s.reserve).count(id) == 1
		),
		"join once " + who
	)
	check(army.member(id).hp == army.maximum(id) and army.maximum(id) > 0, "real troops " + who)


# 用实际确认和取消键走完信件。拒绝不记应邀，不碰原队或道具；接受后先存读再查重。
func try_invite(id: int, role := -1):
	var who: String = army.who(id)
	var order: Array = f.s.order.duplicate()
	var advisor: int = f.s.advisor
	var full: bool = order.size() == army.Deployment.limit(f.s)
	var before: String = JSON.stringify([f.s.members, f.s.order, f.s.reserve, f.s.key_items, f.s.armory])
	var stage: int = c.step
	var saved_flags: Dictionary = f.s.flags.duplicate(true)
	var saved_rng: int = army.rng.state
	var known: Dictionary = app.people.by_name.duplicate()
	var prior = app.facing[0]
	if role < 0:
		app.facing[0] = Vector2.DOWN
		check(not Rift.offer(c, -1), "wrong direction " + who)
		app.facing[0] = prior
	check(Rift.candidate(c, role) == id, "right place " + who)
	f.s.flags.erase("rift_letter")
	check(not Rift.offer(c, role), "locked without letter " + who)
	f.s.flags.rift_letter = true
	app.people.cue = "visit"
	check(not Rift.offer(c, role), "no interruption " + who)
	app.people.cue = ""
	key()
	if ui.mode != ui.Mode.TALK:
		check(false, "no reply " + who)
		return
	var saw := false
	for i in 10:
		if ui.mode != ui.Mode.TALK:
			break
		if ui.portrait.accessibility_name == f.chinese.display(who):
			check(ui.portrait.texture != null and ui.portrait.visible, "reply portrait " + who)
			if not saw:
				await snap("letter_%03d" % id)
			saw = true
		key()
	check(saw and f.current.get("id", "") == "confirm" and who in f.current.title, "read and ask " + who)
	if f.current.get("id", "") != "confirm":
		return
	key(KEY_X)
	pages()
	check(ui.mode == ui.Mode.FIELD and f.s.flags == saved_flags and c.step == stage, "decline is reversible " + who)
	check(before == JSON.stringify([f.s.members, f.s.order, f.s.reserve, f.s.key_items, f.s.armory]), "decline keeps items " + who)
	check(app.people.by_name == known and not Rift.recruited(f.s.flags, id), "temporary speaker cleared " + who)
	await recruit(id)
	check(c.step == stage and f.s.advisor == advisor and army.rng.state == saved_rng, "stable stage, adviser, RNG " + who)
	check(app.people.by_name == known, "accept clears speaker " + who)
	if full:
		check(id in f.s.reserve and f.s.order == order, "full party unchanged " + who)
	else:
		check(id in f.s.order, "spare party slot " + who)
	check(f.s.order.size() <= army.Deployment.limit(f.s), "march limit " + who)
	check(not Rift.offer(c, role), "cannot recruit twice " + who)
	checkpoint(3)
	check(Rift.recruited(f.s.flags, id) and (f.s.order + f.s.reserve).count(id) == 1, "reload " + who)
	check(not Rift.offer(c, role), "cannot recruit twice after load " + who)
	print("RIFT JOIN ", id, " ", who, " ", c.code, " ", Vector2i(app.pos / 16), " ", f.s.order.size(), " + ", f.s.reserve.size())


func check_east_letters():
	place("50", 10, 5)
	check(not Rift.offer(c, -1), "Jiangxia stays on the Chibi story")
	place("3F", 7, 7)
	check(not Rift.offer(c, -1), "no Xu Shu before Chibi")
	c.init_chapter_five(true)
	place("50", 23, 6)
	check(not Rift.offer(c, 273), "Liu Bei's audience has priority")
	place("50", 11, 5)
	check(Rift.candidate(c, -1) == 45, "both sides of the sickbed")
	place("50", 10, 5)
	await try_invite(45)
	if failed:
		return
	place("92", 7, 7)
	check(Rift.candidate(c, -1) == Rift.XU_SHU, "new Xinye hall")
	place("3F", 7, 7)
	await try_invite(Rift.XU_SHU)
	if failed:
		return
	place("5B", 7, 6)
	app.history = [[app.by_code["42"], Vector2(16.5, 17.5)*16, Vector2.DOWN]]
	check(not Rift.offer(c, -1), "before Nanjun")
	f.s.flags.done_40 = true
	f.s.flags.vanguard = {}
	check(not Rift.offer(c, -1), "temporary Lu Bu team")
	f.s.flags.erase("vanguard")
	f.s.flags.done_38 = true
	c.set_stage(c.Five.Step.FANCHENG)
	for city in ["41", "43", "45", "47"]:
		app.history[0][0] = app.by_code[city]
		check(not Rift.offer(c, -1), "cannot borrow Nanjun hall in " + city)
	app.history[0][0] = app.by_code["42"]
	await try_invite(10)


func check_shu_letters():
	c.set_stage(c.Six.Step.XISHU)
	place("P125-18", 24, 5)
	check(not Rift.offer(c, -1), "map chest still locked")
	f.s.flags.map_done = true
	check(not Rift.offer(c, -1), "map not yet handed over")
	f.s.flags.env_done = true
	f.s.flags.sent_done = true
	f.s.found["312,1879"] = true
	c.set_stage(c.Six.Step.SHU)
	check(army.Deployment.limit(f.s) == 5, "five officer expedition")
	await try_invite(74)
	if failed:
		return
	check(f.s.order.size() <= 5, "Zhang Song cannot bypass the restriction")
	place("94", 7, 6)
	f.s.flags.zhanglu_done = true
	check(not Rift.offer(c, -1), "Zhang Lu waits until Fushui")
	f.s.flags.done_64 = true
	f.s.flags.done_63 = true
	f.s.members["110"] = {}
	check(not Rift.offer(c, -1), "alternate Zhang Lu id already owned")
	f.s.members.erase("110")
	await try_invite(119)


func check_west_letters():
	c.set_stage(c.Six.Step.HANZHONG)
	place("86", 7, 6)
	check(not Rift.offer(c, -1), "no Zhang Ren before duel")
	f.s.flags.done_82 = true
	f.s.flags.done_83 = true
	check(not Rift.offer(c, -1), "wait for the Chengdu handover")
	f.s.flags.chengdu_rest = true
	f.s.flags.liu_surrender = true
	app.people.sync_story(app, c.code)
	check(not Rift.offer(c, 1) and not Rift.offer(c, -1), "Liu Bei at the Chengdu throne")
	place("86", 7, 7)
	await try_invite(81)
	if failed:
		return
	c.set_stage(c.Six.Step.LAST)
	f.s.flags.done_118 = true
	f.s.flags.halberd = true
	place("00", 242, 78)
	check(not Rift.offer(c, -1) and not Rift.offer(c, 290), "Zhang Liao still guards crossing")
	f.s.flags.done_119 = true
	app.people.sync_story(app, c.code)
	await try_invite(171)
	if failed:
		return
	for id in Rift.LETTERS:
		check(Rift.recruited(f.s.flags, id) and (f.s.order + f.s.reserve).count(id) == 1, "all fourteen " + army.who(id))
	const Book = preload("res://game/state/enemy_book.gd")
	var friends = Book.allies(army)
	for id in Rift.LETTERS:
		check(friends.filter(func(u): return u.id == id).size() == 1, "ally book " + army.who(id))


func check_thrones():
	reset(Step.COMPLETE)
	for id in [2, 3, 8, 9, 11, 12, 238]:
		c.roster.join(id)
	c.init_chapter_four()
	c.set_stage(c.Four.Step.CHAIN)
	c.roster.arrange([2, 3, 8, 9, 11, 12, 238])
	check(f.s.order.size() == 7, "full expedition")
	place("3A", 7, 6)
	f.s.flags.chain_done = true
	f.s.flags.rift_letter = true
	key()
	pages()
	check(c.step == c.Four.Step.RED and not f.s.members.has("239"), "chain report before offers")
	f.s.flags.erase("rift_letter")
	check(not Rift.offer(c, 231), "ordinary save")
	f.s.flags.rift_letter = true
	place("3A", 6, 5, Vector2.RIGHT)
	check(not Rift.offer(c, 231), "wrong facing")
	place("3A", 7, 6)
	key()
	pages()
	key(KEY_X)
	pages()
	check(not f.s.members.has("239") and not Rift.recruited(f.s.flags, 239), "cancel, can retry")
	for id in Rift.CHAISANG:
		await recruit(id, {239: "zhou", 236: "zhang_zhao", 234: "lv_meng"}[id])
		check(not app.people.by_role(id) and id in f.s.reserve, "full party and remove hall resident")
		checkpoint()
		check(not app.people.by_role(id) and (f.s.order + f.s.reserve).count(id) == 1, "save / reload")
	check(not Rift.offer(c, 231), "three letters only")
	c.roster.deploy_wu()
	check(not Rift.offer(c, 231), "no offers during pursuit")
	check(f.s.order == c.roster.WU, "pursuit party")
	c.roster.recall_wu(false)
	check(Rift.CHAISANG.all(func(id): return id in f.s.reserve), "Chibi defeat preserves all three")
	await check_east_letters()
	if failed:
		return
	c.set_stage(c.Five.Step.WULING)
	place("9E", 7, 6)
	check(not Rift.offer(c, 278), "before banquet")
	f.s.flags.done_48 = true
	f.s.flags.banquet_done = true
	f.s.flags.lv_rebel = true
	check(not Rift.offer(c, 278), "cannot recruit after revolt")
	f.s.flags.erase("lv_rebel")
	app.people.sync_story(app, c.code)
	await recruit(67, "lu")
	check(not app.people.by_role(278), "no second Lü Bu")
	place("47", 13, 24)
	check(not Rift.offer(c, 56), "Gong Zhi before bridge")
	f.s.flags.done_49 = true
	app.people.sync_story(app, c.code)
	await try_invite(56, 56)
	if failed:
		return
	check(not app.people.by_role(56), "Gong Zhi leaves bridge after joining")
	place("5B", 7, 6)
	for parent in ["41", "42", "43", "45"]:
		app.history = [[app.by_code[parent], Vector2(12.5, 9.5) * 16, Vector2.DOWN]]
		check(not c.investigate(), "shared hall " + parent)
	app.history = [[app.by_code["47"], Vector2(20.5, 9.5) * 16, Vector2.DOWN]]
	checkpoint()
	await recruit(55, "jin_xuan")
	check(not c.investigate(), "empty seat spent")
	c.set_stage(c.Five.Step.REBEL)
	check(
		army.give(army.bag(67), 0x64) and not army.bag(67).has([0x64, 1, false]),
		"letter bypasses Lü Bu's bag"
	)
	var lu_hp: int = army.member(67).hp
	c.roster.arrange([67, 2, 3, 8, 11, 12, 9])
	f.s.advisor = 67
	c.run([["flag", "lv_rebel"]])
	pages()
	check(
		(
			67 not in f.s.order
			and 67 in f.s.reserve
			and f.s.advisor != 67
			and army.Deployment.stationed(f.s, 67)
		),
		"rebel parked"
	)
	checkpoint()
	check(67 not in f.s.order and 67 in f.s.reserve, "no double after reload")
	f.s.flags.done_55 = true
	c.set_stage(c.Five.Step.ALLIANCE)
	check(not army.Deployment.stationed(f.s, 67), "available after rebellion")
	check(
		army.member(67).hp == lu_hp and c.roster.carries(0x64), "troops and token preserved through rebellion"
	)
	c.roster.remove_item(0x64)
	c.init_chapter_six()
	await check_shu_letters()
	if failed:
		return
	c.set_stage(c.Six.Step.LUOFENG)
	c.roster.join(15)
	check(army.Deployment.locked(f.s, 15), "original military adviser stays locked")
	check(c.roster.give(0x6f), "shared Shu map")
	c.roster.leave([15])
	f.s.flags.done_66 = true
	f.s.flags.done_67 = true
	place("93", 7, 6)
	check(not c.investigate(), "wait for relief")
	c.roster.fushui_relief()
	c.set_stage(c.Six.Step.YAN)
	var before_pang: Array = f.s.order.duplicate()
	await recruit(15, "pang")
	check(not army.Deployment.locked(f.s, 15), "returned Pang Tong may leave")
	check(
		before_pang.size() < 7 or (f.s.order == before_pang and 15 in f.s.reserve),
		"returned Pang Tong does not displace anyone"
	)
	checkpoint()
	check(not c.investigate(), "Pang Tong returns once")
	check(
		(
			f.s.key_items.count(0x6f) == 1
			and not army.bag(15).any(func(item): return item[0] == 0x6f)
			and not f.s.flags.left_gear.has("15")
		),
		"Pang Tong returns without duplicating map"
	)
	for id in [239, 236, 234, 67, 55, 15]:
		check((f.s.order + f.s.reserve).count(id) == 1, "final roster " + army.who(id))


# 柴桑三人按顺序收录，其他回信分别可选。把彩蛋武将排在最前，检验读档恢复时的主线席位。
func check_partial_parties(exhaustive := false):
	var extras: Array = [67, 55, 15]
	if exhaustive:
		extras = Rift.LETTERS.keys().filter(func(id): return id not in Rift.CHAISANG)
	var all_guests: Array = Rift.CHAISANG + extras
	var required: Array = [8] if exhaustive else [2, 3, 8]
	var final_state: Dictionary = f.s
	var total := 0
	for count in Rift.CHAISANG.size() + 1:
		for mask in (1 << extras.size()):
			army.state = final_state.duplicate(true)
			var invited: Array = Rift.CHAISANG.slice(0, count)
			for i in extras.size():
				if mask & (1 << i):
					invited.append(extras[i])
			for id in all_guests:
				if id in invited:
					continue
				f.s.flags.erase("rift_join_%d" % id)
				f.s.members.erase(str(id))
				f.s.order.erase(id)
				f.s.reserve.erase(id)
			c.roster.arrange(invited + f.s.order)
			c.roster.restore_story()
			var front: Array = f.s.order
			var roster: Array = front + f.s.reserve
			check(
				front.size() <= army.Deployment.limit(f.s) and required.all(func(id): return id in front),
				"required officers " + str(invited)
			)
			check(
				all_guests.all(func(id): return roster.count(id) == int(id in invited)),
				"no duplicates " + str(invited)
			)
			check(f.records.valid(f.records.snapshot()), "loadable party " + str(invited))
			total += 1
	army.state = final_state
	print("RIFT party combinations ", total)


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			output = "res://build/" + arg.trim_prefix("--dir=")
	if output:
		DirAccess.make_dir_recursive_absolute(output)
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	f = ui.field
	c = ui.campaign
	army = f.army
	f.records.folder = "user://rift_" + str(OS.get_process_id())
	if "--hant" in OS.get_cmdline_user_args():
		f.chinese.select(f.chinese.TRADITIONAL)
		ui.refresh_language()
	await check_letter()
	await check_thrones()
	if not failed:
		check_partial_parties()
	if not failed:
		await check_west_letters()
	if not failed and "--all-rosters" in OS.get_cmdline_user_args():
		check_partial_parties(true)
	for i in range(1, 4):
		f.records.erase(i)
	print("TIME RIFT ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
