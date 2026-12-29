extends "res://game/wu/wu_stages.gd".Part
## 天下平魏后，沿用柴桑水道的收队、掌舵、靠岸与行军输入。领航是可选的。
const Stage = preload("res://game/wu/wu_stages.gd")
const Frames = preload("res://game/world/boat_frames.gd")
const Ferry = preload("res://game/world/ferry.gd")
const FLEET := [Vector2i(304, 216), Vector2i(301, 215), Vector2i(307, 215)]
const CAPTAINS := [228, 233, 234]
# 原航线有两格宽。航行跨图后停在传送格前的水面，读档和反向航行用同一个落点。
const MAINLAND := Vector2i(425, 147)
const ISLAND := Vector2i(58, 335)
const STRAITS := [Vector2i(424, 148), Vector2i(425, 148), Vector2i(58, 336), Vector2i(59, 336)]
const COURIER := 353
const STATIONS := {
	"10": Vector2i(16, 24),
	"4C": Vector2i(16, 26),
	"8E": Vector2i(18, 26),
	"90": Vector2i(16, 26),
	"83": Vector2i(17, 26),
	"8C": Vector2i(25, 39)
}
# 内陆换驿在城门外下马，入城可找门边的驿卒再换船。
const REGIONS := {
	"": ["河北中原", "巴蜀关中", "荆襄江东", "四郡海外"],
	"河北中原": ["洛阳孟津", "徐州", "青州", "北地驿路"],
	"北地驿路": ["冀州驿", "宛城", "洛阳驿", "祁山"],
	"巴蜀关中": ["成都", "涪水", "西川诸渡", "关中诸渡"],
	"西川诸渡": ["河坝", "越隽", "巴城", "汉中驿"],
	"关中诸渡": ["长安", "陈仓", "天水驿", "西北驿路"],
	"西北驿路": ["鲁城驿", "高老庄驿", "街亭", "五丈原"],
	"荆襄江东": ["夷陵", "江夏", "荆州诸渡", "柴桑"],
	"荆州诸渡": ["南郡", "樊城", "新野", "襄阳"],
	"四郡海外": ["长沙", "武陵", "桂阳", "邪马台"]
}
const HARBORS := {
	"洛阳孟津": Vector2i(280, 90),
	"徐州": Vector2i(318, 118),
	"青州": Vector2i(337, 49),
	"宛城": Vector2i(253, 82),
	"祁山": Vector2i(169, 25),
	"五丈原": Vector2i(218, 83),
	"成都": Vector2i(55, 148),
	"涪水": Vector2i(123, 161),
	"巴城": Vector2i(169, 199),
	"河坝": Vector2i(106, 122),
	"越隽": Vector2i(87, 161),
	"街亭": Vector2i(172, 104),
	"长安": Vector2i(225, 94),
	"陈仓": Vector2i(217, 105),
	"夷陵": Ferry.FAN + Vector2i.UP,  # 复用主线襄阳往返的南岸渡口
	"南郡": Vector2i(247, 225),
	"樊城": Vector2i(241, 225),
	"新野": Vector2i(233, 144),
	"江夏": Vector2i(245, 210),
	"柴桑": Vector2i(304, 217),
	"桂阳": Vector2i(297, 295),
	"长沙": Vector2i(210, 288),
	"武陵": Vector2i(261, 302),
	"襄阳": Vector2i(202, 169),
	"邪马台": Vector2i(58, 331)
}
const POSTS := {
	"冀州驿": Vector2i(319, 20),
	"汉中驿": Vector2i(119, 82),
	"洛阳驿": Vector2i(287, 121),
	"天水驿": Vector2i(193, 123),
	"鲁城驿": Vector2i(173, 63),
	"高老庄驿": Vector2i(180, 81)
}
var ferry:
	get:
		return ui.campaign.ferry
var boats := []
var ferryboat: Sprite2D


func reset():
	clear_fleet()
	if ferryboat:
		ferryboat.hide()
	ferry.setup(ui.campaign.data)


func clear_fleet():
	for boat in boats:
		boat.hide()


func restore_mooring():
	var shore: Array = ui.field.s.flags.get("moored", [])
	if shore.size() == 2 and shore[0] is int and shore[1] is int:
		ferry.canal.moored = wu.center(Vector2i(shore[0], shore[1]))


func blockade() -> bool:
	return wu.active and not progress.has("04") and not progress.has("05")


func patrol() -> bool:
	return blockade() and not host.island_view


func steer(d: Vector2) -> bool:
	var canal = ferry.canal
	if not canal.open_sea:
		return false
	var pos := Vector2i(host.pos / 16.)
	var at := pos + Vector2i(d)
	var dest: Vector2 = wu.center(at)
	if canal.riding:
		if patrol() and at in FLEET:
			if host.first_contact(d):
				hail()
			return true
		var overseas: bool = host.island_view
		if (
			(at in STRAITS and overseas == host.YAMATAI_AREA.has_point(at))
			or (overseas and not host.YAMATAI_AREA.has_point(at))
		):
			if host.first_contact(d):
				land(MAINLAND if overseas else ISLAND, not overseas, true)
			return true
		if (
			wu.active
			and not host.island_view
			and at == Stage.YILING_BANK
			and not progress.has("01")
			and not progress.has("06")
		):
			if host.first_contact(d):
				wu.quote("渡卒｜陆逊在岸上！先在旁边靠岸，再去找他。")
			return true
	elif ferry.outward.get(pos, Vector2.ZERO) == d and host.tile_flag(at) == 10:
		canal.moored = dest
	return false


func action() -> bool:
	var canal = ferry.canal
	if not canal.open_sea:
		return false
	var d: Vector2 = host.facing[0]
	var at := Vector2i(host.pos / 16.) + Vector2i(d)
	if canal.riding:
		if patrol() and at in FLEET:
			hail()
		else:
			pilot()
		return true
	if host.tile_flag(at) != 10 or host.people.occupied(wu.center(at)):
		return false
	if patrol() and at in FLEET:
		hail()
		return true
	canal.moored = wu.center(at)
	canal.orientation = d
	host.begin_party_step(canal.moored)
	host.refresh()
	return true


func pilot(area := "", previous := ""):
	var names: Array = REGIONS[area]
	var line := "船家：往哪一带？自己掌舵只管按返回。" if area.is_empty() else "船家：靠哪一处？内陆可换驿马。"
	var station: bool = ui.campaign.code in STATIONS
	if station:
		line = "驿卒：要去别处？到渡口我替您换船。"
	ui.field.start()
	ui.field.go(
		"shop",
		"换驿" if station else "领航",
		names,
		func(i):
			ui.field.close()
			var target: String = names[i]
			if target in REGIONS:
				pilot(target, area)
			else:
				lead(target),
		{"greeting": line, "cancel": ui.field.close if area.is_empty() else _up.bind(previous)}
	)


func _up(area: String):
	ui.field.close()
	for parent in REGIONS:
		if area in REGIONS[parent]:
			pilot(area, parent)
			return
	pilot()


func lead(target: String):
	if target in POSTS:
		var gate: Vector2i = POSTS[target]
		land(gate + Vector2i.DOWN, false, false)
		return
	var berth: Vector2i = Vector2i(304, 215) if target == "柴桑" and blockade() else HARBORS[target]
	if target == "柴桑" and blockade() and progress.has("02"):
		wu.ask(
			"亮青灯走芦荡，绕过火船？",
			func():
				progress.ferried = true
				land(Vector2i(309, 214), false, true),
			func(): land(berth, false, true)
		)
		return
	land(berth, target == "邪马台", true)


func land(cell: Vector2i, island: bool, aboard: bool):
	ui.field.s.flags.overseas = island
	host.history.clear()
	if host.index >= 2:
		host.open_map(host.by_code["00"], true)
	host.pos = wu.center(cell)
	host.sync_world_view()
	host.people.reset(host, host.maps[host.index])
	var canal = ferry.canal
	canal.riding = aboard
	if aboard:
		canal.moored = host.pos
	else:
		canal.moored = Vector2.ZERO
		ui.field.s.flags.erase("moored")
	host.bgm.set_aboard(aboard)
	var d := Vector2.UP if cell + Vector2i.DOWN in FLEET else Vector2.DOWN
	for step in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		if host.tile_flag(cell + step) in range(8) and not host.people.occupied(wu.center(cell + step)):
			d = Vector2(step)
			break
	host.form_up(d, true)
	host.facing.fill(d)
	ui.field.s.steps = 0
	ui.pending_field_key = 0
	host.blocked_direction = Vector2.ZERO
	host.gate_delay = .18
	host.sfx.play(host.sfx.TRAVEL)
	ui.soften_travel()
	host.refresh()


func hail():
	wu.speak(wu.chapter("04").intro, func(): wu.challenge("04"))


func _new_ship(row: int) -> Sprite2D:
	var ship := Sprite2D.new()
	ship.offset = Vector2(0, -8)
	ship.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ship.set_meta("row", row)
	ship.hide()
	host.add_world(ship)
	return ship


func _place_ship(
	ship: Sprite2D, point: Vector2, offset: int, tilted: bool, origin: Vector2, ratio: float, frame := 0
):
	if not ship.has_meta("frames"):
		ship.set_meta("frames", Frames.load_frames(true, false, ship.get_meta("row")))
	ship.texture = ship.get_meta("frames")[frame + ((int(host.elapsed * 5.) + offset) & 1)]
	Ferry.place_ship(ship, host, point, tilted, origin, ratio)


func display(tilted: bool, origin: Vector2, ratio: float):
	var outside: bool = (
		ferry.canal.open_sea
		and not host.front.wipe.hide_actors
		and not host.overview
		and host.layer_view == 0
	)
	var bank: bool = (
		outside and wu.active and not host.island_view and not progress.has("01") and not progress.has("06")
	)
	var front: Vector2 = wu.center(Stage.YILING_BANK + Vector2i.RIGHT)
	if bank and Ferry.in_view(front, host.pos) and front != ferry.canal.moored and not ferry.canal.riding:
		if not ferryboat:
			ferryboat = _new_ship(Frames.ANCHORED)
		ferryboat.show()
		_place_ship(ferryboat, front, 0, tilted, origin, ratio)
	elif ferryboat:
		ferryboat.hide()
	if not outside or not patrol():
		clear_fleet()
		return
	for i in FLEET.size():
		var point: Vector2 = wu.center(FLEET[i])
		if not Ferry.in_view(point, host.pos) or host.pos == point:
			if i < boats.size():
				boats[i].hide()
			continue
		while boats.size() <= i:
			boats.append(_new_ship(CAPTAINS[boats.size()]))
		boats[i].show()
		_place_ship(boats[i], point, i, tilted, origin, ratio)
