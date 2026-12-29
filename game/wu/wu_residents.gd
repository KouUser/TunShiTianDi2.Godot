extends "res://game/wu/wu_stages.gd".Part
## 通关后的旧地。只接管已经失效的故事和空屋，复谈、招募和柜台仍走原来的处理。
const HALLS := {
	"0D": "守城军士｜老城门外的车辙，年年补，年年还在。",
	"16": "书佐｜袁公旧日的文书都收在这儿了。想查旧事，尽管来问。",
	"21": "府吏｜襄阳、江夏的驿路都通了。再往下游便是柴桑。",
	"50": "守城军士｜江夏渡在城外西南边。",
	"5B": "守城军士｜军粮已经入仓。城里的百姓都能来领。",
	"5C": "主簿｜山路上难走，驿卒们天不亮就出门了。",
	"86": "工官｜成都的好铁，大半都送去了汉中。",
	"92": "留守军士｜当年这里还是个小县城。多亏陈登，才有了今天的新野。",
	"93": "守军｜涪水的码头上，商船比兵船多了。",
	"94": "督运官｜栈道刚修过，运粮的车又能过了。",
	"95": "守军｜天一亮就开门，赶早路的人可以在这里歇脚。",
	"96": "军士｜前些天总有信使来，问东边的粮价。",
	"97": "军士｜老夫人的病已经好了。姜将军总算可以安心了。",
	"98": "军士｜天水往西北是街亭。水边随处可以唤船。",
	"99": "军士｜陛下还都洛阳了。鲁城的军械都拨给了守关的弟兄们。",
	"9E": "军士｜前些年摆酒的厅堂，如今改作了粮仓。"
}
# 宛城的四座铺子有原版门表和柜台，过关后原驻店人已撤走。
const SERVICES := {
	"R53-10": [42, Vector2i(8, 5)],
	"R53-12": [36, Vector2i(10, 3)],
	"R53-14": [39, Vector2i(6, 5)],
	"R53-16": [43, Vector2i(8, 5)]
}
const TRADERS := {"18": Vector2i(23, 15), "28": Vector2i(42, 43), "26": Vector2i(21, 10)}
# 有居民或商户的屋子保留原来站位。空房按具体入口布置，不能按复用的室内图编号派人。
const PLACES := {
	"0E": Vector2i(8, 6),
	"14": Vector2i(9, 5),
	"19": Vector2i(7, 4),
	"1A": Vector2i(8, 7),
	"20": Vector2i(9, 5),
	"34": Vector2i(14, 7),
	"R47-26": Vector2i(6, 4),
	"S45-6": Vector2i(8, 4),
	"S45-26": Vector2i(8, 4),
	"S53-4": Vector2i(8, 4),
	"S53-8": Vector2i(7, 6),
	"V1F-6-45": Vector2i(8, 4)
}
# 已平魏而尚未出征。此时可以先去江东探路，居民还不知军令。
const BEFORE := {
	"canal": "老水工｜我年轻时挖的渠，从南街一直通到江边。",
	"sluice": "守渠人｜这道闸好些年没开过了。",
	"boats": "船匠｜江上要是失了火，水船比兵船管用。",
	"watch": "渔妇｜码头上卖米的生面孔，这几天多起来了。",
	"veteran": "老兵｜有些人穿着布衣，走路却像列阵。",
	"banquet": "酒家｜客官，这一桌是鲁大夫留给故人的。",
	"passage": "舵手｜只要认得水草，芦苇荡里也有路。",
	"witness": "邻人｜这家人姓什么，我倒忘了。只记得船头刻着个寿字。",
	"rice": "伙计｜西市天天开粥棚，烧火要赶在天亮前。",
	"cart": "车把式｜往夹石的山道，车轮走一趟就得修一回。",
	"well": "村妇｜天一旱，村里人都指望这口井。",
	"scout": "樵夫｜出村往西南，就是柴桑。",
	"sailing": "老船工｜想自己掌舵就用方向键。船上按确定，能请人领航。"
}
const HOMES := {
	"02/25/9": "小伙计｜师父住在南面隔壁那间。我只会磨墨，不会刻印。",
	"02/25/16": "刻印匠｜我刻过上千枚印，最小的一枚，只有半粒豆子大。",
	"10/7/18": "裁缝｜我替白马坡的军士做过冬衣。如今改给他们的孙儿做了。",
	"10/23/22": "小童｜院子里还有匹小木马。是爹爹从青州带回来的。",
	"8C/7/7": "老翁｜我小时候，洛阳的街比这还要热闹。",
	"8C/7/13": "绣娘｜从前都来订军旗，如今倒是喜帐多。",
	"8C/7/24": "车夫｜出城向西北，过荥阳关就是孟津。",
	"8C/7/35": "小贩｜蜀中来的新茶，今早才卸的船。",
	"8C/19/35": "船户｜面朝水边按确定，再窄的汊口我也撑得进去。",
	"8C/33/24": "老妇｜我儿的信从汉中来，比他本人先到了两天。",
	"8C/39/24": "老兵｜我在洛阳守了三任城门，总算等到这一天。",
	"1C/19/24": "商人｜听说江夏那家酒铺里，藏着十几年的陈酿。",
	"3C/37/9": "掌柜｜我家做的是布匹买卖，江夏那头的织户也认得我。",
	"39/17/9": "农夫｜春天来早了。地里那几畦菜，比孩子还长得快。",
	"39/23/9": "织女｜我在新野东街的布庄学过两年手艺。",
	"44/23/16": "船工｜水草深的地方，火船可进不去。",
	"45/23/22": "弓匠｜黄老将军每回出门，都把弓弦交给我保管。",
	"4E/25/37": "铁匠｜这把铁锤，跟着我从涪水一直走到了成都。",
	"4C/19/13": "木匠｜栈道的木板是一块块背上去的。每一块都藏着汗。",
	"4B/17/20": "水工｜河坝要放船，开闸的次序可不能错。",
	"91/25/18": "华佗｜老夫今日在南安坐诊。家中若有病人，明早过来。",
	"8D/7/7": "吉平｜姜老夫人气色好多了。今早还撵我去给旁人看病呢。",
	"8D/7/22": "老夫人｜伯约在外带兵，劳烦诸位照应了。",
	"8F/5/5": "仓吏｜渡航书已经作废。往来关中的船都由百姓自己掌舵。",
	"80/35/11": "军匠｜铁门峡运来的铁，最宜打刀。",
	"28/39/21": "采珠女｜见到远处海鸟贴水飞，就该收帆了。",
	"9B/21/23": "渔妇｜小船进了芦苇荡，岸上就看不见了。"
}


func populate(code: String):
	cast.prepare()
	var key: String = wu.town.room_key()
	if host.people.active.is_empty():
		if cast.villages.has(code):
			var row: Array = cast.villages[code]
			_place(row[0], Vector2i(row[1], row[2]), row[3])
		elif key in wu.town.HOMES and not wu.active:
			var home: Array = wu.town.HOMES[key]
			_place(home[0], PLACES.get(code, Vector2i(8, 5)), BEFORE[home[2]])
		elif cast.households.has(key):
			var tenant: Array = cast.households[key]
			_place(tenant[0], PLACES.get(code, Vector2i(8, 5)), tenant[1])
	if code == "4D" and host.people.by_slot(346):
		# 建宁两屋间只容一人。初次入城不让闲逛的居民堵在石灯正前方。
		wu.town.remove(346)
		host.people.spawn(host, 346, wu.center(Vector2i(5, 7)))
	if code == "8E" and host.people.by_slot(431):
		# 旧渡航书回调给刘璋套过话。此时由渡吏在原位接待。
		var spot := Vector2i(host.people.by_slot(431).cell / 16.)
		wu.town.remove(431)
		var clerk = wu.town.person(354, spot, "渡吏")
		clerk.data.postwar = "渡吏｜" + cast.postwar["8E"]["431"]
	if code == "10":
		# 冀州南门只有两格宽，旧章拦路的侍卫退到门内两侧。
		for slot in [64, 65]:
			wu.town.remove(slot)
			host.people.spawn(
				host, slot, wu.center(Vector2i(12 if slot == 64 else 17, 23)), {"wander": false}
			)
	if code in wu.voyage.STATIONS:
		var station: Vector2i = wu.voyage.STATIONS[code]
		wu.town.person(wu.voyage.COURIER, station, "驿卒").face = Vector2.LEFT
	if code in TRADERS and (code != "26" or not wu.active):
		place_trader(code)
	if code == "9A":
		attendants()
	if code in ["00", "01"]:
		wu.voyage.restore_mooring()
		if not ui.field.s.flags.get("overseas", false):
			wu.town.remove(9)
		elif not host.people.by_slot(9):
			wu.town.person(9, Vector2i(76, 287), "卑弥呼")
		return
	if code in SERVICES:
		var service: Array = SERVICES[code]
		if not host.people.by_slot(service[0]):
			host.people.spawn(host, service[0], wu.center(service[1]), {"wander": false})
		return
	if code in HALLS:
		# 王座、病榻和殿中案前须留空，原来的递信点仍然有效。
		host.people.clear_residents()
		var at := Vector2i(17, 8) if code in ["21", "50"] else Vector2i(9, 8)
		var greeting: String = HALLS[code]
		if code == "5B":
			greeting = (
				{
					"41": "守军｜江边木料多。库房和灶间得隔远些。",
					"42": "军士｜南郡出入的船，都要在这儿登记。",
					"44": "主簿｜去城东的洞窟，要记得带足干粮。",
					"43": "守军｜零陵不打仗，城里的米价也就落下来了。",
					"45": "军士｜城东南的弓匠替黄老将军修过弓。",
					"47": "主簿｜自打吊桥放下，村里的渔船天天都来。"
				}
				. get(key.get_slice("/", 0), greeting)
			)
		_place(353, at, greeting)
	elif code == "3A" and not wu.active:
		host.people.clear_residents()
		_place(353, Vector2i(9, 8), "守卫｜吴侯正在议事。江面有信使去洛阳了。")
	elif key in HOMES:
		var at := Vector2i(6, 4) if code in ["14", "20", "R47-28"] else Vector2i(8, 5)
		var id: int = {"R47-6": 125, "R47-18": 128, "R47-28": 84}.get(code, 218)
		host.people.clear_residents()
		_place(id, at, HOMES[key])
	elif code == "17" and host.people.active.is_empty():
		_place(353, Vector2i(15, 23), "军士｜城西有铺子，城东能投宿。要调遣同伴，请去编成所。")
	elif code == "1B" and host.people.active.is_empty():
		_place(353, Vector2i(7, 9), "军士｜北行是孟津，南行是洛阳。两头都开了关。")


func attendants():
	for slot in [476, 477, 478]:
		if slot - 474 in ui.field.s.order:
			wu.town.remove(slot)
		elif not host.people.by_slot(slot):
			var at: Vector2 = host.people.home_point(host.people.cast[slot])
			if at != host.pos and not host.people.occupied(at):
				host.people.spawn(host, slot, at, {"wander": false})


func place_trader(code: String):
	var at: Vector2i = TRADERS[code]
	if host.tile_flag(at) in range(8) and not host.people.occupied(wu.center(at)):
		host.people.spawn(host, 39, wu.center(at), {"wander": false})


func _place(id: int, at: Vector2i, words: String):
	var who := words.get_slice("｜", 0)
	var actor = wu.town.person(id, at, who)
	actor.data.postwar = words


func talk(id: int) -> bool:
	var code: String = ui.campaign.code
	var actor = host.people.by_slot(id)
	if not actor:
		return false
	if code in wu.voyage.STATIONS and id == wu.voyage.COURIER:
		ui.talking = -1
		host.people.finish()
		wu.voyage.pilot()
		return true
	if code in ["00", "01"] and id == 9 and host.island_view:
		wu.quote("卑弥呼｜东风吹过赤壁。江上那场大火，你还记得吗？")
		return true
	if code == "10" and id in [66, 67] and 2 in ui.field.s.order:
		wu.quote("军士｜原来这就是关将军，今日总算见到了！" if id == 66 else "老人｜我年轻时听过白马坡的故事。没想到还能见到关公。")
		return true
	if code == "1C" and id == 112 and ui.field.s.found.has("247,561"):
		wu.quote("居民｜那枚兵符，我亲眼看见陈矫藏在座前的。")
		return true
	if code == "4A" and id == 324 and ui.field.s.members.has("15"):
		wu.quote("居民｜先生明明好端端地在这儿。落凤坡那些传闻，真叫人糊涂。")
		return true
	if actor.data.has("postwar"):
		wu.quote(actor.data.postwar)
		return true
	if code in SERVICES or (code in TRADERS and id == 39):
		return _service(id)
	var line: String = cast.postwar.get(code, {}).get(str(id), "")
	if line.is_empty():
		return false
	# 同一槽位会随入城、破贼、举兵变换台词。完整通关档已有合适复谈时保留原文。
	if (
		(code == "8C" and id >= 414)
		or (code == "39" and id in [226, 227, 229])
		or (code == "10" and id in [64, 65])
	):
		var old: int = ui.campaign.resident_dialogue.select(ui.campaign, id, false)
		if old in [0x182, 0x5d4, 0x5d5, 0x5de, 0x7a5, 0x7a6, 0x7a7, 0x7a8, 0x7a9]:
			return false
	ui.talking = -1
	ui.open_pages(line)
	return true


func _service(id: int) -> bool:
	if id not in [36, 39, 42, 43]:
		return false
	ui.talking = -1
	host.people.finish()
	ui.field.service(host.people.cast[id])
	return true
