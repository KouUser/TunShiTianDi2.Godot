extends "res://tools/check_system.gd"


## 实际行军菜单、物品索引和存档。仅在独立测试目录运行。
func pick(label: String):
	var i: int = field.current.rows.find(label)
	check(i >= 0, "find " + label + " in " + str(field.current.rows))
	if i >= 0:
		choose(i)


func buy_once():
	check(
		field.current.id == "confirm" and field.current.rows == ["是", "否"] and field.current.pos == 0,
		"buy without moving cursor"
	)
	key(KEY_Z)
	if field.current.id == "confirm":
		check(field.current.rows == ["再买一件", "返回"] and field.current.pos == 0, "can buy again")
		key(KEY_X)
	check(field.current.id == "offers", "back to goods after one purchase")


func tab(label: String):
	if field.current.id == "bag":
		key(KEY_X)
	check(field.current.id == "packs", "directory " + label)
	pick(label)


func index_of(list: Array, k: int) -> int:
	return list.find_custom(func(r): return r[0] == k)


func enter():
	field.open_commands()
	pick("道具")


# 两种商店共用同一组选项区域。检查竖排和列表边界。
func check_shop_column():
	if not shots:
		return
	var confirming: bool = field.current.id == "confirm"
	var rows: Rect2 = field.Painter.SHOP_CHOICE_ROWS
	var first: Rect2 = field.paint.row(rows, 0, 2)
	var second: Rect2 = field.paint.row(rows, 1, 2)
	check(
		(
			first.end.y <= second.position.y
			and first.position.x == second.position.x
			and first.size == second.size
		),
		"vertical shop column"
	)
	check(Rect2(0, 0, 1280, 720).encloses(first.merge(second)), "shop choices on screen")
	var dialogue: Rect2 = field.paint.SHOP_DIALOGUE
	var choices: Rect2 = field.paint.SHOP_CHOICES
	check(
		dialogue.position.x == 100 and dialogue.position.y > 540 and dialogue.end.x < choices.position.x,
		"shop dialogue lower left"
	)
	check(
		(
			choices.end.x == 1180
			and choices.position.y == dialogue.position.y
			and choices.end.y == dialogue.end.y
		),
		"shop menu lower right"
	)
	check(choices.encloses(first.merge(second)), "shop choices follow footer")
	check(field.pages[0].rows == ["买入", "卖出"], "full buy and sell labels")
	if confirming:
		var expected := ["取消", "卖出"]
		if field.pages[0].pos == 0:
			expected = ["再买一件", "返回"] if field.current.extra.get("bought", 0) > 0 else ["是", "否"]
		check(field.current.rows == expected and field.current.pos == 0, "default choice in shop column")
	check(field.Painter.SHOP_LIST_BOTTOM < dialogue.position.y, "shop list above dialogue")


# 测试冻结了主循环，截图前让店主说完当前问句。
func shop_snap(label: String):
	if shots:
		field.advance(2.0)
		check(field.visible_letters() < 0, "complete shop line " + label)
		await snap(label)


func market_check():
	field.service({"lines": [0x49]})
	check(field.current.id == "offers" and field.pages[0].pos == 0, "buy on entry")
	key(KEY_DOWN)
	await shop_snap("buy")
	check_shop_column()
	key(KEY_RIGHT)
	check(
		field.current.id == "packs" and field.current.rows == field.names(field.s.order) + ["重要物品", "辎重"],
		"sell shares directory"
	)
	await shop_snap("sell_dialog")
	check_shop_column()
	key(KEY_DOWN)
	key(KEY_LEFT)
	check(field.current.id == "offers" and field.current.pos == 1, "retain buy selection")
	ui.touch_key(KEY_RIGHT, false)
	check(field.current.id == "packs" and field.current.pos == 1, "retain sell selection")
	tab("重要物品")
	var gold: int = field.s.gold
	pick("信")
	check(
		field.current.id == "bag" and field.s.gold == gold and field.info.contains("不能出售"),
		"key cannot be sold"
	)
	await shop_snap("sell_key")
	tab("刘备")
	await shop_snap("sell")
	pick("短剑")
	check(field.current.id == "confirm" and field.current.pos == 0, "worn sale requires explicit consent")
	await shop_snap("sale_confirm")
	check_shop_column()
	ui.touch_key(KEY_ENTER, false)
	check(party.worn(1, 0) == 8 and field.s.gold == gold, "cancel protects equipped weapon")
	pick("短剑")
	pick("卖出")
	check(
		(
			party.worn(1, 0) == 0
			and field.s.gold == gold + party.item(8).price * 192 / 256
			and party.stats(1).ap == 20
		),
		"sell equipped weapon exactly once"
	)
	check(
		party.inventory_count(1) == "9/10" and party.used_slots(1) == 6, "removing weapon changes total only"
	)
	pick("赤心丹")
	pick("卖出")
	check(
		party.bag(1)[index_of(party.bag(1), 84)][1] == 1 and party.inventory_count(1) == "9/10",
		"sale decrements stack"
	)
	tab("辎重")
	key(KEY_RIGHT)
	var item: Dictionary = field.current.extra.items[field.current.pos]
	gold = field.s.gold
	choose(field.current.pos)
	pick("卖出")
	check(field.s.gold == gold + party.sale_price(item.k), "stock on page two sells correct entry")
	field.close()
	field.service({"lines": [0x4e]})
	check(field.current.id == "offers" and field.pages[0].pos == 0, "new shop resets to buy")
	await shop_snap("supplies")
	check_shop_column()
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD, "back exits buy")


func stock_count(k: int) -> int:
	var i := index_of(field.s.armory, k)
	return 0 if i < 0 else field.s.armory[i][1]


func delivery_check():
	field.service({"lines": [0x49]})
	field.pages[0].extra.goods = party.db.shops[2]
	field.market_tab(1)
	field.market_tab(0)
	field.s.gold = 0
	choose(0)
	check(field.current.id == "offers" and field.info.contains("金钱不足"), "insufficient gold before delivery")
	field.s.gold = 16000
	var original: Dictionary = party.state.duplicate(true)
	var stock: Array = field.s.armory.duplicate(true)
	choose(0)
	check(
		field.current.id == "members" and field.current.rows == field.names(field.s.order),
		"only officers receive equipment"
	)
	await shop_snap("recipient")
	pick("刘备")
	check(
		field.current.id == "members" and "背包已满" in field.info and party.state == original,
		"full buyer stays on recipient page"
	)
	await shop_snap("buy_overflow")
	check(
		"已满" in party.buy(1, 9, party.Delivery.WEAR, 0) and party.state == original,
		"full buyer cannot bypass check"
	)
	check("已满" in party.buy(1, 9) and party.state == original, "full buyer cannot store a spare")
	check("选择武将" in party.buy(0, 9) and party.state == original, "no direct stock purchase")
	party.bag(1).assign([[84, 2, false]])
	original = party.state.duplicate(true)
	pick("刘备")
	check(
		(
			field.current.id == "confirm"
			and field.current.rows == ["是", "否"]
			and field.current.pos == 0
			and field.current.title.contains("装备")
		),
		"equip immediately defaults to yes"
	)
	await shop_snap("equip_offer")
	check_shop_column()
	key(KEY_X)
	check(field.current.id == "members" and party.state == original, "back cancels without charge")
	pick("刘备")
	buy_once()
	check(
		party.worn(1, 0) == 9 and party.bag(1) == [[84, 2, false], [8, 1, false]],
		"old sword stays with buyer"
	)
	check(
		field.s.gold == 16000 - party.item(9).price and field.s.armory == stock,
		"one payment, no stock changes"
	)
	await shop_snap("equipped")
	var gold: int = field.s.gold
	choose(0)
	pick("关羽")
	check(field.current.pos == 0, "yes is always first")
	key(KEY_Z)
	check(
		field.current.id == "confirm" and field.info.contains("不能装备") and field.s.gold == gold,
		"invalid wear not charged"
	)
	pick("否")
	check(
		(
			field.current.id == "offers"
			and index_of(party.bag(2), 9) >= 0
			and party.worn(2, 0) != 9
			and field.s.gold == gold - party.item(9).price
		),
		"incompatible officer can buy without wearing"
	)
	choose(0)
	check(field.current.extra.ids[field.current.pos] == 2, "remember receiver")
	pick("刘备")
	check(field.current.pos == 0, "yes restored after buying with no")
	key(KEY_DOWN)
	await shop_snap("buy_no")
	key(KEY_Z)
	check(
		field.current.id == "offers" and party.worn(1, 0) == 9 and party.bag(1).count([9, 1, false]) == 1,
		"no buys a spare without repeat"
	)
	check(
		field.s.armory == stock and field.s.gold == gold - 2 * party.item(9).price,
		"personal purchases never touch stock"
	)
	field.close()
	enter()
	tab("刘备")
	pick("短剑")
	pick("装备")
	check(
		field.current.id == "confirm" and field.current.rows == ["是", "否"] and field.current.pos == 0,
		"manual replacement defaults to yes"
	)
	await snap("manual_equip")
	original = party.state.duplicate(true)
	pick("否")
	check(field.current.id == "item" and party.state == original, "manual no keeps both items in place")
	pick("装备")
	check(field.current.pos == 0, "manual replacement reopens on yes")
	key(KEY_X)
	check(field.current.id == "item" and party.state == original, "manual back does not swap")
	field.close()
	field.service({"lines": [0x4e]})
	gold = field.s.gold
	var old := stock_count(84)
	choose(0)
	pick("辎重")
	await shop_snap("supply_stock")
	check_shop_column()
	buy_once()
	check(
		stock_count(84) == old + 1 and field.s.gold == gold - party.item(84).price, "store supplies directly"
	)
	choose(0)
	pick("刘备")
	buy_once()
	check(
		party.bag(1)[index_of(party.bag(1), 84)][1] == 3 and field.s.gold == gold - 2 * party.item(84).price,
		"top up personal stack"
	)
	field.pages[0].extra.goods = party.db.shops[11]
	field.market_tab(1)
	field.market_tab(0)
	gold = field.s.gold
	stock = field.s.armory.duplicate(true)
	choose(field.current.extra.goods.find(81))
	check(not field.current.rows.has("辎重"), "treasure in supply store is equipment")
	pick("刘备")
	key(KEY_Z)
	check(
		field.current.id == "treasure_slot" and field.current.rows.size() == 2, "select treasure to replace"
	)
	await shop_snap("replace_treasure")
	key(KEY_X)
	check(
		field.current.id == "confirm" and field.current.pos == 0 and field.s.gold == gold,
		"cancel slot is free"
	)
	key(KEY_Z)
	choose(1)
	check(
		(
			field.current.id == "offers"
			and party.gear(1).slice(4) == [83, 81]
			and party.bag(1).has([78, 1, false])
		),
		"selected treasure goes in bag"
	)
	check(
		party.used_slots(1) == 6 and field.s.gold == gold - party.item(81).price and field.s.armory == stock,
		"treasure fills last space once"
	)
	gold = field.s.gold
	choose(field.current.pos)
	pick("刘备")
	check(
		field.current.id == "members" and field.info.contains("已满") and field.s.gold == gold,
		"full bag blocks treasure"
	)
	party.bag(1).pop_back()
	pick("刘备")
	key(KEY_Z)
	check(field.info.contains("已经装备") and field.s.gold == gold, "avoid duplicate treasure")
	field.close()
	if shots:
		field.pixel = true
		field.service({"lines": [0x49]})
		var k: int = field.current.extra.goods[0]
		var receiver: int = field.s.order.back()
		party.bag(receiver).clear()
		ui.touch_key(KEY_ENTER, false)
		ui.touch_key(KEY_UP, false)
		ui.touch_key(KEY_ENTER, false)
		check(field.current.id == "confirm" and field.current.pos == 0, "pad receiver")
		await shop_snap("shop_pixel")
		ui.touch_key(KEY_DOWN, false)
		ui.touch_key(KEY_ENTER, false)
		check(
			(
				field.current.id == "offers"
				and field.s.gold == gold - party.item(k).price
				and party.bag(receiver).has([k, 1, false])
			),
			"pad no buys once"
		)
		check(field.s.armory == stock, "pad purchase preserves stock")
		field.close()
		field.pixel = false


func key_inventory_check():
	party.reset()
	var records = field.records
	var roster = ui.campaign.roster
	var invalid: Dictionary = records.snapshot().duplicate(true)
	invalid.state.erase("key_items")
	check(not records.valid(invalid), "shared inventory is required")
	var s: Dictionary = field.s
	var keys := [0x63, 0x64, 0x6e, 0x70, 0x72, 0x7a]
	for item in keys:
		check(party.receive_key(item), "add shared item " + str(item))
	s.members["1"].bag = [[84, 1, false], [85, 1, false], [86, 1, false], [87, 1, false]]
	s.members["1"].wear = [[83, 1, true, 4], [78, 1, true, 5]]
	s.order.erase(3)
	s.reserve = [3]
	s.members["3"].bag = [[0x66, 1, false]]
	s.store = [[89, 2, false]]
	s.armory = [[90, 3, false], [0x71, 1, false]]
	s.flags.left_gear = {"201": [[91, 4, false]]}
	s.flags.chapter_two_liu = {"order": [1], "reserve": [], "members": {"1": s.members["1"]}}
	check(records.write(8) and records.restore(8), "separate inventories restored")
	check(
		keys.all(func(k): return roster.carries(k)) and not roster.carries(0x7b), "no spent letters reissued"
	)
	check(
		party.used_slots(1) == 6 and party.gear(1).slice(4) == [83, 78] and party.bag(1).size() == 4,
		"treasures occupy two slots"
	)
	check(
		(
			party.bag(3) == [[0x66, 1, false]]
			and field.s.store == [[89, 2, false]]
			and field.s.armory == [[90, 3, false], [0x71, 1, false]]
		),
		"no redistribution"
	)
	check(
		not party.can_carry(1, 0x70) and not party.give(field.s.key_items, 84),
		"no personal or ordinary slot for shared items"
	)
	check(
		(
			party.move_item(field.s.key_items, 0, 0).contains("不能")
			and party.move_item(field.s.key_items, 0, 2).contains("不能")
		),
		"no movement to stock or people"
	)
	check(
		(
			party.transfer(field.s.key_items, 0, field.s.store).contains("不能")
			and party.transfer(party.bag(1), 0, field.s.key_items).contains("不能")
		),
		"no transfer in either direction"
	)
	check(
		field.s.key_items == keys and records.write(9) and records.restore(9) and field.s.key_items == keys,
		"stable shared save"
	)
	var fresh: Dictionary = records.snapshot().duplicate(true)
	var current: Dictionary = fresh.state
	for list in [
		current.members["1"].bag,
		current.members["3"].bag,
		current.store,
		current.armory,
		current.flags.left_gear["201"],
		current.flags.chapter_two_liu.members["1"].bag
	]:
		list.append([0x70, 1, false])
		check(not records.valid(fresh), "new saves forbid keys outside shared inventory")
		list.pop_back()
	check(records.valid(fresh), "clean shared inventory valid")
	check(
		(
			roster.remove_item(0x71)
			and not roster.remove_item(0x71)
			and records.write(9)
			and records.restore(9)
			and not roster.carries(0x71)
		),
		"no consumed book on reload"
	)
	for bad in [[84], [0x72, 0x72], [0x71], [0x6a], [0x77], ["110"], [[0x64, 1, false]]]:
		var malformed: Dictionary = records.snapshot().duplicate(true)
		malformed.state.key_items = bad
		check(not records.valid(malformed), "reject invalid shared record " + str(bad))
	check(
		roster.remove_item(0x64) and records.write(9) and records.restore(9) and not roster.carries(0x64),
		"no reissue after load"
	)


func battle_items_check():
	party.reset()
	var roster = ui.campaign.roster
	var records = field.records
	roster.join(8)
	for k in [0x64, 0x71, 0x70, 0x6a, 0x77]:
		check(roster.give(k), "receive story item " + str(k))
	check(records.write(8) and records.restore(8), "read current battle items")
	check(
		field.s.key_items == [0x64, 0x70] and party.bag_index(1, 0x77) >= 0,
		"preserve other keys and issue bag to fighter"
	)
	check(party.bag_index(8, 0x71) >= 0 and party.bag_index(8, 0x6a) >= 0, "books go to Kongming")
	enter()
	tab(party.who(8))
	await snap("personal_books")
	pick("秘法书")
	check(field.current.rows == ["使用", "转交", "放入辎重"], "safe battle supply actions")
	pick("使用")
	check(field.info.contains("战斗") and party.bag_index(8, 0x71) >= 0, "no field activation")
	pick("秘法书")
	pick("转交")
	pick(party.who(3))
	check(party.bag_index(8, 0x71) < 0 and party.bag_index(3, 0x71) >= 0, "personal transfer")
	pick("六甲天书")
	pick("放入辎重")
	tab("辎重")
	pick("六甲天书")
	check(field.current.rows == ["转交"], "protected in stock")
	pick("转交")
	pick(party.who(8))
	check(party.bag_index(8, 0x6a) >= 0 and not field.s.armory.has([0x6a, 1, false]), "retrieve from stock")
	tab(party.who(1))
	pick("锦囊")
	pick("放入辎重")
	field.close()
	party.transfer(party.bag(8), party.bag_index(8, 0x6a), field.s.store, 64)
	check(records.write(8) and records.restore(8), "reload split battle items")
	check(
		(
			field.s.store.has([0x6a, 1, false])
			and field.s.armory.has([0x77, 1, false])
			and party.bag_index(3, 0x71) >= 0
		),
		"reload preserves storage and carrier"
	)
	check(
		party.bag_index(8, 0x6a) < 0 and party.bag_index(8, 0x71) < 0 and field.s.key_items == [0x64, 0x70],
		"no auto reclaim on load"
	)
	roster.leave([3])
	roster.join(3)
	check(
		party.bag_index(3, 0x71) < 0 and field.s.armory.count([0x71, 1, false]) == 1,
		"departing carrier returns exactly one book"
	)
	for k in [0x6a, 0x71, 0x77]:
		check(
			not party.important(k) and not party.receive_key(k) and party.sale_price(k) == 0,
			"not a key or for sale " + str(k)
		)
		check(
			party.needed_for_battle(k) and field.paint.item_hint(k).contains("　"),
			"protect pending battle item " + str(k)
		)
	field.s.flags.merge({"done_28": true, "done_42": true, "done_112": true}, true)
	for k in [0x6a, 0x71, 0x77]:
		check(not party.needed_for_battle(k), "no discard restriction after battle " + str(k))
	party.reset(true)
	for i in 6 - party.used_slots(1):
		check(party.give(party.bag(1), 84 + i), "prepare full party")
	check(party.used_slots(1) == 6, "party is full")
	var full: Array = party.bag(1).duplicate(true)
	var before: Array = field.s.armory.duplicate(true)
	check(roster.give(0x71) and roster.give(0x77), "gifts to full team")
	check(
		party.collect("book", 0x6a).contains("六甲天书") and party.collect("book", 0x6a).contains("没有"),
		"full party can collect once"
	)
	var stored: Array = before + [[0x71, 1, false], [0x77, 1, false], [0x6a, 1, false]]
	check(field.s.armory == stored and party.bag(1) == full, "stock fallback without losing supplies")
	check(
		party.move_item(field.s.armory, before.size(), 1).contains("已满") and field.s.armory == stored,
		"no loss on full recipient"
	)


func storage_and_discard_check():
	for k in [0x71, 0x6a, 0x77]:
		party.reset(true)
		party.bag(1).clear()
		var name: String = party.item(k).name
		check(party.give(party.bag(1), k), name + " personal")
		field.service({"lines": [0x8c]})
		choose(0)
		choose(0)
		check(field.current.id == "deposit" and field.current.rows == [name], name + " deposit menu")
		choose(0)
		check(field.s.store == [[k, 1, false]] and party.bag(1).is_empty(), name + " deposited")
		key(KEY_X)
		choose(1)
		check(field.current.id == "withdraw" and field.current.rows == [name], name + " withdrawal menu")
		choose(0)
		choose(0)
		check(field.s.store.is_empty() and party.bag(1) == [[k, 1, false]], name + " retrieved")
		field.close()
		enter()
		tab(party.who(1))
		pick(name)
		check(field.current.rows == ["使用", "转交", "放入辎重"], name + " personal protected")
		pick("放入辎重")
		tab("辎重")
		pick(name)
		check(field.current.rows == ["转交"], name + " stock protected")
		key(KEY_X)
		field.s.flags[{0x71: "done_28", 0x6a: "done_112", 0x77: "done_42"}[k]] = true
		pick(name)
		check(field.current.rows == ["转交", "丢弃"], name + " unlock discard only after battle")
		pick("转交")
		pick(party.who(1))
		tab(party.who(1))
		pick(name)
		pick("丢弃")
		pick("丢弃")
		check(not ui.campaign.roster.carries(k), name + " discard after battle")
		field.close()


func book_discard_check():
	for k in range(0x66, 0x6a):
		party.reset(true)
		party.bag(1).assign([[k, 1, false]])
		enter()
		tab(party.who(1))
		pick(party.item(k).name)
		check("丢弃" not in field.current.rows, "protected spell book in pack " + str(k))
		pick("放入辎重")
		tab("辎重")
		pick(party.item(k).name)
		check("丢弃" not in field.current.rows, "protected spell book in stock " + str(k))
		field.close()
		field.discard_one(field.s.armory, index_of(field.s.armory, k))
		check(not field.s.has("dropped") and stock_count(k) == 1, "book survives direct discard " + str(k))


func dropped_check():
	party.reset(true)
	party.bag(1).assign([[84, 2, false], [92, 1, false]])
	app.open_map(app.by_code["90"])
	app.place_test(19, 8)
	var first: String = field.search_key(app.pos)
	enter()
	tab(party.who(1))
	pick(party.item(84).name)
	pick("丢弃")
	key(KEY_X)
	check(not field.s.has("dropped") and party.bag(1)[0][1] == 2, "cancel discard")
	pick("丢弃")
	pick("丢弃")
	field.close()
	check(field.s.get("dropped", []) == [first, 84] and party.bag(1)[0][1] == 1, "one from a stack")
	app.place_test(19, 9)
	app.facing[0] = Vector2.UP
	field.investigate()
	finish_text()
	check(field.s.get("dropped", []) == [first, 84] and party.bag(1)[0][1] == 1, "never from adjacent tile")
	var second: String = field.search_key(app.pos)
	enter()
	tab(party.who(1))
	pick(party.item(92).name)
	pick("丢弃")
	pick("丢弃")
	field.close()
	check(
		field.s.get("dropped", []) == [second, 92] and index_of(party.bag(1), 92) < 0, "replace previous drop"
	)
	check(field.records.write(9), "save ground item " + field.records.save_error)
	app.place_test(19, 8)
	field.investigate()
	finish_text()
	check(field.s.get("dropped", []) == [second, 92] and party.bag(1)[0][1] == 1, "previous drop gone")
	field.s.erase("dropped")
	check(field.records.restore(9) and field.s.get("dropped", []) == [second, 92], "restore ground item")
	fill_officer(1)
	var old: int = stock_count(92)
	check(field.investigate(), "search after reload")
	finish_text()
	check(
		not field.s.has("dropped") and stock_count(92) == old + 1 and not field.s.found.has(second),
		"full pack to stock"
	)
	field.investigate()
	finish_text()
	check(stock_count(92) == old + 1, "no repeated pickup")
	enter()
	tab("辎重")
	pick(party.item(92).name)
	pick("丢弃")
	pick("丢弃")
	field.close()
	check(stock_count(92) == old and field.s.get("dropped", []) == [second, 92], "drop from stock")
	party.bag(1).clear()
	field.investigate()
	finish_text()
	check(index_of(party.bag(1), 92) >= 0 and not field.s.has("dropped"), "recovered to pack")
	field.records.erase(9)


func fill_officer(id: int):
	party.bag(id).clear()
	while party.used_slots(id) < party.LIMIT:
		party.bag(id).append([84, 9, false])


func overflow_check():
	party.reset()
	var roster = ui.campaign.roster
	roster.join(8)
	fill_officer(1)
	fill_officer(8)
	party.bag(2).clear()
	var members_before: Dictionary = field.s.members.duplicate(true)
	var invalid: Dictionary = field.records.snapshot().duplicate(true)
	invalid.state.key_items = [0x64, 0x71, 0x6a, 0x77]
	check(
		not field.records.valid(invalid) and field.s.members == members_before,
		"battle items need inventory slots"
	)
	check(roster.give(0x71) and roster.give(0x77), "full intended recipients accept gifts")
	check(party.collect("valley", 0x6a).contains("辎重"), "full strategist receives book in stock")
	check(
		field.s.members == members_before and field.s.store.is_empty(),
		"books and bag skip other officers and vault"
	)
	for k in [0x71, 0x6a, 0x77]:
		check(stock_count(k) == 1, "one new item in stock " + str(k))
	check(
		party.collect("chest", 98).contains("辎重") and stock_count(98) == 1, "full leader with a free teammate"
	)
	check(
		not party.bag(2) and party.collect("chest", 98).contains("没有") and stock_count(98) == 1,
		"chest delivers once"
	)
	field.s.store.append([0x55, 2, false])
	field.service({"lines": [0x8c]})
	choose(1)
	choose(0)
	pick(party.who(1))
	check(
		stock_count(0x55) == 1 and field.s.store == [[0x55, 1, false]] and field.s.members == members_before,
		"withdraw one to stock if full"
	)
	field.close()
	field.s.gold = 100000
	field.service({"lines": [0x4e]})
	var gold: int = field.s.gold
	var old_count := stock_count(84)
	pick(field.current.rows[0])
	pick(party.who(1))
	check(
		field.current.id == "confirm" and field.current.title.contains("辎重"),
		"stock destination before paying"
	)
	key(KEY_X)
	check(field.s.gold == gold and stock_count(84) == old_count, "cancel supply purchase into stock")
	pick(party.who(1))
	buy_once()
	check(
		field.s.gold == gold - party.item(84).price and stock_count(84) == old_count + 1,
		"paid once for overflow supply"
	)
	check(field.s.members == members_before, "no rearrangement on purchase")
	field.pages[0].extra.goods = party.db.shops[11]
	field.market_tab(1)
	field.market_tab(0)
	gold = field.s.gold
	old_count = stock_count(81)
	choose(field.current.extra.goods.find(81))
	pick(party.who(1))
	check(field.current.id == "members" and field.info.contains("已满"), "no empty slot for treasure")
	check(
		stock_count(81) == old_count and field.s.gold == gold and field.s.members == members_before,
		"full pack blocks purchase and stock fallback"
	)
	field.close()
	# 让战利品表实际命中赤心丹，确认全队已满时仍会记录这次掉落。
	for id in field.s.order:
		fill_officer(id)
	var b = preload("res://game/battle/battle.gd").new()
	b.start(party, 0, 0)
	party.rng.seed = 0x6a77
	old_count = stock_count(84)
	for i in 512:
		b.result = ""
		b.roll_drop()
		if stock_count(84) > old_count:
			break
	check(
		stock_count(84) == old_count + 1 and b.result.contains("辎重"),
		"no lost random drop with every officer full"
	)
	party.reset()
	fill_officer(1)
	roster.join(201)
	party.bag(201).assign([[98, 9, false]])
	old_count = stock_count(98)
	roster.return_guest(201)
	check(
		stock_count(98) == old_count + 9 and field.s.store.is_empty(),
		"return all guest supplies to stock rather than vault"
	)


func transfer_count_check():
	party.reset()
	field.s.armory.clear()
	for id in field.s.order:
		party.loadout(id).clear()
		party.bag(id).clear()
	party.bag(1).append([84, 9, false])
	party.loadout(2).append(party.wear_row(83, party.TREASURE))
	party.bag(2).assign([[84, 7, false], [84, 6, false], [85, 9, false], [86, 9, false], [89, 9, false]])
	fill_officer(3)
	check(
		party.carry_capacity(2, 84) == 5 and party.carry_capacity(2, 8) == 0,
		"count partial stacks and worn treasure"
	)
	var before: Dictionary = field.s.duplicate(true)
	for n in [-1, 0, 6, 10]:
		party.move_item(party.bag(1), 0, 2, n)
		check(field.s == before, "reject invalid batch before changing either bag " + str(n))
	enter()
	tab(party.who(1))
	pick("赤心丹")
	pick("转交")
	await snap("pass_capacity")
	pick(party.who(3))
	check(
		field.current.id == "pass_item" and field.info.contains("已满") and field.s.armory.is_empty(),
		"full recipient keeps batch with sender"
	)
	pick(party.who(2))
	check(
		field.current.id == "item_count" and field.current.rows == [1, 2, 3, 4, 5] and field.current.pos == 4,
		"maximum that fits"
	)
	key(KEY_RIGHT)
	check(field.current.pos == 0, "wrap maximum to one")
	key(KEY_LEFT)
	key(KEY_X)
	check(
		field.current.id == "pass_item" and field.current.pos == 0 and party.bag(1)[0][1] == 9,
		"cancel restores recipient selection"
	)
	key(KEY_Z)
	key(KEY_LEFT)
	key(KEY_LEFT)
	await snap("pass_count")
	ui.touch_key(KEY_LEFT, false)
	check(field.current.pos == 1, "decrease quantity")
	ui.touch_key(KEY_RIGHT, false)
	check(field.current.pos == 2, "increase quantity")
	ui.touch_key(KEY_ENTER, false)
	check(
		party.bag(1) == [[84, 6, false]] and party.bag(2)[0][1] == 9 and party.bag(2)[1][1] == 7,
		"three split between partial stacks"
	)
	check(field.current.id == "bag" and field.info.contains("×3"), "partial transfer returns to item")
	pick("赤心丹")
	pick("放入辎重")
	ui.touch_key(KEY_X, false)
	check(field.current.id == "item" and stock_count(84) == 0, "cancel stock deposit")
	key(KEY_Z)
	key(KEY_Z)
	check(
		party.bag(1).is_empty() and stock_count(84) == 6 and field.current.id == "packs",
		"deposit entire stack"
	)
	tab("辎重")
	pick("赤心丹")
	pick("转交")
	pick(party.who(2))
	choose(0)
	pick("赤心丹")
	pick("转交")
	pick(party.who(2))
	check(field.current.id == "item_count" and field.current.rows == [1], "show when only one fits")
	await snap("pass_one")
	key(KEY_Z)
	check(party.bag(2)[1][1] == 9 and stock_count(84) == 4, "only accepted quantity removed")
	field.close()
	party.stash(84, 56)
	party.stash(8, 3)
	enter()
	tab("辎重")
	pick("赤心丹")
	pick("转交")
	pick(party.who(1))
	check(field.current.pos == 53, "six empty slots take 54 doses")
	await snap("pass_large")
	choose(19)
	check(
		party.bag(1) == [[84, 9, false], [84, 9, false], [84, 2, false]] and stock_count(84) == 40,
		"split large stock into personal stacks"
	)
	pick("短剑")
	pick("转交")
	pick(party.who(1))
	key(KEY_Z)
	check(
		party.bag(1).count([8, 1, false]) == 3 and stock_count(8) == 0, "spare weapons occupy separate slots"
	)
	field.close()
	var packed: Array = party.bag(1).duplicate(true)
	check(
		(
			field.records.write(8)
			and field.records.restore(8)
			and party.bag(1) == packed
			and stock_count(84) == 40
		),
		"batch transfers persist"
	)


func large_stock_check():
	party.reset(true)
	field.s.armory.clear()
	party.bag(1).clear()
	var ids := []
	var large := 4294967307
	for k in range(8, 128):
		if party.important(k) or not party.item(k).name:
			continue
		ids.append(k)
		if k in party.Items.STORY_ITEMS:
			party.stash(k)
		else:
			party.stash(k, large - 1)
			check(party.give(field.s.armory, k) and stock_count(k) == large, "merge large quantity " + str(k))
	var expected: Array = field.s.armory.duplicate(true)
	check(ids.size() > 90 and expected.size() == ids.size(), "every available item type in one stock")
	check(
		field.records.write(7) and field.records.restore(7) and field.s.armory == expected,
		"large stock round trip"
	)
	enter()
	tab("辎重")
	var pages := ceili(float(ids.size()) / field.packs.PAGE)
	var visited := []
	for page in pages:
		check(field.current.pos == page * field.packs.PAGE, "full stock page " + str(page))
		for i in range(field.current.pos, mini(ids.size(), field.current.pos + field.packs.PAGE)):
			var e: Dictionary = field.current.extra.items[i]
			check(
				e.k not in visited and e.k == field.s.armory[e.index][0] and e.count == stock_count(e.k),
				"stock index " + str(i)
			)
			visited.append(e.k)
		if page == pages - 1:
			await snap("stock_last")
		key(KEY_RIGHT)
	check(field.current.pos == 0 and visited.size() == ids.size(), "wrap to first page")
	key(KEY_LEFT)
	check(field.current.pos == (pages - 1) * field.packs.PAGE, "previous from first reaches last page")
	var last: Dictionary = field.current.extra.items[field.current.pos]
	var before := stock_count(last.k)
	key(KEY_Z)
	pick("转交")
	pick(party.who(1))
	if before > 1:
		check(
			field.current.id == "item_count" and field.current.rows.size() == party.carry_capacity(1, last.k),
			"large stock bounded by personal capacity"
		)
		choose(0)
	check(
		stock_count(last.k) == before - 1 and party.bag_index(1, last.k) >= 0,
		"move exactly one from last page"
	)
	field.close()
	check(
		(
			field.records.write(7)
			and field.records.restore(7)
			and stock_count(last.k) == before - 1
			and party.bag_index(1, last.k) >= 0
		),
		"stock change and carrier persist"
	)
	print("STOCK types=", ids.size(), " pages=", pages, " quantity=", large)


func important_check():
	party.reset(true)
	# 三页独立物品，连同旧物品表中没有剧情来源的信一并检查。
	var contents: Array = party.bag(1).duplicate(true)
	var descriptions := {}
	for k in party.db.items.size():
		if not party.important(k):
			continue
		var hint: String = field.paint.item_hint(k)
		var label: String = party.item(k).name
		check(
			(
				hint.begins_with(label + "　")
				and hint.length() > label.length() + 5
				and not hint.contains("剧情中使用")
			),
			"key description " + label
		)
		check(not descriptions.has(hint), "distinct description " + str(k))
		descriptions[hint] = k
		check(ui.campaign.roster.give(k) and ui.campaign.roster.carries(k), "receive " + label)
	check(descriptions.size() == 22, "all key items")
	check(
		field.s.key_items.size() == 22 and field.s.store.is_empty() and party.bag(1) == contents,
		"all keys independent of personal and vault inventory"
	)
	enter()
	tab("重要物品")
	check(field.current.rows.size() == 22, "preview all keys")
	for e in field.current.extra.items:
		check(
			not e.has("id") and not e.has("list") and not e.has("place"),
			"no owner or transferable reference " + str(e.k)
		)
		pick_key(e.k)
	field.current.pos = 0
	key(KEY_RIGHT)
	check(field.current.extra.items[field.current.pos].k == 0x73, "second page branch")
	await snap("key_branch")
	key(KEY_Z)
	check(field.current.id == "bag" and field.info.is_empty(), "select key without actions or holder")
	await snap("key_readonly")
	key(KEY_RIGHT)
	check(field.current.extra.items[field.current.pos].k == 0x7e, "third page medical letter")
	for i in 4:
		key(KEY_UP)
	check(
		field.current.extra.items[field.current.pos].k == 0x7a and field.paint.item_hint(0x7a).contains("孟达"),
		"second letter on previous page"
	)
	await snap("key_letter")
	key(KEY_LEFT)
	for i in 2:
		key(KEY_UP)
	check(
		field.current.extra.items[field.current.pos].k == 0x6c and field.paint.item_hint(0x6c).contains("取"),
		"spring water needed"
	)
	field.s.flags.spring_water = true
	field.queue_redraw()
	check(field.paint.item_hint(0x6c).contains("已盛满"), "spring water collected")
	await snap("key_water")
	field.close()


func pick_key(k: int):
	var i: int = field.current.extra.items.find_custom(func(e): return e.k == k)
	choose(i)
	if k in [0x6e, 0x6f]:
		check(field.current.id == "item" and field.current.rows == ["查看"], "map only permits viewing")
		key(KEY_Z)
		check(field.current.id == "march_map", "open map " + str(k))
		key(KEY_X)
		key(KEY_X)
	check(
		field.current.id == "bag" and field.current.pos == i and field.s.key_items.size() == 22,
		"read only " + str(k)
	)


func guest_shop_check():
	var battle = field.Battle.new()
	battle.army = party
	var saved: Dictionary = party.state.duplicate(true)
	field.s.gold = 999999
	for id in [32, 33] + party.Deployment.WU + party.Deployment.LU:
		field.s.chapter = 5 if id in party.Deployment.LU else (4 if id in party.Deployment.WU else 2)
		if field.s.chapter == 5:
			field.s.flags.vanguard = [1, 2, 3]
		field.s.order = [id, 1]
		field.s.members[str(id)] = {"hp": party.maximum(id), "bag": [], "wear": []}
		var raw: Dictionary = party.officer(id)
		var base: Dictionary = party.stats(id)
		check(base.ap == 0 and base.ac == 0, "guest base " + str(id))
		var weapon: int = {1: 9, 2: 14, 3: 19}[raw.weapon]
		var goods := [weapon, 37, 45, 51]
		field.service({"lines": [0x49]})
		field.pages[0].extra.goods = goods
		field.market_tab(1)
		field.market_tab(0)
		for k in goods:
			var slot: int = party.slot(k)
			var before: Dictionary = party.stats(id)
			var attr := "ap" if slot == 0 else "ac"
			var preview: Dictionary = party.stats(id, party.replacement(party.gear(id), slot, k))
			check(
				not party.worn(id, slot) and preview[attr] - before[attr] == party.item(k).power,
				"guest empty slot " + str([id, k])
			)
			choose(goods.find(k))
			pick(party.who(id))
			buy_once()
			var unit: Dictionary = battle.unit(id, 0, 0)
			check(
				party.stats(id) == preview and unit.ap == preview.ap and unit.ac == preview.ac,
				"preview, buy and deploy " + str([id, k])
			)
		if id in [32, 33]:
			check(party.stats(id).ap == 20 and party.stats(id).ac == 35, "Yan/Wen spear and armor")
		var cap: Dictionary = party.stats(id, party.replacement(party.gear(id), 0, weapon + 1))
		check(cap.ap == party.item(weapon + 1).power, "replace without stacking")
		field.close()
	party.state = saved
	field.update_walk()


func fallen_pack_check():
	var saved: Dictionary = party.state.duplicate(true)
	party.set_troops(2, 0)
	party.bag(2).assign([[0x62, 1, false], [0x54, 1, false], [0x5d, 1, false]])
	party.bag(1).clear()
	var bag: Array = party.bag(2).duplicate(true)
	for i in 3:
		var result: String = party.use_item(2, i, 2 if i == 0 else 1, true)
		check(
			"阵亡" in result and not party.standing(2) and party.bag(2) == bag,
			"fallen owner denied before consumption " + str(i)
		)
	enter()
	tab(party.who(2))
	for k in [0x54, 0x5d, 0x62]:
		pick(party.item(k).name)
		pick("使用")
		check(
			(
				field.current.id == "item"
				and "阵亡" in field.info
				and not field.inn.active
				and party.bag(2) == bag
			),
			"no target selection or camping by fallen owner " + str(k)
		)
		if k != 0x62:
			key(KEY_X)
	pick("转交")
	pick(party.who(1))
	check(party.bag_index(2, 0x62) < 0 and party.bag_index(1, 0x62) >= 0, "transfer away from fallen officer")
	tab(party.who(1))
	for id in [1, 2]:
		pick(party.item(0x62).name)
		pick("使用")
		check(field.current.id == "pass_item", "living officer selects target")
		pick(party.who(id))
		check(
			(party.bag_index(1, 0x62) < 0) == (id == 2) and party.standing(2) == (id == 2),
			"only consume for fallen target " + str(id)
		)
	check(party.member(2).hp == mini(400, party.maximum(2)), "restore up to 400 troops")
	field.close()
	party.state = saved
	field.update_walk()


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	ui.xuzhou()
	fallen_pack_check()
	guest_shop_check()
	var roster = ui.campaign.roster
	for id in [7, 9, 11, 12]:
		roster.join(id)
	for k in [78, 83]:
		party.stash(k)
	party.equip_set(1, true)
	for k in [0x54, 0x5e, 0x5c]:
		party.give(party.bag(1), k)
	party.give(party.bag(1), 0x54)
	for k in [0x64, 0x70, 0x6e, 0x72]:
		roster.give(k)
	for k in [0x10, 9, 10, 11, 12, 15, 17, 19, 20, 21, 22, 25, 29, 33, 37, 44, 52, 80, 81, 82]:
		party.stash(k)
	check(
		party.used_slots(1) == 6 and not party.can_carry(1, 0x55) and party.can_carry(1, 0x54),
		"six, stack room, treasures"
	)
	check(party.inventory_count(1) == "10/10", "four armor slots plus six pack slots, treasure counted once")
	var original: Dictionary = party.state.duplicate(true)
	await delivery_check()
	party.state = original.duplicate(true)
	await market_check()
	party.state = original
	enter()
	check(field.current.rows == field.names(party.state.order) + ["重要物品", "辎重"], "active party order")
	await snap("directory")
	key(KEY_RIGHT)
	check(
		field.current.rows.slice(0, 6) == party.gear(1).map(func(k): return party.item(k).name), "gear first"
	)
	check("信" not in field.current.rows and field.current.rows.size() == 10, "keys consume no personal slots")
	await snap("personal")
	var before: Array = party.loadout(1).duplicate(true)
	var stock: Array = party.state.armory.duplicate(true)
	choose(0)
	check(field.current.rows == ["转交", "卸下", "丢弃", "放入辎重"], "worn commands")
	await snap("actions")
	pick("卸下")
	check(
		(
			not party.worn(1, 0)
			and stock_count(8) == 1
			and party.used_slots(1) == 6
			and field.info.contains("辎重")
		),
		"full pack unequip to stock"
	)
	tab("辎重")
	pick("短剑")
	pick("装备")
	pick("刘备")
	check(party.loadout(1) == before and party.state.armory == stock, "restore weapon straight from stock")
	tab("刘备")
	pick("项羽护手")
	pick("卸下")
	check(not party.worn(1, 4) and party.used_slots(1) == 6, "treasure keeps slot")
	pick("项羽护手")
	pick("装备")
	check(party.worn(1, 4) == 83 and party.used_slots(1) == 6, "personal treasure at capacity")
	tab("辎重")
	pick("赤兔马")
	pick("装备")
	pick("刘备")
	check(field.current.id == "treasure_slot", "choose replacement at capacity")
	choose(1)
	check(
		(
			party.gear(1).slice(4) == [83, 80]
			and party.used_slots(1) == 6
			and party.state.armory.has([78, 1, false])
		),
		"full pack single replacement"
	)
	pick("孟德新书")
	pick("装备")
	pick("刘备")
	choose(1)
	check(party.gear(1).slice(4) == [83, 78] and party.used_slots(1) == 6, "re-equip chosen treasure")
	tab("刘备")
	pick("短剑")
	pick("转交")
	await snap("pass")
	pick(party.who(7))
	check(
		not party.worn(1, 0) and index_of(party.bag(7), 8) >= 0 and party.stats(1).ap == 20,
		"direct worn transfer and stats"
	)
	tab(party.who(7))
	pick("短剑")
	pick("转交")
	await snap("pass_full")
	pick(party.who(1))
	check(
		(
			index_of(party.bag(7), 8) < 0
			and stock_count(8) == 1
			and field.info.contains("已满")
			and field.info.contains("辎重")
		),
		"transfer into full bag goes to stock"
	)
	tab("辎重")
	pick("短剑")
	pick("转交")
	pick(party.who(1))
	check(stock_count(8) == 1 and field.info.contains("仍在辎重"), "retrieving with no room changes nothing")
	pick("短剑")
	pick("转交")
	pick(party.who(7))
	check(stock_count(8) == 0 and index_of(party.bag(7), 8) >= 0, "retrieve overflow for another officer")
	field.close()
	check(field.records.write(10) and field.records.restore(10), "personal gear saved")
	check(index_of(party.bag(7), 8) >= 0 and party.used_slots(1) == 6, "carry persists")
	roster.leave([7])
	roster.join(7)
	check(index_of(party.bag(7), 8) >= 0, "rejoin retains spare gear")
	enter()
	tab(party.who(7))
	pick("短剑")
	pick("放入辎重")
	check(index_of(party.state.armory, 8) >= 0 and index_of(party.bag(7), 8) < 0, "spare to stock")
	tab("辎重")
	await snap("stock")
	key(KEY_RIGHT)
	check(field.current.pos == 10, "next page")
	key(KEY_LEFT)
	check(field.current.pos == 0, "previous page")
	pick("短剑")
	pick("装备")
	pick(party.who(1))
	check(party.worn(1, 0) == 8 and index_of(party.state.armory, 8) < 0, "equip directly from sorted stock")
	check(party.state.armory.size() == stock.size(), "returning gear restores stock count")
	stock = party.state.armory.duplicate(true)
	tab(party.who(1))
	pick(party.item(0x5c).name)
	# 移除测试满包时额外添加的令牌，保持原有辎重不变。
	pick("丢弃")
	pick("丢弃")
	tab("重要物品")
	check(field.current.rows.size() == 4, "important count excluding battle items")
	check(
		party.state.armory == stock and party.state.store.is_empty(),
		"shared items do not occupy stock or vault space"
	)
	check(
		party.inventory_count(1) == "9/10" and party.inventory_count(2) == "1/10",
		"no phantom spaces on either officer"
	)
	await snap("keys")
	key(KEY_DOWN)
	await snap("key_family")
	pick("地图")
	pick("查看")
	check(field.current.id == "march_map", "inspect map")
	key(KEY_X)
	key(KEY_X)
	pick("信")
	check(
		field.current.id == "bag" and field.current.rows == ["信", "胡班家书", "地图", "硝石"],
		"no manual use, transfer, discard or stock on key"
	)
	ui.touch_key(KEY_DOWN, false)
	ui.touch_key(KEY_ENTER, false)
	check(
		(
			field.current.id == "bag"
			and field.info.is_empty()
			and roster.carries(0x64)
			and party.used_slots(1) == 5
		),
		"read-only by pad and keyboard"
	)
	check(
		party.state.armory == stock and field.s.key_items == [0x64, 0x70, 0x6e, 0x72],
		"inspecting a key does not move or reorder any item"
	)
	tab(party.who(1))
	pick("短剑")
	pick("卸下")
	check(
		not party.worn(1, 0) and party.used_slots(1) == 6 and index_of(party.bag(1), 8) >= 0,
		"take off keeps item on person"
	)
	pick("短剑")
	pick("装备")
	check(party.worn(1, 0) == 8 and party.used_slots(1) == 5, "personal re-equip")
	pick("赤心丹")
	pick("放入辎重")
	check(field.current.id == "item_count" and field.current.rows == [1, 2], "choose amount for stock")
	choose(0)
	check(
		party.bag(1)[index_of(party.bag(1), 84)][1] == 1 and party.state.armory.has([84, 1, false]),
		"one from stack"
	)
	pick("木盾")
	pick("放入辎重")
	check(not party.worn(1, 3) and index_of(party.state.armory, 49) >= 0, "worn straight to stock")
	field.close()
	check(
		field.records.write(11) and field.records.restore(11) and party.state.armory.has([84, 1, false]),
		"mixed stock save"
	)
	enter()
	tab("辎重")
	var supply_pos: int = field.current.rows.find("赤心丹")
	pick("赤心丹")
	pick("转交")
	pick(party.who(1))
	check(
		party.bag(1)[index_of(party.bag(1), 84)][1] == 2 and index_of(party.state.armory, 84) < 0,
		"stock supply returns and stacks"
	)
	tab(party.who(1))
	pick("头带")
	pick("丢弃")
	key(KEY_X)
	check(party.worn(1, 2) == 44, "discard cancel")
	var ac: int = party.stats(1).ac
	pick("丢弃")
	pick("丢弃")
	check(not party.worn(1, 2) and party.stats(1).ac < ac, "confirmed worn discard")
	check(field.s.get("dropped", []) == [field.search_key(app.pos), 44], "worn equipment on ground")
	field.pixel = true
	await snap("pixel")
	if shots:
		tab("辎重")
		check(field.current.id == "bag" and field.current.title == "辎重", "pad switch group")
		check(
			field.current.pos == mini(supply_pos, field.current.rows.size() - 1),
			"return to previous stock row after transfer"
		)
		# 重新进入道具页后重置位置，再核对第二页所选条目。
		field.close()
		enter()
		tab("辎重")
		check(field.current.id == "bag" and field.current.pos == 0, "new directory starts on the first page")
		ui.touch_key(KEY_RIGHT, false)
		check(field.current.pos == 10, "pad turn page")
		ui.touch_key(KEY_ENTER, false)
		check(
			(
				field.current.id == "item"
				and field.current.extra.k == field.s.armory[field.pages[2].extra.items[10].index][0]
			),
			"pad item"
		)
		key(KEY_X)
		key(KEY_X)
		tab("刘备")
		check(field.current.title == "刘备", "pad enter personal")
	field.close()
	party.member(1).bag.assign(
		[[84, 9, false], [84, 9, false], [84, 9, false], [84, 9, false], [84, 9, false], [84, 9, false]]
	)
	check(not field.records.write(12), "reject six items plus two treasures")
	party.bag(1).resize(4)
	check(field.records.write(12) and field.records.restore(12) and party.used_slots(1) == 6, "four plus two")
	party.equip_set(1, false)
	while party.used_slots(1) < 6:
		party.bag(1).append([84, 9, false])
	check(
		(
			party.gear(1).slice(4) == [0, 0]
			and party.state.armory.has([83, 1, false])
			and party.state.armory.has([78, 1, false])
		),
		"normal unequip preserves items"
	)
	stock = party.state.armory.duplicate(true)
	check(field.records.write(13) and field.records.restore(13) and party.state.armory == stock, "idempotent")
	var gold: int = party.state.gold
	var old_count := stock_count(84)
	party.buy(1, 84)
	check(
		(
			party.state.gold == gold - party.item(84).price
			and party.bag(1).size() == 6
			and stock_count(84) == old_count + 1
		),
		"full stack purchase to stock"
	)
	party.reset(true)
	party.bag(1).clear()
	enter()
	choose(0)
	check(field.current.id == "packs", "empty bag remains navigable")
	key(KEY_DOWN)
	key(KEY_Z)
	check(field.current.id == "packs" and field.current.pos == 1, "empty key items")
	key(KEY_DOWN)
	key(KEY_Z)
	check(field.current.id == "bag", "stock remains accessible")
	field.close()
	party.reset(true)
	party.equip_set(1, true)
	party.bag(1).assign(
		[[84, 8, false], [85, 9, false], [86, 9, false], [87, 9, false], [89, 9, false], [90, 9, false]]
	)
	check(
		party.give(party.bag(1), 84) and not party.give(party.bag(1), 84), "stack to nine but no seventh slot"
	)
	enter()
	choose(0)
	check(field.current.rows.size() == 10, "four worn plus six carried")
	await snap("ten")
	field.close()
	key_inventory_check()
	await battle_items_check()
	storage_and_discard_check()
	overflow_check()
	dropped_check()
	book_discard_check()
	await transfer_count_check()
	await large_stock_check()
	await important_check()
	party.reset(true)
	enter()
	await snap("start")
	print("INVENTORY checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
