extends "res://tools/support/wu_journey.gd"
## 对实际加载的大陆和邪马台分别遍历。大陆西南和圣山坐标重叠，不能拼成一张图。
const OFFSET := Vector2i(0, 1020)
const SPECIAL := ["36", "53", "5D"]
var gates := {}
var explored := {}
var queue := []
var crossed := 0


func run():
	ready_game()
	# 刚平魏的普通存档，不要求接受东征，关卡直接按战后情况开放。
	prepare_boat()
	for island in [false, true]:
		chart(island)
	check(crossed == 100, "全图入口总数 " + str(crossed))
	finish()


func add(cell_at: Vector2i):
	if cell_at not in explored:
		explored[cell_at] = true
		queue.append(cell_at)


func chart(island: bool):
	wu.voyage.lead("邪马台" if island else "洛阳孟津")
	gates.clear()
	explored.clear()
	queue.clear()
	for p in host.doors:
		var gate: Vector2i = p - OFFSET
		if not Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(gate):
			continue
		if host.YAMATAI_AREA.has_point(gate) != island:
			continue
		var row: Array = host.doors[p]
		if row[2] in ["00", "01"]:
			continue
		gates[gate] = "3C" if gate == Vector2i(233, 140) else row[2]
		check(host.tile_flag(gate) in [8, 9], "门格 " + str(gate))
	for label in wu.voyage.HARBORS:
		if (label == "邪马台") == island:
			add(wu.voyage.HARBORS[label])
	if not island:
		for post in wu.voyage.POSTS.values():
			add(post + Vector2i.DOWN)
	# 可登岸，可从任一水岸唤船。普通城门出门时仍站在入口格，可从另一侧继续走。
	fill(island)
	# 仅这些双向洞口有落在封闭岸的出口，另有 check_wu_passes 和 check_wu_quests 逐格走通山道。
	for gate in gates:
		if gates[gate] in SPECIAL and adjacent(gate) == Vector2i.ZERO:
			var paired := false
			for other in gates:
				if other != gate and gates[other] == gates[gate] and adjacent(other) != Vector2i.ZERO:
					paired = true
			check(paired, "双向出口缺进路 " + str(gate))
			if paired:
				add(gate)
	fill(island)
	var approaches := {}
	for gate in gates:
		approaches[gate] = adjacent(gate)
	var visited := 0
	for gate in gates:
		var d: Vector2i = approaches[gate]
		check(d != Vector2i.ZERO, "到不了 " + gates[gate] + str(gate))
		if d == Vector2i.ZERO:
			continue
		var near_gate: Vector2i = gate + d
		wu.voyage.land(near_gate, island, false)
		step(-Vector2(d))
		check(code() == gates[gate] and not ui.busy(), "入口 %s %s 到 %s" % [gates[gate], gate, where()])
		check(not host.people.occupied(host.pos), "入场挡路 " + where())
		visited += 1
	print("WORLD island=", island, " visited ", visited, " explored ", explored.size())
	crossed += visited


func fill(island: bool):
	var i := 0
	while i < queue.size():
		var here: Vector2i = queue[i]
		i += 1
		for d in STEPS:
			var next: Vector2i = here + d
			if explored.has(next) or (island and not host.YAMATAI_AREA.has_point(next)):
				continue
			var f: int = host.tile_flag(next)
			if f in range(8) or f == 10 or (f == 8 and next in gates):
				add(next)
	queue.clear()


func adjacent(gate: Vector2i) -> Vector2i:
	for d in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		if gate + d in explored and host.tile_flag(gate + d) in range(8):
			return d
	return Vector2i.ZERO
