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

const SEEDS := [11, 22, 33, 44, 55, 66, 77, 88, 99, 110]
const RUN_LIMIT_SECONDS := 90.0
const EXPECTED_CHECKS := 48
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
	await _test_bot_runs()
	await _test_restart()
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
	var o: Node2D = ObstacleScene.instantiate()
	add_child(o)
	o.setup(Obstacle.Kind.SPIKE, Vector2(0, 690), 100.0)
	_check(o.hits(Vector2(0, 600), 26.0), "青蛙壓在地刺頂端應該算撞到")
	_check(not o.hits(Vector2(0, 540), 26.0), "青蛙在地刺上方有空隙不該算撞到")
	_check(not o.hits(Vector2(120, 650), 26.0), "青蛙在地刺旁邊不該算撞到")
	o.setup(Obstacle.Kind.SAW, Vector2(0, 300), 34.0)
	_check(o.hits(Vector2(30, 300), 26.0), "青蛙碰到鋸齒應該算撞到")
	_check(not o.hits(Vector2(90, 300), 26.0), "青蛙離鋸齒夠遠不該算撞到")
	o.queue_free()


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


## 按住式的機器人：飛行中條件到了就按住，往前盪到大約 45 度放手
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


func _bot_decide(frog: Node2D) -> bool:
	if t.auto_regrab:
		if frog.state == Frog.PlayerState.FLYING:
			# 飛行中：下一個接點搆得到，而且夠近或已經在往下掉，就點
			if frog.auto_grab_pending:
				return false
			var nt: Node2D = frog.next_target()
			if not frog.can_reach(nt):
				return false
			var dist: float = nt.global_position.distance_to(frog.global_position)
			return dist <= BOT_ROPE or frog.velocity.y > 150.0
		if frog.state == Frog.PlayerState.SWINGING and t.two_tap:
			# 兩段式：往前盪到大約 45 度自己放開
			return frog.swing.taut and frog.swing.omega > 0.0 and frog.swing.theta >= BOT_RELEASE_THETA
		if frog.state == Frog.PlayerState.SWINGING and not t.auto_release:
			return frog.swing.taut and frog.velocity.x > 0.0 and frog.can_reach(frog.next_target()) and frog.swing.theta >= 0.5
		return false
	match frog.state:
		Frog.PlayerState.FLYING:
			var c: Node2D = main.anchors.find_best(frog.global_position, frog.velocity, t)
			if c == null:
				return false
			var d: Vector2 = c.global_position - frog.global_position
			return (frog.velocity.y > -150.0 and d.x > 60.0) or frog.position.y > 470.0
		Frog.PlayerState.SWINGING:
			var v: Vector2 = frog.velocity
			if v.x <= 0.0:
				return false
			return rad_to_deg(atan2(-v.y, v.x)) >= 42.0 or (frog.swing.theta > 0.25 and frog.swing.omega < 0.35)
	return false


func _test_bot_runs() -> void:
	print("[機器人試玩 %d 局]" % SEEDS.size())
	var frog: Node2D = main.frog
	frog.released.connect(_on_released)
	frog.grabbed.connect(_on_grabbed)
	var grabs: Array[int] = []
	var dists: Array[float] = []
	var worst_next_tick_jump := 0.0
	var ignored_ok := true
	var max_nodes := 0
	var auto_releases := 0
	for s in SEEDS:
		main.level.seed_value = s
		main.restart()
		await _tick()
		_grab_prev_index = -1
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
			if frog.state == Frog.PlayerState.SHOOTING_TONGUE or frog.state == Frog.PlayerState.RETRACTING:
				var before: int = frog.state
				if frog.tap() or frog.state != before:
					ignored_ok = false
			elif t.hold_mode:
				_bot_hold(frog)
			elif _bot_decide(frog):
				frog.tap()
			max_nodes = maxi(max_nodes, main.anchors.get_child_count() + main.level.get_child_count())
			await _tick()
		grabs.append(frog.grab_count)
		dists.append(main.distance)
		auto_releases += frog.auto_release_count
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
	print("  放開 %d 次（其中舌頭自己放開 %d 次），放開瞬間速度大小誤差最大 %.1f，下一格速度變化最大 %.1f" % [
		_rel_count, auto_releases, _rel_speed_err, worst_next_tick_jump])
	print("  舌頭長度平均 %.0f（最短 %.0f、最長 %.0f），放開速度平均 %.0f" % [
		rope_sum / maxf(_ropes.size(), 1.0), _ropes[0], _ropes[-1], speed_sum / maxf(_rel_speeds.size(), 1.0)])
	print("  距離中位數 %d m，最遠 %d m，場上節點最多 %d 個，跳過接點 %d 次" % [
		GameState.to_meters(dists[dists.size() / 2]), GameState.to_meters(dists[-1]), max_nodes, _grab_skips])
	_check(_rel_count >= 20, "機器人應該放開至少 20 次")
	_check(_rel_speed_err < 30.0, "放開瞬間速度必須接得上，不能被重設")
	_check(worst_next_tick_jump < 40.0, "放開後下一格速度不該被重設")
	_check(ignored_ok, "舌頭伸出與收回中應該不理點擊")
	_check(good * 10 >= SEEDS.size() * 7, "至少七成的局要能連續黏放 6 次以上")
	_check(dists[-1] >= 5000.0, "最好的一局應該飛超過 50 m")
	_check(max_nodes < 80, "遊玩中接點與障礙物節點數應該有上限")
	if t.auto_regrab:
		_check(_grab_skips == 0, "一次只黏下一個接點，不該跳過")
	else:
		_passed += 1
	if t.auto_regrab and (t.two_tap or t.hold_mode):
		_check(auto_releases * 10 <= _rel_count, "兩段式：放開應該幾乎都是玩家點的，不是舌頭自己放")
	elif t.auto_regrab and t.auto_release:
		_check(auto_releases * 10 >= _rel_count * 8, "黏住後舌頭應該自己放開（至少八成）")
	else:
		_passed += 1


# ---- 死亡、再來一次 ----
func _test_restart() -> void:
	print("[死亡與重新開始]")
	var frog: Node2D = main.frog
	main.level.seed_value = 5
	main.restart()
	_check(main.phase == Main.Phase.READY and frog.state == Frog.PlayerState.READY, "重來後應該回到準備狀態")
	main._last_tap_frame = -1
	main.handle_tap()
	_check(main.phase == Main.Phase.PLAYING and frog.state == Frog.PlayerState.FLYING, "點一下應該起跳")
	_check(frog.velocity.x > 0.0 and frog.velocity.y < 0.0, "起跳應該往前往上")
	if t.hold_mode:
		main.handle_lift()
	# 完全不點，讓牠掉下去
	var guard := 0
	while main.phase == Main.Phase.PLAYING and guard < 120 * 20:
		guard += 1
		await _tick()
	_check(main.phase == Main.Phase.GAME_OVER, "掉到地面危險區應該死亡")
	if t.hold_mode:
		_check(frog.grab_count == 0, "按住式：起跳後就放手、不再按，應該什麼都沒黏到就掉下去")
	elif t.auto_regrab and t.auto_release:
		_check(frog.grab_count == 1 and frog.auto_release_count == 1, "不再點的話：只黏第一個、舌頭自己放開、然後掉下去")
	else:
		_passed += 1
	_check(frog.state == Frog.PlayerState.DEAD, "死亡後青蛙應該是死亡狀態")
	_check(not frog.tap(), "死亡後不該再收點擊")
	var died_at: float = main.distance
	_check(GameState.best_distance >= died_at, "最高紀錄應該不小於這一局")
	main._last_tap_frame = -1
	main.handle_tap()
	_check(main.phase == Main.Phase.GAME_OVER, "剛死的瞬間點擊不該馬上重來（防手滑）")
	for i in 120:
		await _tick()
	main._last_tap_frame = -1
	main.handle_tap()
	_check(main.phase == Main.Phase.READY, "過了一下再點應該重新開始")
	_check(main.distance == 0.0 and frog.grab_count == 0, "重新開始後距離與次數歸零")
	_check(frog.position.distance_to(main._start) < 0.01, "重新開始後青蛙回到起點")
	# 切換操作方式：實體按鍵（模擬中文輸入法下 keycode 是空的），以及點右上角的鈕
	var was: int = main.current_mode()
	await _press_key(KEY_2)
	_check(main.current_mode() == 1 and main.phase == Main.Phase.READY, "按 2 應該換成兩段式並回到準備畫面")
	await _press_key(KEY_1)
	_check(main.current_mode() == 0, "按 1 應該換成按住式")
	await get_tree().process_frame
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = main.hud.mode_rect().get_center()
	main.hud._input(touch)
	_check(main.current_mode() == 1 and main.phase == Main.Phase.READY, "點右上角的鈕應該換下一種操作，而且不會起跳")
	# 按住式：按住黏著、放手放開、還沒黏到就放手會取消
	main.set_mode(0)
	main._last_tap_frame = -1
	main.handle_tap()
	var guard2 := 0
	while frog.state != Frog.PlayerState.SWINGING and guard2 < 120 * 5:
		guard2 += 1
		await _tick()
	var held_ok: bool = frog.state == Frog.PlayerState.SWINGING
	for i in 120 * 3:
		await _tick()
	held_ok = held_ok and frog.state == Frog.PlayerState.SWINGING and main.phase == Main.Phase.PLAYING
	main.handle_lift()
	_check(held_ok and frog.state == Frog.PlayerState.RETRACTING, "按住式：按著就一直黏著，放手才放開")
	main.set_mode(was)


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
	_check(max_gap <= t.gap_max_hard + t.height_step_hard, "相鄰接點距離不該超過設定的上限")
	_check(max_y - min_y > 80.0, "接點高度應該有變化")
	_check(worst_streak < 4, "不該連續好幾個接點都在同一高度")
	main.set_physics_process(true)
