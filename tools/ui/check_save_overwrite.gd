extends "res://tools/check_system.gd"
## 同一秒内反复覆盖，复查磁盘、列表与备份；确认和取消都走实际菜单。

func exercise(slot: int):
	var r = field.records
	var name: String = r.path(slot)
	field.current.pos = slot - 1
	for i in 4:
		field.s.gold = slot * 100 + i
		app.place_test(7, 6 + i)
		var old := FileAccess.get_sha256(name) if i else ""
		key(KEY_Z)
		if i:
			check(field.current.id == "confirm" and field.current.pos == 0, "safe default")
			key(KEY_DOWN)
			check(field.current.pos == 1, "select overwrite")
			ui.touch_key(KEY_X, false)
			check(field.current.id == "slots" and field.current.pos == slot - 1, "B cancels")
			check(FileAccess.get_sha256(name) == old, "unchanged file after cancel")
			ui.touch_key(KEY_ENTER, false)
			ui.touch_key(KEY_DOWN, false)
			ui.touch_key(KEY_ENTER, false)
			check(FileAccess.get_sha256(name + ".bak") == old, "previous save backed up")
		check(field.current.id == "slots" and field.info.contains("已保存到"), "success message")
		var loaded: Dictionary = r.read(slot)
		check(loaded.get("state", {}).get("gold") == slot * 100 + i, "latest gold")
		check(field.slots[slot - 1].state.gold == slot * 100 + i, "latest list row")
		check(field.slots[slot - 1].at[2] == (6 + i) * 16 + 8, "latest map position")
		check(not FileAccess.file_exists(name + ".tmp"), "write complete")
		if failed: return
	var main := FileAccess.get_sha256(name)
	var backup := FileAccess.get_sha256(name + ".bak")
	var good: Dictionary = r.read(slot)
	# 格子对齐但超出大殿的范围。不能把好档换成读不回来的进度。
	app.place_test(app.grid.get_width(), 8)
	check(not r.write(slot), "reject position past right edge")
	check(FileAccess.get_sha256(name) == main and FileAccess.get_sha256(name + ".bak") == backup, "keep both files")
	check(r.restore(slot) and field.s.gold == slot * 100 + 3, "restore last confirmed save")
	var invalid := good.duplicate(true)
	invalid.trail[0][2] = 65528
	check(not r.valid(invalid), "reject invalid return route")
	# 模拟一份校验和正确、但回程坐标越界的旧记录。
	check(r.write_document(name, invalid), "prepare invalid main")
	var summary: Dictionary = r.read_summary(slot)
	check(summary.get("from_backup", false) and summary.state.gold == slot * 100 + 2, "preview usable backup")
	check(r.restore(slot) and field.s.gold == slot * 100 + 2, "restore known good backup")
	field.s.gold = slot * 100 + 4
	key(KEY_Z)
	key(KEY_DOWN)
	key(KEY_Z)
	check(r.read(slot).state.gold == slot * 100 + 4, "repair main by confirming overwrite")
	check(FileAccess.get_sha256(name + ".bak") == backup, "invalid primary never replaces good backup")
	check(not r.read_summary(slot).get("from_backup",false), "repaired primary visible")


func run():
	AudioServer.set_bus_mute(0,true)
	load_game()
	await process_frame
	party.reset()
	field.update_walk()
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	field.open_commands()
	choose(5)
	for n in [1, 8, 15]:
		exercise(n)
		if failed: break
	if not failed:
		for n in [1, 8, 15]:
			check(field.records.restore(n) and field.s.gold == n * 100 + 4, "independent slots")
	print("SAVE OVERWRITE ",checks," checks, ",failed," failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
