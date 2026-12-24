extends Node
## 自動試玩：機器人自己玩，順便檢查規格書的驗收項目。
## 執行：godot --headless --path . res://tests/BotTest.tscn
## 全過會印「全部通過」並以 0 結束；有任何一項不過以 1 結束。

const MainScene := preload("res://scenes/main/Main.tscn")
const Main := preload("res://scripts/game/game_manager.gd")
const Frog := preload("res://scripts/player/frog.gd")
const SwingPhysics := preload("res://scripts/player/swing_physics.gd")
const ObstacleScene := preload("res://scenes/obstacles/Spike.tscn")
const Obstacle := preload("res://scripts/world/obstacle.gd")
const Difficulty := preload("res://scripts/game/difficulty.gd")
const RunTally := preload("res://scripts/game/run_tally.gd")
const Achievements := preload("res://scripts/game/achievements.gd")

const SEEDS := [11, 22, 33, 44, 55, 66, 77, 88, 99, 110]
const RUN_LIMIT_SECONDS := 90.0
const EXPECTED_CHECKS := 147
## 開頭幾段要留滿窗口；幾何條件太差湊不滿的段落最多佔百分之幾
const EARLY_SEGMENTS := 5
const EARLY_TIGHT_PERCENT := 10
## 機器人覺得舌頭多長以內可以點
const BOT_ROPE := 270.0
## 兩段式時機器人放開的角度（弧度）
const BOT_RELEASE_THETA := 0.78

var _passed := 0
var _fails: Array[String] = []
var main: Node2D
var t: Resource


func _ready() -> void:
	GameState.persist = false
	# 加速 20 倍跑：每格還是 1/120 秒，只是一秒跑 20 倍的格數
	Engine.physics_ticks_per_second = 120 * 20
	Engine.time_scale = 20.0
	Engine.max_physics_steps_per_frame = 400
	main = MainScene.instantiate()
	add_child(main)
	t = main.tuning
	await get_tree().physics_frame
	_test_pendulum()
	_test_attach()
	_test_obstacle_shapes()
	_test_difficulty_table()
	_test_levels()
	await _test_bot_runs()
	await _test_restart()
	_test_tally()
	_test_achievements()
	await _test_ad_banner()
	await _test_moment()
	await _test_legal_page()
	await _test_badge_page()
	_test_attempts()
	await _test_soak()
	print("")
	print("通過 %d 項，沒過 %d 項" % [_passed, _fails.size()])
	for f in _fails:
		print("  沒過：", f)
	# 中途有腳本出錯會少跑項目，項目數不對也算沒過
	if _passed + _fails.size() < EXPECTED_CHECKS:
		_fails.append("只跑了 %d 項，應該至少 %d 項（中途有錯）" % [_passed + _fails.size(), EXPECTED_CHECKS])
		print("  沒過：", _fails[-1])
	if _fails.is_empty():
		print("全部通過")
	get_tree().quit(0 if _fails.is_empty() else 1)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_fails.append(what)
		print("  ✗ ", what)


func _press_key(physical: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = physical
	ev.keycode = KEY_NONE
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func _tick() -> void:
	await get_tree().physics_frame


# ---- 擺錘：能量守恆、低點快高點慢 ----
func _test_pendulum() -> void:
	print("[擺錘物理]")
	var s := SwingPhysics.new()
	s.attach(Vector2.ZERO, Vector2(-200, 150), Vector2(180, 240), 0.0)
	var g: float = t.gravity
	var e0 := s.energy(g)
	var speed_low := 0.0
	var speed_high := INF
	var max_drift := 0.0
	var max_len_err := 0.0
	for i in 120 * 6:
		s.step(1.0 / 120.0, g, 0.0, 0.0, 99999.0)
		var sp := s.get_velocity().length()
		if absf(s.theta) < 0.05:
			speed_low = maxf(speed_low, sp)
		speed_high = minf(speed_high, sp)
		max_drift = maxf(max_drift, absf(s.energy(g) - e0))
		max_len_err = maxf(max_len_err, absf(s.get_position().length() - s.length))
	_check(s.taut, "這個測試裡繩子應該全程繃緊")
	var scale := 0.5 * speed_low * speed_low
	print("  最低點速度 %.0f，最慢時 %.0f，能量飄移 %.2f%%" % [speed_low, speed_high, 100.0 * max_drift / scale])
	_check(speed_low > speed_high + 50.0, "擺盪最低點應該比最高點快")
	_check(max_drift / scale < 0.02, "無阻尼時能量飄移應小於 2%")
	_check(max_len_err < 0.01, "繩長應該固定不變")


func _test_attach() -> void:
	print("[抓住瞬間]")
	var s := SwingPhysics.new()
	var v := Vector2(100, 400)
	s.attach(Vector2(200, -200), Vector2.ZERO, v, 1.0)
	_check(absf(s.get_velocity().length() - v.length()) < 0.5, "保留比例 1 時速度大小應該全留")
	s.attach(Vector2(200, -200), Vector2.ZERO, v, 0.0)
	var tangential := absf(v.dot(s.tangent()))
	_check(absf(s.get_velocity().length() - tangential) < 0.5, "保留比例 0 時只留切線速度")
	_check(s.get_position().distance_to(Vector2.ZERO) < 0.01, "抓住時位置不該跳動")
	# 朝支點飛過去：繩子是鬆的，速度不該被動到；飛過頭到繩長才繃緊
	var toward := Vector2(500, -100)
	s.attach(Vector2(200, 0), Vector2.ZERO, toward, 0.85)
	_check(not s.taut and s.get_velocity() == toward, "朝接點飛時繩子是鬆的，速度原封不動")
	var far := 0.0
	for i in 240:
		s.step(1.0 / 120.0, 1800.0, 0.0, 0.0, 99999.0)
		far = maxf(far, s.get_position().distance_to(s.anchor))
	_check(s.taut, "飛到繩長後應該繃緊")
	_check(far < s.length + 6.0, "青蛙不該離接點超過繩長")


func _test_obstacle_shapes() -> void:
	print("[障礙物碰撞]")
	var frog: Node2D = main.frog
	var o: Node2D = ObstacleScene.instantiate()
	main.level.add_child(o)
	main.level.obstacles.append(o)
	# 從八個方向把鋸齒慢慢靠過去，第一次判定撞到時，畫面上的空隙要小於一顆像素
	var worst := 0.0
	frog.global_position = Vector2(5000, 300)
	for i in 8:
		var dir := Vector2.from_angle(TAU * i / 8.0)
		o.setup(Obstacle.Kind.SAW, Vector2.ZERO, 34.0)
		o.rotation = 0.3 * i
		var d := 140.0
		while d > 0.0:
			o.position = frog.global_position + dir * d
			if main._is_frog_hit():
				break
			d -= 0.5
		_check(d > 34.0, "鋸齒從方向 %d 靠近應該會撞到" % i)
		o.position = frog.global_position + dir * (d + 5.0)
		_check(not main._is_frog_hit(), "鋸齒退開 5 像素就不該算撞到（方向 %d）" % i)
		worst = maxf(worst, d)
	print("  鋸齒撞到時離青蛙中心最遠 %.0f（舊判定固定 51）" % worst)
	# 地刺：青蛙最低的那顆像素碰到刺尖才算
	o.setup(Obstacle.Kind.SPIKE, Vector2(5000, 690), 200.0)
	o.rotation = 0.0
	var y := 300.0
	while y < 690.0:
		frog.global_position = Vector2(5000, y)
		if main._is_frog_hit():
			break
		y += 0.5
	_check(_lowest(frog) >= 490.0 and _lowest(frog) < 520.0, "青蛙腳碰到地刺尖就要算，實際最低點 %.0f" % _lowest(frog))
	frog.global_position = Vector2(5000 + 130, 600)
	_check(not main._is_frog_hit(), "青蛙在地刺旁邊不該算撞到")
	# 荊棘：腳碰到刺就算，不用整隻陷進去
	main.level.obstacles.erase(o)
	o.queue_free()
	y = 500.0
	while y < 690.0:
		frog.global_position = Vector2(5000, y)
		if main._is_frog_hit():
			break
		y += 0.5
	_check(_lowest(frog) >= 657.0 and _lowest(frog) < 690.0, "青蛙腳碰到荊棘就要算，實際最低點 %.0f" % _lowest(frog))
	main.restart()


func _lowest(frog: Node2D) -> float:
	var low := -INF
	for p in frog.outline_points():
		low = maxf(low, p.y)
	return low


# ---- 難度表：讀得進來、壞表會被擋、每顆旋鈕都不越過硬界線 ----
func _test_difficulty_table() -> void:
	print("[難度表]")
	var d := Difficulty.new()
	_check(d.load_file() and d.error == "", "正式的難度表應該讀得進來：%s" % d.error)
	_check(main.level.difficulty.knobs == d.knobs, "遊戲裡用的應該就是 data/difficulty.json")
	_check(_same_table(d.knobs, Difficulty.DEFAULT), "內建的備用表應該和 data/difficulty.json 一樣")
	_check(Difficulty.check(Difficulty.DEFAULT) == "", "內建的備用表自己要合格")
	var last := d.ramp_end()
	var outside := ""
	for knob: String in Difficulty.LIMITS:
		var limit: Array = Difficulty.LIMITS[knob]
		for i in last + 200:
			var v := d.value(knob, i)
			if v < limit[0] or v > limit[1]:
				outside = "%s 第 %d 個接點 %.1f" % [knob, i, v]
	_check(outside == "", "每顆旋鈕在任何接點都不能越過硬界線：%s" % outside)
	_check(d.value("gap_max_px", last) == d.value("gap_max_px", last * 10), "超過最後一點要持平")

	# 壞表：每一種都要被擋下來
	var bad := {}
	for knob: String in Difficulty.LIMITS:
		bad["%s 太小" % knob] = [knob, [0, Difficulty.LIMITS[knob][0] - 1]]
		bad["%s 太大" % knob] = [knob, [0, Difficulty.LIMITS[knob][1] + 1]]
	bad["編號倒退"] = ["gap_max_px", [0, 520, 10, 530, 5, 540]]
	bad["沒成對"] = ["gap_max_px", [0, 520, 10]]
	bad["不是從 0 開始"] = ["gap_max_px", [3, 520]]
	bad["不是數字"] = ["gap_max_px", [0, "遠"]]
	bad["不是一串"] = ["gap_max_px", 520]
	bad["最小比最大還大"] = ["gap_min_px", [0, 640]]
	var leaked := ""
	for what: String in bad:
		var table: Dictionary = Difficulty.DEFAULT.duplicate(true)
		table[bad[what][0]] = bad[what][1]
		if Difficulty.check(table) == "":
			leaked = what
	var missing: Dictionary = Difficulty.DEFAULT.duplicate(true)
	missing.erase("gap_max_px")
	if Difficulty.check(missing) == "":
		leaked = "少一顆旋鈕"
	_check(leaked == "", "壞表應該被擋下來：%s" % leaked)

	# 真的從檔案讀一份壞表：要報錯，而且退回內建的表（下面兩行紅字是故意的）
	print("  （接下來兩個「難度表不能用」的錯誤是測試故意弄的）")
	var path := "user://bad_difficulty.json"
	for text: String in ["這不是 JSON", JSON.stringify({"knobs": {"gap_max_px": [0, 9999]}})]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		var broken := Difficulty.new()
		_check(not broken.load_file(path) and broken.error != "" and broken.knobs == Difficulty.DEFAULT, "壞檔案要報錯並退回內建的表")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _same_table(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for knob: String in b:
		if not a.has(knob) or a[knob].size() != b[knob].size():
			return false
		for i in b[knob].size():
			if float(a[knob][i]) != float(b[knob][i]):
				return false
	return true


# ---- 關卡：同種子同關卡、前三段不放障礙物、開頭的窗口夠寬、間距長短不一、每一段都有路 ----
func _test_levels() -> void:
	print("[關卡生成]")
	var level: Node2D = main.level
	# 同一個種子，一次補很多、一次補一點點，生出來的要一模一樣
	level.seed_value = 4242
	var one := _level_print(2400.0)
	var two := _level_print(90.0)
	_check(one.size() > 100 and one == two, "同一個種子，不管青蛙怎麼飛都要是同一關")
	level.seed_value = 4243
	_check(_level_print(2400.0) != one, "不同種子要是不同關")
	# 每一段都留著過得去的路線：參考路線在 1500 個接點裡一次都不能斷（另外機器人會真的照著飛）
	level.seed_value = 4244
	level.reset(main._start)
	while level.route_log.size() < 1500:
		level.update(level._last.x)
	_check(level.route_failures == 0, "1500 個接點裡有 %d 段沒有路" % level.route_failures)
	var early_obstacles := 0
	var early_tight := 0
	var early_total := 0
	var failures := 0
	var gaps: Array[float] = []
	for s in range(1, 201):
		level.seed_value = s
		level.reset(main._start)
		level.update(main._start.x)
		failures += level.route_failures
		var first: Node2D = main.anchors.active[0]
		var second: Node2D = main.anchors.active[1]
		gaps.append(second.position.x - first.position.x)
		# 新手要先學會盪和黏：前三段飛行什麼都不放
		var fourth: Node2D = main.anchors.active[3]
		for o in level.obstacles:
			if o.position.x < fourth.position.x - 40.0:
				early_obstacles += 1
		# 開頭幾段，放手和按下早一點晚一點的八種組合都要過得去
		for i in EARLY_SEGMENTS:
			early_total += 1
			if level.route_log[i].z < level.SIDE_COUNT:
				early_tight += 1
	gaps.sort()
	_check(early_obstacles == 0, "前三段飛行不該有障礙物，200 關裡放了 %d 個" % early_obstacles)
	_check(early_tight * 100 <= early_total * EARLY_TIGHT_PERCENT, "開頭 %d 段的窗口要夠寬，%d 段裡有 %d 段沒留滿" % [EARLY_SEGMENTS, early_total, early_tight])
	_check(gaps[-1] - gaps[0] > 50.0, "接點間距要長短不一")
	_check(failures == 0, "每一段都要找得到過得去的路線，沒找到 %d 次" % failures)
	main.restart()


## 把前 60000 像素的接點和障礙物列成一串，拿來比對
func _level_print(stride: float) -> Array:
	var level: Node2D = main.level
	var out: Array = []
	var seen := {}
	level.reset(main._start)
	var x: float = main._start.x
	while x < 60000.0:
		level.update(x)
		for a in main.anchors.active:
			if a.position.x < 60000.0 and not seen.has("a%d" % a.index):
				seen["a%d" % a.index] = true
				out.append([a.position, a.kind])
		for o in level.obstacles:
			var key := "o%.3f,%.3f" % [o.position.x, o.position.y]
			if o.position.x < 60000.0 and not seen.has(key):
				seen[key] = true
				out.append([o.position, o.kind, o.size, o.bob_amp])
		x += stride
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[0].x < q[0].x)
	return out


# ---- 機器人實際玩 ----
var _rel_count := 0
var _rel_auto_before := 0
var _rel_wait := 0
var _rel_v := Vector2.ZERO
var _rel_speed_err := 0.0
var _swing_speed := 0.0
var _grab_prev_index := -1
var _grab_skips := 0
var _ropes: Array[float] = []
var _rel_speeds: Array[float] = []


func _on_released(v: Vector2) -> void:
	_rel_count += 1
	_rel_wait = 2
	_rel_v = v
	_rel_speeds.append(v.length())
	# 放開瞬間的速度大小，應該和放開前一格掛在舌頭上的速度接得起來
	_rel_speed_err = maxf(_rel_speed_err, absf(v.length() - _swing_speed))


func _on_grabbed(anchor: Node2D) -> void:
	if anchor.index != _grab_prev_index + 1:
		_grab_skips += 1
	_grab_prev_index = anchor.index
	_ropes.append(main.frog.swing.length)


## 機器人：飛行中條件到了就按住，往前盪到大約 45 度放手
func _bot_hold(frog: Node2D) -> void:
	if frog.state == Frog.PlayerState.SWINGING:
		if frog.swing.taut and frog.swing.omega > 0.0 and frog.swing.theta >= BOT_RELEASE_THETA:
			frog.lift()
	elif frog.state == Frog.PlayerState.FLYING and not frog.auto_grab_pending:
		var nt: Node2D = frog.next_target()
		if frog.can_reach(nt):
			var dist: float = nt.global_position.distance_to(frog.global_position)
			if dist <= BOT_ROPE or frog.velocity.y > 150.0:
				frog.press()


## 看得到路的機器人：照生成器留的參考路線按放。走得完就證明每一段真的過得去
var _follow_grabs := 0
var _follow_ticks := 0
var _follow_swinging := false

func _bot_follow(frog: Node2D) -> void:
	var swinging: bool = frog.state == Frog.PlayerState.SWINGING
	if frog.grab_count != _follow_grabs or swinging != _follow_swinging:
		_follow_grabs = frog.grab_count
		_follow_swinging = swinging
		_follow_ticks = 0
	if frog.grab_count > 0:
		var step: Vector3i = main.level.route_log[frog.last_index]
		if swinging and _follow_ticks == step.x:
			frog.lift()
			_follow_swinging = false
			_follow_ticks = 0
		elif not swinging and not frog.holding and _follow_ticks == step.y:
			frog.press()
	_follow_ticks += 1


func _test_bot_runs() -> void:
	print("[機器人試玩 %d 局]" % SEEDS.size())
	var frog: Node2D = main.frog
	frog.released.connect(_on_released)
	frog.grabbed.connect(_on_grabbed)
	var grabs: Array[int] = []
	var dists: Array[float] = []
	var worst_next_tick_jump := 0.0
	var max_nodes := 0
	for s in SEEDS:
		main.level.seed_value = s
		main.restart()
		await _tick()
		_grab_prev_index = -1
		# 上一局剛好在放手後一兩格結束的話，別拿這一局起跳的速度去比
		_rel_wait = 0
		main.phase = Main.Phase.PLAYING
		frog.launch()
		while main.phase == Main.Phase.PLAYING and main.elapsed < RUN_LIMIT_SECONDS:
			if _rel_wait > 0:
				_rel_wait -= 1
				# 放開後下一格：速度只該被重力和空氣阻力改一點點
				if _rel_wait == 0 and frog.is_alive() and frog.state != Frog.PlayerState.SWINGING:
					worst_next_tick_jump = maxf(worst_next_tick_jump, (frog.velocity - _rel_v).length())
			if frog.state == Frog.PlayerState.SWINGING:
				_swing_speed = frog.velocity.length()
			_bot_follow(frog)
			max_nodes = maxi(max_nodes, main.anchors.get_child_count() + main.level.get_child_count())
			await _tick()
		grabs.append(frog.grab_count)
		dists.append(main.distance)
		print("  種子 %3d：黏 %2d 次，飛 %4d m，%s" % [
			s, frog.grab_count, GameState.to_meters(main.distance),
			"撐滿時間" if main.phase == Main.Phase.PLAYING else "死亡"])
		if main.phase == Main.Phase.PLAYING:
			main._game_over()
	frog.released.disconnect(_on_released)
	frog.grabbed.disconnect(_on_grabbed)
	var good := 0
	for gcount in grabs:
		if gcount >= 6:
			good += 1
	dists.sort()
	var rope_sum := 0.0
	for r in _ropes:
		rope_sum += r
	var speed_sum := 0.0
	for sp in _rel_speeds:
		speed_sum += sp
	_ropes.sort()
	print("  放手 %d 次，放手瞬間速度大小誤差最大 %.1f，下一格速度變化最大 %.1f" % [
		_rel_count, _rel_speed_err, worst_next_tick_jump])
	print("  舌頭長度平均 %.0f（最短 %.0f、最長 %.0f），放開速度平均 %.0f" % [
		rope_sum / maxf(_ropes.size(), 1.0), _ropes[0], _ropes[-1], speed_sum / maxf(_rel_speeds.size(), 1.0)])
	print("  距離中位數 %d m，最遠 %d m，場上節點最多 %d 個，跳過接點 %d 次" % [
		GameState.to_meters(dists[dists.size() / 2]), GameState.to_meters(dists[-1]), max_nodes, _grab_skips])
	_check(_rel_count >= 20, "機器人應該放開至少 20 次")
	_check(_rel_speed_err < 30.0, "放開瞬間速度必須接得上，不能被重設")
	_check(worst_next_tick_jump < 40.0, "放開後下一格速度不該被重設")
	_check(good * 10 >= SEEDS.size() * 7, "至少七成的局要能連續黏放 6 次以上")
	_check(dists[-1] >= 5000.0, "最好的一局應該飛超過 50 m")
	_check(max_nodes < 80, "遊玩中接點與障礙物節點數應該有上限")
	_check(_grab_skips == 0, "一次只黏下一個接點，不該跳過")


# ---- 死亡、再來一次 ----
func _test_restart() -> void:
	print("[死亡與重新開始]")
	var frog: Node2D = main.frog
	main.level.seed_value = 5
	main.restart()
	_check(main.phase == Main.Phase.READY and frog.state == Frog.PlayerState.READY, "重來後應該回到準備狀態")
	main._last_tap_frame = -1
	main.handle_press()
	_check(main.phase == Main.Phase.PLAYING and frog.state == Frog.PlayerState.FLYING, "點一下應該起跳")
	_check(frog.velocity.x > 0.0 and frog.velocity.y < 0.0, "起跳應該往前往上")
	main.handle_lift()
	# 完全不點，讓牠掉下去
	var guard := 0
	while main.phase == Main.Phase.PLAYING and guard < 120 * 20:
		guard += 1
		await _tick()
	_check(main.phase == Main.Phase.GAME_OVER, "掉到地面危險區應該死亡")
	_check(frog.grab_count == 0, "起跳後就放手、不再按，應該什麼都沒黏到就掉下去")
	_check(frog.state == Frog.PlayerState.DEAD, "死亡後青蛙應該是死亡狀態")
	_check(not frog.press(), "死亡後不該再收按壓")
	var died_at: float = main.distance
	_check(GameState.best_distance >= died_at, "最高紀錄應該不小於這一局")
	main._last_tap_frame = -1
	main.handle_press()
	_check(main.phase == Main.Phase.GAME_OVER, "剛死的瞬間點擊不該馬上重來（防手滑）")
	for i in 120:
		await _tick()
	main._last_tap_frame = -1
	main.handle_press()
	_check(main.phase == Main.Phase.READY, "過了一下再點應該重新開始")
	_check(main.distance == 0.0 and frog.grab_count == 0, "重新開始後距離與次數歸零")
	_check(frog.position.distance_to(main._start) < 0.01, "重新開始後青蛙回到起點")
	# 飛過接點之後還要黏得到：接點在青蛙後上方、舌頭搆得到，目標還是它
	var a0: Node2D = main.anchors.active[0]
	var a1: Node2D = main.anchors.active[1]
	var past: Vector2 = a0.position + Vector2(150.0, 160.0)
	_check(main.anchors.find_next(past, -1, t) == a0 and main.anchors.is_reachable(past, a0, t), "飛過接點一點點，往回還搆得到就該黏得到")
	var far: Vector2 = a0.position + Vector2(t.max_tongue_length + 60.0, 160.0)
	_check(main.anchors.find_next(far, -1, t) == a1, "落後到舌頭搆不到了，目標才換成下一個")
	# 按住式：按住黏著、放手放開、還沒黏到就放手會取消
	main._last_tap_frame = -1
	main.handle_press()
	var guard2 := 0
	while frog.state != Frog.PlayerState.SWINGING and guard2 < 120 * 5:
		guard2 += 1
		await _tick()
	var held_ok: bool = frog.state == Frog.PlayerState.SWINGING
	for i in 120 * 3:
		await _tick()
	held_ok = held_ok and frog.state == Frog.PlayerState.SWINGING and main.phase == Main.Phase.PLAYING
	main.handle_lift()
	_check(held_ok and frog.state == Frog.PlayerState.RETRACTING, "按著就一直黏著，放手才放開")
	main.restart()


# ---- 橫幅廣告：只在死掉的畫面出現，按到它不會重來 ----
func _touch(at: Vector2) -> void:
	main._last_tap_frame = -1
	var ev := InputEventScreenTouch.new()
	ev.position = at
	ev.pressed = true
	main._unhandled_input(ev)


func _die_and_wait() -> void:
	main._game_over()
	for i in 120:
		await _tick()


func _test_attempts() -> void:
	print("[嘗試次數]")
	var before: int = GameState.attempts
	var best: float = GameState.best_distance
	var score: int = GameState.best_score
	var got: Array[String] = GameState.achievements.duplicate()
	main.restart()
	_check(GameState.attempts == before, "還沒起跳不該算一次")
	_last_tap_reset()
	main.handle_press()
	_check(GameState.attempts == before + 1, "起跳要算一次")
	main.hud.update_score(0.0, best, 0.0)
	_check(main.hud._info.text.ends_with("嘗試 %d 次" % (before + 1)), "左上角要寫出嘗試次數")
	_last_tap_reset()
	main.handle_press()
	main._game_over()
	_check(GameState.attempts == before + 1, "玩的時候再按、死掉都不該多算")
	# 存檔：用測試專用的檔，不碰真的紀錄
	var path := "user://test_frog_swing.cfg"
	var old := ConfigFile.new()
	old.set_value("score", "best_distance", 7600.0)
	old.save(path)
	GameState.save_path = path
	GameState.persist = true
	GameState.load_save()
	_check(GameState.attempts == 0 and GameState.best_distance == 7600.0, "舊版存檔要讀得進來，次數從 0 算")
	_check(GameState.best_score == 0 and GameState.achievements == ["dist_10", "dist_50"], "舊紀錄 76 m，10 和 50 m 的成就要直接補上，其他不給")
	GameState.count_attempt()
	GameState.count_attempt()
	GameState.submit(9000.0, 1200, ["flip", "dist_10"])
	GameState.submit(500.0, 300, [])
	GameState.attempts = 0
	GameState.best_distance = 0.0
	GameState.best_score = 0
	GameState.achievements.clear()
	GameState.load_save()
	_check(GameState.attempts == 2 and GameState.best_distance == 9000.0, "次數和最高紀錄都要存得住")
	_check(GameState.best_score == 1200 and GameState.achievements == ["dist_10", "dist_50", "flip"], "最高分和成就要存得住，不會被比較差的一局蓋掉")
	var odd := ConfigFile.new()
	odd.set_value("score", "achievements", ["flip", "flip", "沒有這個", 7])
	odd.save(path)
	GameState.load_save()
	_check(GameState.achievements == ["flip"], "存檔裡重複的、不認得的成就要丟掉")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameState.persist = false
	GameState.save_path = GameState.SAVE_PATH
	GameState.attempts = before
	GameState.best_distance = best
	GameState.best_score = score
	GameState.achievements = got


## 準備起跳時右上角的「隱私與授權」：按它不起跳，開著的時候遊戲不動
func _test_legal_page() -> void:
	print("[隱私與授權頁]")
	var hud: CanvasLayer = main.hud
	main.restart()
	await get_tree().process_frame
	var at: Vector2 = hud._legal.get_global_rect().get_center()
	_check(hud.is_on_legal(at), "準備起跳時右上角要有隱私與授權")
	_touch(at)
	_check(main.phase == Main.Phase.READY and not hud.is_page_open(), "按下去不該起跳，也還不能打開")
	_lift(at)
	_check(hud.is_page_open() and main.phase == Main.Phase.READY, "放開才打開說明頁")
	var texts := ""
	for l in hud._legal_page._list.get_children():
		texts += l.text
	_check(texts.contains("Poing Studios") and texts.contains("Cubic 11") and texts.contains("Juan Linietsky"), "字型、廣告外掛、引擎的授權都要讀得到")
	_touch(Vector2(200, 400))
	_check(main.phase == Main.Phase.READY, "說明頁開著，按哪裡都不該起跳")
	hud._legal_page.hide()
	_touch(at)
	_lift(Vector2(200, 400))
	_check(main.phase == Main.Phase.READY and not hud.is_page_open(), "按了滑開再放手，當作取消")
	_touch(Vector2(200, 400))
	_check(main.phase == Main.Phase.PLAYING and not hud.is_on_legal(at), "按其他地方照樣起跳，玩的時候入口要收起來")


func _lift(at: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.position = at
	ev.pressed = false
	main._unhandled_input(ev)


func _last_tap_reset() -> void:
	main._last_tap_frame = -1


func _test_ad_banner() -> void:
	print("[橫幅廣告]")
	var was_loaded: bool = Ads.loaded
	Ads.loaded = true
	# 紀錄很高、成就全拿過，才會是平常的成績面板；大場面在 _test_moment 看
	_have(90000.0, _all_ids())
	main.restart()
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var on_banner := Vector2(screen.x * 0.5, 40.0)
	var below_banner := Vector2(screen.x * 0.5, Ads.BANNER_SIZE.y + Ads.GUARD - 5.0)
	var thumb := Vector2(screen.x - 150.0, screen.y - 120.0)
	_check(not Ads.is_banner_visible(), "準備起跳時不該有廣告")
	_touch(on_banner)
	_check(main.phase == Main.Phase.PLAYING, "沒有廣告的時候，按正上方也要能起跳")
	_check(not Ads.is_banner_visible(), "玩的時候不該有廣告")
	main._game_over()
	_check(Ads.is_banner_visible(), "死掉後橫幅要跟成績一起出現")
	_check(not main.hud._score.visible, "死掉後上方的公尺數要收起來，讓給橫幅")
	for i in 120:
		await _tick()
	_check(not Ads.banner_rect().grow(Ads.GUARD).intersects(main.hud._panel.get_global_rect()), "橫幅不該擠到成績面板")
	_check(main.hud._panel.visible and not main.hud._moment.visible, "沒破紀錄也沒新成就，要是平常的成績面板")
	_check(main.hud._result.text == "遊戲結束\n這次 0 m\n最高 900 m\n時間 0:00", "平常的成績面板維持原本四行字：%s" % main.hud._result.text)
	_touch(on_banner)
	_touch(below_banner)
	_check(main.phase == Main.Phase.GAME_OVER, "按到廣告或它的邊邊，不該重來")
	_touch(thumb)
	_check(main.phase == Main.Phase.READY, "按其他地方要能重來")
	_check(not Ads.is_banner_visible(), "按下再來一次，橫幅要馬上收掉")
	# 沒載到廣告：畫面空著，按哪裡都能重來
	Ads.loaded = false
	_touch(thumb)
	await _die_and_wait()
	_check(not Ads.is_banner_visible(), "沒載到廣告就不該出現橫幅")
	_touch(on_banner)
	_check(main.phase == Main.Phase.READY, "沒載到廣告時，按正上方也要能重來")
	Ads.loaded = was_loaded


# ---- 分數與成就 ----
func _all_ids() -> Array[String]:
	var ids: Array[String] = []
	for a in Achievements.LIST:
		ids.append(a.id)
	return ids


## 假裝以前玩到這個程度
func _have(best: float, got: Array[String]) -> void:
	GameState.best_distance = best
	GameState.achievements = got.duplicate()


## 用這個速度放手，回傳記下的 [圈數, 單圈次數, 雙圈次數]；die_after 是過幾格死掉，-1 不死
func _tumble(v: Vector2, die_after := -1) -> Array:
	var frog: Node2D = main.frog
	main.restart()
	frog.state = Frog.PlayerState.FLYING
	frog.velocity = v
	frog._start_tumble()
	for i in 240:
		if i == die_after:
			frog.die()
		frog._update_pose(1.0 / 120.0)
	return [main.tally.laps, main.tally.singles, main.tally.doubles]


func _test_tally() -> void:
	print("[分數計算]")
	var tally := RunTally.new()
	_check(tally.points(46) == 460, "一公尺 10 分")
	tally.add_laps(1)
	_check(tally.points(0) == 50, "翻一圈 50 分")
	tally.add_laps(2)
	_check(tally.points(0) == 170, "一次轉兩圈 120 分，不再加 50")
	tally.add_laps(3)
	_check(tally.points(0) == 290 and tally.laps == 6, "一次轉三圈一樣 120 分，圈數照算")
	tally.grazes = 2
	_check(tally.points(10) == 450, "擦過鋸齒一顆 30 分")

	_check(_tumble(Vector2(600, 0)) == [0, 0, 0], "放手不夠快，沒翻就不算")
	_check(_tumble(Vector2(700, 0)) == [1, 1, 0], "轉一圈")
	_check(_tumble(Vector2(950, 0)) == [2, 0, 1], "轉兩圈")
	_check(_tumble(Vector2(100, -600)) == [1, 1, 0], "前空翻也算一圈")
	_check(_tumble(Vector2(700, 0), 20) == [0, 0, 0], "沒翻完就死掉不算")

	# 鋸齒從正上方靠近到剩 gap，再退開
	var frog: Node2D = main.frog
	main.restart()
	frog.global_position = Vector2(5000, 300)
	var saw: Node2D = ObstacleScene.instantiate()
	main.level.add_child(saw)
	var pass_by := func(who: RefCounted, x: float, gap: float) -> void:
		saw.setup(Obstacle.Kind.SAW, Vector2(x, 100), 34.0)
		while who._gap(frog, saw) > gap:
			saw.position.y += 0.5
		who.step(0.01, frog, [saw])
		saw.position.y = -300.0
		who.step(0.01, frog, [saw])
	tally = RunTally.new()
	pass_by.call(tally, 5000.0, RunTally.GRAZE_GAP + 5.0)
	_check(tally.grazes == 0, "離鋸齒還有一段，不算擦過")
	pass_by.call(tally, 5001.0, RunTally.GRAZE_GAP - 2.0)
	_check(tally.grazes == 1, "貼著鋸齒過去又離開，要算擦過")
	pass_by.call(tally, 5001.0, RunTally.GRAZE_GAP - 2.0)
	_check(tally.grazes == 1, "同一顆鋸齒一局只算一次")
	pass_by.call(tally, 5002.0, RunTally.GRAZE_GAP - 2.0)
	_check(tally.grazes == 2, "換一顆要再算")
	saw.setup(Obstacle.Kind.SAW, Vector2(5003, 300), 34.0)
	tally.step(0.01, frog, [saw])
	_check(tally.grazes == 2, "還貼在旁邊沒離開，先不算")
	saw.queue_free()

	tally = RunTally.new()
	for part: int in [6, 6]:
		frog.state = Frog.PlayerState.SWINGING
		for i in part * 10:
			tally.step(0.1, frog, [])
		frog.state = Frog.PlayerState.FLYING
		tally.step(0.1, frog, [])
	_check(absf(tally.longest_hang - 6.0) < 0.01, "掛著的時間放手就要重算")
	main.restart()


## 只有這一項條件成立時，應該剛好拿到這些
func _done(setup: Dictionary) -> Array[String]:
	var tally := RunTally.new()
	tally.laps = setup.get("laps", 0)
	tally.doubles = setup.get("doubles", 0)
	tally.grazes = setup.get("grazes", 0)
	tally.longest_hang = setup.get("hang", 0.0)
	var meters: int = setup.get("meters", 10)
	var best: int = setup.get("best", 1000)
	return Achievements.done(tally, setup.get("grabs", 0), meters, best, meters > best, setup.get("attempts", 1))


func _test_achievements() -> void:
	print("[成就判定]")
	_check(Achievements.LIST.size() == 15 and main.hud.Moment.BADGES.get_size() == Vector2(15 * 40, 80), "十五個成就，徽章圖也要十五格")
	var base := ["dist_10"]
	var cases := [
		[{"meters": 9}, ["short_run"]], [{"meters": 10}, base],
		[{"meters": 49}, base], [{"meters": 50}, base + ["dist_50"]],
		[{"meters": 500}, base + ["dist_50", "dist_100", "dist_200", "dist_500"]],
		[{"laps": 1}, base + ["flip"]], [{"laps": 2, "doubles": 1}, base + ["flip", "flip_double"]],
		[{"laps": 49}, base + ["flip"]], [{"laps": 50}, base + ["flip", "flip_many"]],
		[{"grazes": 1}, base + ["graze"]], [{"grazes": 5}, base + ["graze", "graze_five"]],
		[{"grabs": 29}, base], [{"grabs": 30}, base + ["grab_30"]],
		[{"meters": 40, "best": 43}, base + ["so_close"]], [{"meters": 40, "best": 44}, base],
		[{"meters": 40, "best": 39}, base], [{"meters": 3, "best": 0}, ["short_run"]],
		[{"attempts": 99}, base], [{"attempts": 100}, base + ["try_100"]],
		[{"hang": 9.9}, base], [{"hang": 10.0}, base + ["hang_10"]],
	]
	var wrong := ""
	for c: Array in cases:
		if _done(c[0]) != Array(c[1], TYPE_STRING, "", null):
			wrong = "%s 拿到 %s" % [c[0], _done(c[0])]
	_check(wrong == "", "成就門檻要剛好：%s" % wrong)


## 開一局，讓它停在這個距離就死
func _end_at(pixels: float) -> void:
	main.restart()
	_last_tap_reset()
	main.handle_press()
	main.distance = pixels
	main._game_over()


# ---- 大場面：破紀錄或拿到新成就才出，不拖慢重來 ----
func _test_moment() -> void:
	print("[大場面]")
	var was_loaded: bool = Ads.loaded
	Ads.loaded = true
	var moment: Control = main.hud._moment
	var screen: Vector2 = get_viewport().get_visible_rect().size
	_have(6400.0, ["dist_10"])
	_end_at(7200.0)
	_check(moment.visible and not main.hud._panel.visible, "破紀錄要出大場面，不放平常的面板")
	_check(moment._title.text == "新紀錄！" and moment._meters.text == "72 m" and moment._points.text == "720 分", "大場面要有公尺和分數")
	_check(moment._cards.get_child_count() == 1 and GameState.achievements == ["dist_10", "dist_50"], "這一局拿到的成就要有卡片，也要記下來")
	_check(main.RETRY_DELAY == 0.6, "重來要等的時間不能變長")
	for i in 60:
		await _tick()
	_touch(Vector2(150, 600))
	_check(main.phase == Main.Phase.GAME_OVER, "半秒內還不能重來（防手滑）")
	for i in 14:
		await _tick()
	_touch(moment._cards.get_child(0).get_global_rect().get_center())
	_check(main.phase == Main.Phase.READY and not moment.visible, "過 0.6 秒按在卡片上也要能重來，大場面馬上收掉")
	_check(not moment._pop.is_valid() and moment._cards.get_child_count() == 0, "重來時動畫和卡片都要收乾淨")

	_end_at(5000.0)
	_check(not moment.visible and main.hud._panel.visible, "沒破紀錄、沒有新成就，就是平常的面板")
	_have(6400.0, ["dist_10", "dist_50"])
	_end_at(500.0)
	_check(moment.visible and moment._title.text == "拿到成就！", "只有新成就沒破紀錄，標題要寫拿到成就")
	_have(6400.0, _all_ids())
	_end_at(7200.0)
	_check(moment.visible and not moment._cards.visible, "只破紀錄沒新成就，不放卡片")

	# 一次拿很多個：排得下的放卡片，其他寫還有幾個
	_have(0.0, [])
	_end_at(120000.0)
	for i in 74:
		await _tick()
	await get_tree().process_frame
	var cards: Array = moment._cards.get_children()
	var more: Label = cards[-1].get_child(0)
	_check(cards.size() >= 3 and more.text == "還有\n%d 個" % (5 - (cards.size() - 1)), "放不下的要寫還有幾個")
	_check(cards[0].get_global_rect().position.x >= 24.0 and cards[-1].get_global_rect().end.x <= screen.x - 24.0, "卡片不能超出畫面")
	var guard: Rect2 = Ads.banner_rect().grow(Ads.GUARD)
	var clear := true
	for part: Control in [moment._cheer, moment._title, moment._meters, moment._points] + cards:
		clear = clear and not guard.intersects(part.get_global_rect())
	_check(clear, "橫幅和它旁邊不算重來的範圍，不該擠到大場面")
	_check(cards[0].get_global_rect().end.y + 12.0 <= main.hud._hint.get_global_rect().end.y - 45.0, "卡片不能壓到再來一次的提示字")
	_touch(Vector2(screen.x * 0.5, 40.0))
	_check(main.phase == Main.Phase.GAME_OVER, "大場面時按到廣告也不該重來")
	_touch(moment._cheer.get_global_rect().get_center())
	_check(main.phase == Main.Phase.READY, "按在青蛙身上也要能重來")
	Ads.loaded = was_loaded


## 準備起跳時右上角的「成就」：做法跟隱私與授權一樣
func _test_badge_page() -> void:
	print("[成就頁]")
	var hud: CanvasLayer = main.hud
	_have(6400.0, ["dist_10", "dist_50", "flip", "short_run"])
	main.restart()
	await get_tree().process_frame
	await get_tree().process_frame
	var box: Rect2 = hud._badges.get_global_rect()
	var at := box.get_center()
	_check(hud._badges_label.text == "成就 4/15", "入口要寫拿到幾個")
	_check(hud._legal.get_global_rect().position.x - box.end.x >= 24.0, "成就和隱私與授權中間至少留 24")
	_check(hud.is_on_badges(at) and not hud.is_on_legal(at), "兩顆按鈕的範圍不能疊到")
	_touch(at)
	_check(main.phase == Main.Phase.READY and not hud.is_page_open(), "按下去不該起跳，也還不能打開")
	_lift(at)
	_check(hud._badge_page.visible and not hud._legal_page.visible, "放開才打開成就頁")
	_check(hud._badge_page._grid.get_child_count() == 15 and hud._badge_page._title.text == "成就 4/15", "成就頁要有十五個")
	_touch(Vector2(200, 400))
	_check(main.phase == Main.Phase.READY, "成就頁開著，按哪裡都不該起跳")
	hud._badge_page.hide()
	_touch(at)
	_lift(Vector2(200, 400))
	_check(main.phase == Main.Phase.READY and not hud.is_page_open(), "按了滑開再放手，當作取消")
	_touch(Vector2(200, 400))
	_check(main.phase == Main.Phase.PLAYING and not hud.is_on_badges(at), "按其他地方照樣起跳，玩的時候入口要收起來")


# ---- 飛很遠：物件數不會一直長、每個接點都搆得到 ----
func _test_soak() -> void:
	print("[長距離生成]")
	main.level.seed_value = 7
	main.restart()
	main.set_physics_process(false)
	var level: Node2D = main.level
	var anchors: Node2D = main.anchors
	var x := 0.0
	var count_early := 0
	var count_late := 0
	var max_gap := 0.0
	var min_y := INF
	var max_y := -INF
	var same_height_streak := 0
	var worst_streak := 0
	var last_checked: Node2D = null
	var total_px := 600000.0
	var seen_saws := {}
	var saws_top := 0
	var saws_low := 0
	var saws_offscreen := 0
	var saw_min_dist := INF
	while x < total_px:
		x += 300.0
		level.update(x)
		var n: int = anchors.get_child_count() + level.get_child_count()
		if x < total_px * 0.25:
			count_early = maxi(count_early, n)
		elif x > total_px * 0.75:
			count_late = maxi(count_late, n)
		var act: Array = anchors.active
		for i in range(1, act.size()):
			var a: Node2D = act[i - 1]
			var b: Node2D = act[i]
			if last_checked != null and b.position.x <= last_checked.position.x:
				continue
			max_gap = maxf(max_gap, a.position.distance_to(b.position))
			min_y = minf(min_y, b.position.y)
			max_y = maxf(max_y, b.position.y)
			if absf(a.position.y - b.position.y) < 8.0:
				same_height_streak += 1
			else:
				same_height_streak = 0
			worst_streak = maxi(worst_streak, same_height_streak)
		for o in level.obstacles:
			if o.kind != Obstacle.Kind.SAW or seen_saws.has(o.position.x):
				continue
			seen_saws[o.position.x] = true
			var nearest := INF
			var line_y := 0.0
			for a in act:
				var dist: float = a.position.distance_to(o.position)
				if dist < nearest:
					nearest = dist
					line_y = a.position.y
			saw_min_dist = minf(saw_min_dist, nearest)
			if o.get_meta("where", "") == "top":
				saws_top += 1
			else:
				saws_low += 1
			if o.position.y < 34.0:
				saws_offscreen += 1
		if not act.is_empty():
			last_checked = act[-1]
	print("  飛了 %d m：前段節點最多 %d，後段最多 %d，池子裡接點 %d、障礙物 %d" % [
		GameState.to_meters(total_px), count_early, count_late, anchors.pooled_count(), level.pooled_count()])
	print("  相鄰接點最遠 %.0f（舌頭最長 %.0f），高度範圍 %.0f～%.0f，連續同高最多 %d 個" % [
		max_gap, t.max_tongue_length, min_y, max_y, worst_streak])
	print("  鋸齒：上方 %d 顆、下方 %d 顆，離接點最近 %.0f" % [saws_top, saws_low, saw_min_dist])
	_check(saws_top > 100 and saws_low > 100, "上方和下方都要有鋸齒")
	_check(saw_min_dist >= t.saw_anchor_distance - 1.0, "鋸齒不該貼著接點")
	_check(saws_offscreen == 0, "鋸齒不該放在畫面上緣之外")
	_check(count_late <= count_early + 3, "飛很遠之後節點數不該比前段多")
	_check(count_late < 80, "節點總數應該有上限")
	var d: Difficulty = level.difficulty
	_check(max_gap <= d.value("gap_max_px", d.ramp_end()) + d.value("height_step_px", d.ramp_end()), "相鄰接點距離不該超過設定的上限")
	_check(max_y - min_y > 80.0, "接點高度應該有變化")
	_check(worst_streak < 4, "不該連續好幾個接點都在同一高度")
	main.set_physics_process(true)
