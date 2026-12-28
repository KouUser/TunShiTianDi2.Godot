extends "res://tools/battle/check_battle_field_fire.gd"


## 用原卡战役表核对持续火场。书页、伏兵与灭火的实际时序由 check_battle_field_fire 覆盖。
func test():
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	var stage = host.front.battlefield
	var b = ui.fight
	var army = ui.army
	army.rng.seed = 612
	army.reset()
	army.state.level = 45
	army.state.order = [8, 2, 3]
	army.state.advisor = 8
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	var groups := []
	for key in army.db.rules.flags.size():
		if (army.db.rules.flags[key] & 31) == 5:
			groups.append(key)
	for key in preload("res://data/battle/jp_battle.json").data.duplicate(true).fire:
		if not int(key) in groups:
			groups.append(int(key))
	groups.append(0x1c)
	groups.sort()
	var output := "res://build/fire/"
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--dir="):
			output = "res://build/" + option.trim_prefix("--dir=") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var scenes := {}
	for key in groups:
		ui.clock = 3.
		if key == 112:
			host.open_map(host.by_code["00"])
			host.place_test(200, 45)
		if key == 117:
			host.place_test(209, 78)
		ui.begin_combat(key, key == 12)
		if key == 12:
			expect(
				b.terrain == 5 and stage.kind == stage.MOUNTAIN_PASS, "Xingyang pass retains FC fire terrain"
			)
			await update()
			expect(ui.current.id == "inn_battle" and ui.fight.plans.is_empty(), "no commands during inn transition")
			expect(
				stage.burning.visible and stage.fire_phase == 0, "pass already burning during inn transition"
			)
		if key in [71, 80]:
			expect(b.terrain == 5 and stage.kind == 2, "other FC fire terrain unchanged " + str(key))
		expect(b.field_fire == (key not in [23, 28, 67]), "initial fire " + str(key))
		# 此处仅对照火场素材。涪水实际的五次命中和换景顺序见 verify_relief。
		if key in [23, 28, 67]:
			b.field_fire = true
		expect(b.field_fire, "burning " + str(key))
		ui.battle_root()
		await update()
		print(key, " ", stage.NAMES[stage.kind], " ", root.size)
		if key == groups[0]:
			var strip: Image = stage.light.get_shader_parameter("fire_strip").get_image()
			strip.clear_mipmaps()
			expect(
				strip.get_data() == Image.load_from_file(ProjectSettings.globalize_path("res://assets/battle/burning.png")).get_data(),
				"FC fire strip and palettes intact"
			)
			var verify = preload("res://tools/support/effect_reference.gd")
			var source: PackedByteArray = verify.fire(stage.fire)
			expect(verify.sha(source) == verify.FIRE, "unchanged 26 fire outputs")
			for i in stage.fire.frames.size():
				var frame: Image = verify.pose(
					stage.fire.frames[i], stage.fire.moves[i], stage.fire.flips[i] != 0
				)
				var same := true
				for j in 512:
					if (frame.get_pixel(24 + j % 16, 16 + j / 16).a > 0.) != (source[i * 512 + j] != 0):
						same = false
				expect(same, "FC flame silhouette " + str(i))
		await capture(stage, output, str(key))
		if key == 112:
			# 连按翻页：灭火判定不能等动画播完，也不能略过起云、退火和切场清理。
			b.show_page("722", 0)
			await update()
			ui.clock += .03
			b.show_page("722", 1)
			await update()
			expect(not b.field_fire and stage.fire_progress == 1., "quick page turns stop damage immediately")
			ui.clock += .68
			await update()
			expect(
				(
					stage.rain_drops.visible
					and stage.rain_strength > .90
					and stage.fire_progress > 0.
					and stage.fire_progress < 1.
				),
				"quick turn still shows rain"
			)
			var previous: float = stage.fire_progress
			var drop_time: float = stage.rain_drops.seconds
			ui.clock = 0.
			await update()
			expect(is_equal_approx(stage.fire_progress, previous), "weather survives clock reset")
			expect(is_equal_approx(stage.rain_drops.seconds, drop_time), "rain motion survives clock reset")
		scenes[stage.kind] = true
		leave()
	for kind in [5, 6]:
		if scenes.has(kind):
			continue
		ui.begin_combat(117)
		stage.present(host, kind)
		ui.battle_root()
		await update()
		await capture(stage, output, stage.NAMES[kind])
		leave()
	await verify_openings()
	await verify_relief()
	print("FIRE SCENES ", groups, " ", count, " checks, failures ", bad)
	host.queue_free()
	await process_frame
	quit(bad)


func verify_openings():
	var front = host.front
	var b = ui.fight
	var stage = front.battlefield
	ui.s.chapter = 6
	# 走真实遇敌、空战场、战前对白和列阵。已装入的火场不应抢在号令前显示。
	for row in [[71, "48d", 1], [95, "69a", 1], [112, "720", 3], [117, "769", 3]]:
		var g: int = row[0]
		for mark in front.campaign.Six.Step.values():
			ui.s.flags.chapter_six = mark
			if front.campaign.battle_allowed(g):
				break
		expect(front.campaign.battle_allowed(g), "fixture chapter " + str(g))
		front.siege.start(front.siege.Part.IDLE)
		ui.combat = false
		ui.close()
		front.encounter(g)
		front.advance(66. / 60.)
		front.advance(46. / 60.)
		await update()
		expect(
			b.fixed == g and b.field_fire and stage.fire_phase < 0 and not stage.burning.visible,
			"empty backdrop " + str(g)
		)
		front.advance(23. / 60.)
		var rng: int = ui.army.rng.state
		expect(ui.current.id == "battle_text", "opening " + str(g))
		for page in range(row[2] + 1):
			var voice: int = host.sfx._turn
			await update()
			await update()
			expect(played(voice, 0x30) == int(page == row[2]), "single ignition on order " + str([g, page]))
			if g == 112:
				expect(played(voice, 0x25) == int(page == 1), "volley follows visible launch " + str(page))
			expect(
				b.scenery_page.get("key", "") == row[1] and b.scenery_page.index == page,
				"FC dialogue " + str(g)
			)
			if page < row[2]:
				expect(stage.fire_phase == -1, "wait for order " + str(g))
			if g == 112 and page == 1:
				ui.advance(.57)
				await update()
				expect(stage.weather.volley == "720" and stage.weather.visible, "Cao Cao orders fire arrows")
				shot("valley_volley")
			if g == 112 and page == 2:
				ui.advance(1.07)
				await update()
				expect(
					stage.weather.landings > .9 and stage.fire_phase == -1,
					"flaming arrows land before terrain change"
				)
				shot("valley_landings")
			if page < row[2]:
				ui.next_battle_text()
		ui.advance(stage.KINDLE * .5)
		await update()
		expect(
			is_equal_approx(stage.fire_progress, .5) and stage.weather.flash > .65, "light on cue " + str(g)
		)
		expect(ui.army.rng.state == rng and b.changes.is_empty(), "no early damage or roll " + str(g))
		shot("order_" + str(g))
		ui.advance(.9)
		await update()
		expect(stage.fire_progress == 1. and stage.weather.flash == 0., "fire settles during text " + str(g))
		if g == 112:
			while ui.current.id == "battle_text":
				ui.next_battle_text()
			b.book_slot = 2
			b.show_page("722", 0)
			await update()
			ui.advance(.85)
			b.show_page("722", 1)
			await update()
			ui.advance(2.)
			await update()
			expect(
				not stage.weather.visible and stage.weather.landings == 0. and stage.fire_phase < 0,
				"no reignition after rain"
			)
		leave()


func verify_relief():
	var front = host.front
	var stage = front.battlefield
	var b = ui.fight
	front.siege.start(front.siege.Part.IDLE)
	ui.close()
	ui.s.flags.chapter_six = front.campaign.Six.Step.LUOFENG
	for id in ui.s.order:
		ui.army.member(id).hp = ui.army.maximum(id)
	ui.begin_combat(67)
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	expect(ui.play_action() and b.cue == 0x30 and b.changes.keys() == [5], "first round damage")
	ui.timer *= .5
	await update()
	expect(stage.fire.visible and not b.field_fire and stage.fire_phase < 0, "first round fire before relief")
	for slot in range(6, 10):
		expect(
			ui.play_action() and b.changes.keys() == [slot] and not b.field_fire and b.round_no == 1,
			"relief fire " + str(slot)
		)
	expect(ui.play_action() and ui.current.id == "battle_text", "relief begins")
	for i in b.Dialogue.pages["476"].size():
		await update()
		expect(
			b.scenery_page.get("key", "") == "476" and not b.field_fire and stage.fire_phase < 0,
			"relief page " + str(i)
		)
		ui.next_battle_text()
	var relief_voice: int = host.sfx._turn
	await update()
	ui.advance(stage.KINDLE * .5)
	await update()
	expect(played(relief_voice, 0x30) == 1, "one fire sound after Fushui relief")
	expect(
		b.field_fire and is_equal_approx(stage.fire_progress, .5) and stage.burning.visible,
		"pass ignites after relief"
	)
	shot("relief")
	leave()


func capture(stage, output: String, label: String):
	stage.light.set_shader_parameter("scenery_seconds", 2.4)
	expect(stage.fire_progress == 0. and stage.rain_strength == 0., "clean first frame " + label)
	expect(
		not stage.rain_drops.visible and stage.light.get_shader_parameter("storm_drift") == 0.,
		"no previous storm " + label
	)
	expect(stage.units[0].material.get_shader_parameter("fire_light") == 0., "no initial flash " + label)
	ui.clock = stage.fire_started + stage.KINDLE * .5
	await update()
	var spread: float = stage.light.get_shader_parameter("fire_progress")
	expect(is_equal_approx(stage.fire_progress, .5) and is_equal_approx(spread, .5), "spreading " + label)
	var warmth: float = stage.units[0].material.get_shader_parameter("fire_light")
	expect(warmth > 0. and warmth < .8, "gradual unit light " + label)
	if stage.deck.visible:
		expect(
			stage.deck.ships.modulate.g > Color("e48e58").g and stage.deck.ships.modulate.g < 1.,
			"gradual ship light"
		)
	if "--shots" in OS.get_cmdline_user_args():
		expect(
			root.get_texture().get_image().save_png(output + label + "_spread.png") == OK,
			"save spread " + label
		)
	for phase in 3:
		ui.clock = stage.fire_started + (96. + phase * 16. + 8.) / 60.
		await update()
		expect(
			(
				stage.fire_progress == 1.
				and stage.fire_phase == phase
				and stage.units[0].material.get_shader_parameter("fire_light") > 0.
			),
			"illumination " + label
		)
		var frame := root.get_texture().get_image()
		# 阵列中间的空地应有明显红色漫反射，避免只有最上方着火。
		var sample := Color.BLACK
		for x in range(-30, 31, 6):
			for y in range(8, 20):
				sample += frame.get_pixel(frame.get_width() / 2 + x, frame.get_height() * y / 30)
		expect(sample.r > maxf(sample.g, sample.b) * 1.35, "red bounce " + label)
		if "--shots" in OS.get_cmdline_user_args():
			expect(frame.save_png(output + label + "_" + str(phase) + ".png") == OK, "save " + label)
	# 火场原色板和小火、大火共用相对时间。时钟改从零起算，火势应连续。
	var flames: Array = stage.burning.fires.filter(func(sprite): return sprite.visible)
	expect(stage.burning.visible and not flames.is_empty(), "animated fire line " + label)
	expect(
		stage.burning.get_child_count() == stage.burning.fires.size(), "no foreground spark layer " + label
	)
	for flame in flames:
		expect(
			flame.texture in stage.fire.frames and flame.texture.get_width() > 1,
			"original flame frame " + label
		)
	var before := flames.map(func(sprite): return sprite.texture)
	ui.clock = 0.
	await update()
	expect(
		stage.fire_phase == 2 and before == flames.map(func(sprite): return sprite.texture),
		"retain frames on clock reset " + label
	)
	ui.advance(5. / 60.)
	await RenderingServer.frame_post_draw
	expect(
		stage.fire_phase == 2 and before != flames.map(func(sprite): return sprite.texture),
		"flame motion between palette changes " + label
	)
	ui.advance(3. / 60.)
	await RenderingServer.frame_post_draw
	expect(
		stage.fire_phase == 0 and stage.light.get_shader_parameter("fire_phase") == 0,
		"palette continues after clock reset " + label
	)
