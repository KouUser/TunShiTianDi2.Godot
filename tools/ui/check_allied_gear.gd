extends "res://tools/ui/check_inventory.gd"
## 按当前入队表和隐藏招募表扫描，不给临时队单独设攻防期望值。
## 可传 -- --report=文件路径，记录每次实测的装备和攻防值。
const Book = preload("res://game/state/enemy_book.gd")
const Rescue = preload("res://game/state/changban_party.gd")
const Roster = preload("res://game/state/party_roster.gd")


# 只截取商店实际绘制的文本。保留原有的可装备判断、换装预览及增减格式。
class Offer:
	extends "res://game/ui/field_paint.gd"
	var cells := []

	func text(
		_x: float, _y: float, _w: float, value, _pt := 30, _color := WHITE, _align := 0, _offset_y := 0
	):
		cells.append(str(value))


var offer = Offer.new()
var fight
var matrix := []
var summaries := []
var deliveries := 0


func ab(unit: Dictionary) -> Array:
	return [unit.ap, unit.ac]


func check_numbers(id: int, label: String, expected: Array):
	var who: String = party.who(id) + "/" + label
	var current: Dictionary = party.stats(id)
	check(ab(current) == expected, who + " stats")
	var preview: Dictionary = field.paint.equipment_stats(id, party.loadout(id))
	check(ab(preview) == expected, who + " gear")
	var rows: Array = Book.allies(party).filter(func(a): return a.id == id)
	check(rows.size() == 1 and ab(rows[0]) == expected, who + " book")
	var unit: Dictionary = fight.unit(id, 0, 0)
	check(ab(unit) == expected and unit.weaponId == party.gear(id)[0], who + " unit")
	check([fight.combat_attack(unit), fight.combat_defense(unit)] == expected, who + " normal battle")
	matrix.append([id, label, party.gear(id), unit.ap, unit.ac])


func offer_check(id: int, k: int, slot: int, expected: Array):
	offer.p = field.current
	offer.cells.clear()
	offer._draw_equipment_offer(id, 100, k, slot, "ap" if slot == 0 else "ac", true)
	check(offer.cells == expected, "%s %s %s %s" % [party.who(id), party.item(k).name, offer.cells, expected])


func shop(id: int, weapon: int):
	var goods := [weapon, 37, 45, 51, weapon + 1, weapon - 1]
	var power: int = party.item(weapon).power
	var result := [
		[power, 0],
		[power, 10],
		[power, 20],
		[power, 35],
		[party.item(weapon + 1).power, 35],
		[party.item(weapon - 1).power, 35]
	]
	field.service({"lines": [0x49]})
	field.pages[0].extra.goods = goods
	field.market_tab(1)
	field.market_tab(0)
	for i in goods.size():
		var k: int = goods[i]
		var slot: int = party.slot(k)
		var idx: int = 0 if slot == 0 else 1
		var now: int = 0 if i == 0 else result[i - 1][idx]
		var next: int = result[i][idx]
		var prev: int = party.worn(id, slot)
		var delta: int = next - now
		var cells := [
			party.item(prev).name if prev else "无",
			str(now),
			str(next),
			("+" if delta > 0 else "") + str(delta)
		]
		var before: int = party.state.gold
		var saved: int = stock_count(prev)
		field.current.pos = i
		offer_check(id, k, slot, cells)
		choose(i)
		pick(party.who(id))
		offer_check(id, k, slot, cells)
		check(field.current.pos == 0 and field.current.rows == ["是", "否"], "default equip")
		buy_once()
		deliveries += 1
		check(party.state.gold == before - party.item(k).price and party.worn(id, slot) == k, "confirm wear")
		if prev:
			check(
				stock_count(prev) == saved and party.bag(id).has([prev, 1, false]),
				"old piece stays with wearer"
			)
		check_numbers(id, "shop" + str(i), result[i])
	field.close()


func verify_member(id: int):
	var step := failed
	party.reset(true)
	var roster = Roster.new(party)
	roster.join(id)
	var officer_name: String = party.who(id)
	var typ: int = party.officer(id).weapon
	var copper := 9 + (typ - 1) * 5
	check(typ in [1, 2, 3, 4, 5], officer_name + " weapon type")
	party.state.gold = 999999
	party.state.armory.clear()
	party.bag(id).clear()
	party.loadout(id).clear()
	var start: int = matrix.size()
	check_numbers(id, "bare", [0, 0])
	party.bag(id).assign([[copper, 1, false], [37, 1, false], [45, 1, false], [51, 1, false], [83, 1, false]])
	check_numbers(id, "bag", [0, 0])
	party.bag(id).clear()
	shop(id, copper)
	party.equip_set(id, false)
	check_numbers(id, "removed", [0, 0])
	var weapons := 0
	var best := 0
	for k in range(8, 78):
		var slot: int = party.slot(k)
		if slot < 0:
			continue
		var valid: bool = slot != 0 or party.item(k).type == typ
		check(party.compatible(id, k) == valid, officer_name + " compatible " + str(k))
		if not valid:
			offer_check(id, k, slot, ["无", "0", "无法装备"])
			continue
		if slot == 0:
			weapons += 1
			if not best or party.item(k).power > party.item(best).power:
				best = k
		var power: int = party.item(k).power
		var expected := [power, 0] if slot == 0 else [0, power]
		offer_check(id, k, slot, ["无", "0", str(power), "+" + str(power)])
		party.stash(k)
		party.equip_stock(id, k)
		check_numbers(id, "item" + str(k), expected)
		party.equip_set(id, false)
	party.stash(83)
	party.equip_stock(id, 83, 5)
	check_numbers(id, "glove", [20, 0])
	for k in [best, 43, 73, 74]:
		party.equip_stock(id, k)
	var peak := [mini(255, party.item(best).power + 20), 235]
	check_numbers(id, "peak", peak)
	var gear: Array = party.gear(id)
	party.bag(id).assign([[84, 9, false], [84, 3, false]])
	var luggage: Array = party.bag(id).duplicate(true)
	if id != 1:
		roster.arrange([1], false)
		check(id in party.state.reserve, officer_name + " reserve")
		check_numbers(id, "reserve", peak)
		roster.arrange([1, id], false)
		roster.leave([id])
		var archived: Array = Book.allies(party).filter(func(a): return a.id == id)
		check(archived.size() == 1 and ab(archived[0]) == peak, officer_name + " archived")
		roster.join(id)
		check(party.bag(id) == luggage and party.gear(id) == gear, officer_name + " restored")
		check_numbers(id, "rejoin", peak)
	fight.start(party, 0, 0)
	var live: Array = fight.sides[0].filter(func(a): return a.id == id)
	check(live.size() == 1 and ab(live[0]) == peak and live[0].weaponId == best, officer_name + " deploy")
	party.equip_set(id, false)
	check_numbers(id, "empty_again", [0, 0])
	summaries.append([id, officer_name, typ, weapons, peak, matrix.size() - start, failed - step])


func handover():
	# 物品一起交接，空栏位不从初始表补发，接手者不叠加敌将表的攻防。
	for chain in [[201, 7], [240, 32, 33], [party.LADY, 9]]:
		for empty in [false, true]:
			party.reset(true)
			var roster = Roster.new(party)
			var prev: int = chain.front()
			roster.join(prev)
			if empty:
				party.bag(prev).clear()
			elif prev != party.LADY:
				party.equip_set(prev, true)
			party.bag(prev).append([84, 9, false])
			party.bag(prev).append([84, 3, false])
			var bag: Array = party.bag(prev).duplicate(true)
			var gear: Array = party.gear(prev)
			var stock: Array = party.state.armory.duplicate(true)
			var stats := ab(party.stats(prev))
			for id in chain.slice(1):
				roster.leave([prev])
				roster.join(id, prev)
				roster.join(id, prev)
				check(not party.state.flags.left_gear.has(str(prev)), "handover once")
				check(party.bag(id) == bag and party.gear(id) == gear, "handover equipment and stacks")
				check(party.state.armory == stock and ab(party.stats(id)) == stats, "handover totals")
				prev = id


func special_cases():
	party.reset(true)
	var roster = Roster.new(party)
	roster.join(party.LADY)
	for k in [9, 19, 37, 45, 51, 83]:
		check(not party.compatible(party.LADY, k), "noncombatant")
	roster.leave([party.LADY])
	for ids in [party.Deployment.WU, party.Deployment.LU, [8, 67]]:
		party.reset(true)
		for id in ids:
			roster.join(id)
		roster.temporary_party(ids)
		var group := 29 if ids == party.Deployment.WU else (40 if ids == party.Deployment.LU else 48)
		fight.start(party, group, 0)
		check(fight.sides[0].size() == ids.size(), "special battle size")
		for unit in fight.sides[0]:
			check(ab(unit) == [0, 0], "no hidden gear")
			var attack := 100 if group == 29 else (255 if group == 40 or unit.id == 67 else 0)
			var defense := 255 if group == 40 and unit.slot < 2 else 0
			check(
				[fight.combat_attack(unit), fight.combat_defense(unit)] == [attack, defense],
				"scripted roll only"
			)
			check(ab(party.stats(unit.id)) == [0, 0], "scripted stats not persistent")
		fight.start(party, 0, 0)
		for unit in fight.sides[0]:
			check(
				[fight.combat_attack(unit), fight.combat_defense(unit)] == [0, 0], "scripted values cleared"
			)
	party.reset()
	roster.join(11)
	party.state.chapter = 4
	party.state.flags.changban = {}
	var before: Array = party.state.armory.duplicate(true)
	for group in Rescue.FOES:
		fight.fixed = group
		for id in [11, 3]:
			var u: Dictionary = fight.unit(id, 0, 0)
			check(u.weaponId == 19 and u.ap == 20 and party.worn(id, 0) == 0, "rescue temporary spear")
	fight.fixed = 0
	check(party.state.armory == before, "no spare copies")
	for id in [11, 3]:
		check(fight.unit(id, 0, 0).ap == 0 and party.stats(id).ap == 0, "rescue loan ended")
		party.stash(20)
		party.equip_stock(id, 20)
		fight.fixed = Rescue.BRIDGE
		var u: Dictionary = fight.unit(id, 0, 0)
		check(u.weaponId == 20 and u.ap == 40 and party.worn(id, 0) == 20, "rescue keeps player's weapon")
		fight.fixed = 0


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	ui.change(ui.Mode.FIELD)
	field.update_walk()
	ui.xuzhou()
	fight = field.Battle.new()
	fight.army = party
	fight.fixed = 0
	offer.army = party
	for id in range(1, party.XuShu.ID + 1):
		if Book.recruitable(id):
			verify_member(id)
	for id in Book.Rift.LETTERS:
		check(Book.recruitable(id), "missing optional role " + str(id))
	check(summaries.size() >= 55 and deliveries == summaries.size() * 6, "playable roster")
	handover()
	special_cases()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var handle := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if handle == null:
				check(false, "Cannot create --report file " + arg)
				continue
			handle.store_string(
				JSON.stringify(
					{
						"members": summaries,
						"rows": matrix,
						"purchases": deliveries,
						"checks": checks,
						"failures": failed
					}
				)
			)
			handle.close()
	print(
		"ALLIED GEAR members=",
		summaries.size(),
		" purchases=",
		deliveries,
		" states=",
		matrix.size(),
		" checks=",
		checks,
		" failures=",
		failed
	)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
