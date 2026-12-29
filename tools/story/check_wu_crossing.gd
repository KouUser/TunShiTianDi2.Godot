extends "res://tools/support/wu_journey.gd"
## 各渡口和驿站的往返、跨海、下船与水上读档，覆盖未接令和出征两种进度。


func run():
	ready_game()
	# 可以暂缓，通关档直接乘船再回洛阳。
	wu.from_slot()
	drain()
	select("否")
	drain()
	prepare_boat()
	var cities := {
		"洛阳孟津": "1B", "冀州驿": "10", "汉中驿": "4C", "天水驿": "8E", "鲁城驿": "90", "高老庄驿": "83", "洛阳驿": "8C"
	}
	for name in wu.voyage.POSTS:
		var gate: Vector2i = wu.voyage.POSTS[name]
		from_port(name)
		check(host.tile_flag(cell()) in range(8), "驿站落脚点")
		reload_here()
		enter(gate.x, gate.y, cities[name])
		visit(wu.voyage.COURIER)
		pilot("洛阳孟津", false)
		check(cell() == Vector2i(280, 90), "驿站换船")
		if errors:
			finish()
			return
	for name in wu.voyage.HARBORS:
		pilot(name)
		check(cell() == wu.voyage.HARBORS[name] and host.tile_flag(cell()) == 10, "水路落脚点")
		reload_here()
		step(host.facing[0])
		check(not ui.campaign.ferry.canal.riding and not ui.busy(), "靠岸 " + name)
		reload_here()
		embark()
		if errors:
			finish()
			return
	go(58, 335, false, true)
	check(host.island_view and not wu.active, "未出征也能出海")
	step(Vector2.DOWN)
	check(not host.island_view and cell() == wu.voyage.MAINLAND, "横渡回大陆")
	reload_here()
	step(Vector2.DOWN)
	check(host.island_view and cell() == wu.voyage.ISLAND, "原路返岛")
	reload_here()
	go(48, 255, false, true)
	step(Vector2.UP)
	check(not host.island_view and cell() == wu.voyage.MAINLAND, "远洋返回大陆")
	pilot("洛阳驿")
	enter(287, 121, "8C")
	enter(23, 9, "9A")
	visit(479)
	select("是")
	drain()
	check(wu.active, "东征军议")
	leave()
	visit(wu.voyage.COURIER)
	pilot("柴桑", false)
	check(cell() == Vector2i(304, 215) and wu.voyage.patrol(), "柴桑正面航道")
	reload_here()
	wu.progress["02"] = true
	pilot("柴桑")
	check(wu.progress.has("ferried") and cell() == Vector2i(309, 214), "芦苇绕路")
	reload_here()
	finish()
