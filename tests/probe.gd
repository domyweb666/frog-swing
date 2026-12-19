extends Node
## 時機窗口量測：每一段把「第幾格放手 × 放手後第幾格按下」全部試一遍，看哪些組合過得去。
## 用法：godot --headless --path . res://tests/probe.tscn -- out=sim/窗口.jsonl [seeds=幾個種子] [seed=起始種子]
##       [segs=每個種子量幾段] [table=難度表路徑] [gen=1 只生成關卡不量窗口，很快]
##       [draw=1 連每一段的路線座標一起寫出來，給 tools/draw_routes.py 畫圖]
## 用的是生成器自己那隻參考青蛙的物理（跟真的青蛙同一套算式），身體大小用旁邊路線的 SIDE_REACH。
## 每一段寫一行：rows 的每一項是 [放手格, 放手角度, 第幾趟往前盪, 一串數字]，
## 只量第一趟往前盪。那串數字每一位是一個按下時機（從 0 起每 P_STEP 格一個）：
## 0 黏不到或掉進荊棘，1 黏到了但掛著掃到荊棘，4 黏到了沒死但盪不高（往前盪不到 70 度），
## 2 沒障礙物的話過得去、被障礙物擋住，3 過得去。
## 加 trace=種子:第幾段:放手格:按下格 會印出那一次試的經過。

const MainScene := preload("res://scenes/main/Main.tscn")
const SwingPhysics := preload("res://scripts/player/swing_physics.gd")

const R_STEP := 2
const P_STEP := 3
const P_LAST := 123
const PASSES := 1

var main: Node2D
var level: Node2D


func _ready() -> void:
	var opt := {"out": "user://probe.jsonl", "seeds": "20", "seed": "70001", "segs": "30", "table": "", "trace": "", "gen": "0", "draw": "0"}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() != 2:
			_fail("看不懂參數 %s" % arg)
			return
		opt[pair[0]] = pair[1]
	GameState.persist = false
	main = MainScene.instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	level = main.level
	if opt.table != "" and not level.difficulty.load_file(opt.table):
		_fail("難度表讀不進來：%s" % level.difficulty.error)
		return
	var file := FileAccess.open(opt.out, FileAccess.WRITE)
	if file == null:
		_fail("寫不了 %s" % opt.out)
		return
	var total := 0
	for n in int(opt.seeds):
		level.seed_value = int(opt.seed) + n
		level.reset(main._start)
		for i in int(opt.segs):
			var before: SwingPhysics = level._ref_copy(level._ref_swing)
			var from: Vector2 = level._last
			var had: int = level.obstacles.size()
			var traps: int = level.route_traps
			var began := Time.get_ticks_usec()
			level._spawn_next()
			var spent := Time.get_ticks_usec() - began
			var target: Vector2 = level._last
			var step: Vector3i = level.route_log[-1]
			if opt.trace != "":
				var want: PackedStringArray = opt.trace.split(":")
				if int(want[0]) == level.seed_value and int(want[1]) == i:
					_trace(before, target, int(want[2]), int(want[3]))
				continue
			var placed: Array = []
			for k in range(had, level.obstacles.size()):
				var o: Node2D = level.obstacles[k]
				placed.append([o.kind, roundi(o.position.x - from.x), roundi(o.position.y), roundi(o.size), o.get_meta("where", "")])
			var row := {
				"seed": level.seed_value, "i": i, "gap": roundi(target.x - from.x), "from_y": roundi(from.y), "to_y": roundi(target.y),
				"rope": roundi(before.length), "ref_r": step.x, "ref_p": step.y, "sides": step.z, "placed": placed, "trap": level.route_traps - traps, "usec": spent,
				"rows": [] if opt.gen == "1" else _probe(before, target),
			}
			if opt.draw == "1":
				row["draw"] = _draw_data(from, target, had)
			file.store_line(JSON.stringify(row))
			total += 1
	file.close()
	print("PROBE OK segs=%d out=%s" % [total, opt.out])
	get_tree().quit()


func _fail(why: String) -> void:
	print("PROBE FAILED ", why)
	get_tree().quit(1)


func _probe(before: SwingPhysics, target: Vector2) -> Array:
	var swing: SwingPhysics = level._ref_copy(before)
	var track: Array[Dictionary] = []
	var swing_path := PackedVector2Array([swing.get_position()])
	for trip in PASSES:
		level._swing_until_pass_ends(swing, trip, track, swing_path)
	var rows: Array = []
	for r in range(0, track.size(), R_STEP):
		if track[r]["pass"] < 0:
			continue
		var codes := ""
		for p in range(0, P_LAST, P_STEP):
			codes += str(_trial(track[r], swing_path, r, target, before.length, p))
		# 放手格跟 route_log 同一個算法：盪了幾格之後放手
		rows.append([r + 1, snappedf(rad_to_deg(track[r].theta), 0.1), track[r]["pass"], codes])
	return rows


func _trial(from: Dictionary, swing_path: PackedVector2Array, r: int, target: Vector2, tongue_left: float, press_at: int) -> int:
	level._ref_pos = from.pos
	level._ref_vel = from.vel
	var path := swing_path.slice(0, r + 2)
	var arrived := SwingPhysics.new()
	if level._ref_catch(target, tongue_left, 0.0, press_at, path, arrived) < 0:
		return 0
	var hang := _hang(arrived, path)
	if hang != 3:
		return hang
	if not level._is_route_free(path, level.SIDE_REACH):
		return 2
	return 3


## 跟 level._ref_swings_on 一樣的判斷，多分出「掃到荊棘」和「沒死但盪不高」
func _hang(arrived: SwingPhysics, path: PackedVector2Array) -> int:
	var t: Resource = level.tuning
	var swing: SwingPhysics = level._ref_copy(arrived)
	var usable := false
	for i in 480:
		swing.step(level.REF_DT, t.gravity, t.swing_damping, t.swing_pump_accel, t.max_forward_speed)
		var at := swing.get_position()
		if at.y > level._ref_floor():
			return 1
		path.append(at)
		if not swing.taut or swing.omega <= 0.0:
			usable = false
		elif swing.theta <= deg_to_rad(level.REF_SWING_LATE):
			usable = true
		elif usable and swing.theta >= deg_to_rad(level.REF_SWING_MIN):
			return 3
	return 4


func _trace(before: SwingPhysics, target: Vector2, release: int, press_at: int) -> void:
	var swing: SwingPhysics = level._ref_copy(before)
	var track: Array[Dictionary] = []
	var swing_path := PackedVector2Array([swing.get_position()])
	for trip in PASSES:
		level._swing_until_pass_ends(swing, trip, track, swing_path)
	var from: Dictionary = track[release - 1]
	print("接點 ", before.anchor, " → ", target, "  舌頭 ", roundi(before.length))
	print("放手：位置 ", from.pos, " 速度 ", from.vel, " 角度 ", snappedf(rad_to_deg(from.theta), 0.1))
	level._ref_pos = from.pos
	level._ref_vel = from.vel
	var path := PackedVector2Array()
	var arrived := SwingPhysics.new()
	var press: int = level._ref_catch(target, before.length, 0.0, press_at, path, arrived)
	print("按下後第 ", press, " 格吐舌；飛了 ", path.size(), " 格，飛行最高 y ", _top(path), "，最後位置 ", path[-1], " 速度 ", level._ref_vel)
	if press < 0:
		return
	print("黏住：舌頭 ", roundi(arrived.length), " 繃緊 ", arrived.taut, " 角度 ", snappedf(rad_to_deg(arrived.theta), 0.1), " 角速度 ", snappedf(arrived.omega, 0.01))
	var hang := PackedVector2Array()
	var code := _hang(arrived, hang)
	var low := 0.0
	for q in hang:
		low = maxf(low, q.y)
	print("結果 ", code, "；掛著盪了 ", hang.size(), " 格，最低 y ", roundi(low), "（荊棘線 ", roundi(level._ref_floor()), "）")
	var s2: SwingPhysics = level._ref_copy(arrived)
	var t: Resource = level.tuning
	var line := ""
	for i in 240:
		s2.step(level.REF_DT, t.gravity, t.swing_damping, t.swing_pump_accel, t.max_forward_speed)
		if i % 12 == 0:
			line += "%d%s " % [roundi(rad_to_deg(s2.theta)), "" if s2.taut else "鬆"]
	print("每 0.1 秒的角度：", line)


func _top(path: PackedVector2Array) -> int:
	var top := INF
	for q in path:
		top = minf(top, q.y)
	return roundi(top)


## 畫圖用：這一段的接點、障礙物和每一條路線（每 3 格取一點）
func _draw_data(from: Vector2, target: Vector2, had: int) -> Dictionary:
	var route: Dictionary = level.last_route
	var out := {"from": [from.x, from.y], "to": [target.x, target.y], "obstacles": [], "ref": [], "sides": [], "carried": [], "habits": []}
	for k in range(had, level.obstacles.size()):
		var o: Node2D = level.obstacles[k]
		out.obstacles.append([o.kind, o.position.x, o.position.y, o.size])
	if route.is_empty():
		return out
	out.ref = _thin(route.path)
	for side: Dictionary in route.sides:
		out.sides.append(_thin(side.path))
	for path: PackedVector2Array in route.carried:
		out.carried.append(_thin(path))
	for path: PackedVector2Array in route.habits:
		out.habits.append(_thin(path))
	return out


func _thin(path: PackedVector2Array) -> Array:
	var out: Array = []
	for i in range(0, path.size(), 3):
		out.append([roundi(path[i].x), roundi(path[i].y)])
	return out
