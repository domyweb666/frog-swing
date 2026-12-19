extends Node2D
## 無限關卡：照青蛙的位置往前補接點與障礙物，後面的回收。
## 不是純亂數：生成器自己帶一隻看不見的青蛙，用跟真的青蛙一樣的物理走一條「參考路線」，
## 障礙物只准放在參考路線的空隙之外，所以每一段至少有一條過得去的路線。
## 空隙不是一條線，是一塊：放手早一點晚一點、按下早一點晚一點的九種組合都要過得去（_side_routes），
## 上一段按得偏早、偏晚的人接下來那一段也要過得去（_carry_route）。
## 難度只看第幾個接點（scripts/game/difficulty.gd），不看玩家，同一個種子一定是同一關。

const ObstacleScene := preload("res://scenes/obstacles/Spike.tscn")
const Obstacle := preload("res://scripts/world/obstacle.gd")
const Difficulty := preload("res://scripts/game/difficulty.gd")
const SwingPhysics := preload("res://scripts/player/swing_physics.gd")

## 參考青蛙每一格的時間，跟 project.godot 的物理格數一樣
const REF_DT := 1.0 / 120.0
## 青蛙伸腿最遠 66，再留一點
const REF_REACH := 70.0
## 早放、晚放那幾條旁邊路線用實際大小就好，不留多的
const SIDE_REACH := 54.0
## 找 45 度放手那條路上的位置時試幾個
const HABIT_TRIES := 12
## 每次都 45 度放手的人通常盪得比參考青蛙慢
const HABIT_SPEEDS := [0.8, 1.0, 0.9]
## 鋸齒離他的路線多近才算擋到
const HABIT_REACH := 36.0
const HABIT_TICKS := 42
## 旁邊路線的弧線多留幾度
const ARC_EXTRA := 8.0
## 鋸齒沿著飛行路線放在哪一段
const SAW_ALONG_MIN := 0.2
const SAW_ALONG_MAX := 0.9
## 荊棘尖比 ground_y 高多少（跟 backdrop.THORN_RISE 一樣）
const THORN_RISE := 33.0
## 參考青蛙黏住時的舌頭長度，在 ref_rope_length 上下差多少
const REF_ROPE_SPREAD := 45.0
## 參考青蛙往前盪要能從 REF_SWING_LATE 度以下一路盪到 REF_SWING_MIN 度，才算接得下去
const REF_SWING_LATE := 35.0
const REF_SWING_MIN := 70.0
## 超過這個角度就不放手了
const REF_SWING_MAX := 78.0
## 找路時依序試的 [放手角度往 45 度靠幾度, 舌頭長度加減多少]
const REF_TRIES := [
	[0.0, 0.0], [0.0, -30.0], [5.0, 0.0], [0.0, 30.0], [5.0, -30.0], [10.0, 0.0], [5.0, 30.0], [10.0, -30.0],
	[15.0, 0.0], [10.0, 30.0], [0.0, -60.0], [10.0, -60.0], [-5.0, 0.0], [15.0, -30.0], [20.0, 0.0], [0.0, 60.0],
	[10.0, 60.0], [25.0, 0.0], [20.0, -60.0], [-10.0, 0.0], [30.0, -30.0], [20.0, 90.0], [35.0, 0.0], [45.0, 0.0], [55.0, 0.0],
]
const REF_GAP_TRIES := [-20.0, 20.0, -40.0, 40.0, -60.0, 60.0, -80.0, 80.0, -100.0, 100.0]
## 最多等到第幾次往前盪才放手
const REF_PASSES := 3
## 第一個接點可以按著不放多久都不會撞到東西
const FIRST_HANG_TICKS := 480
## 陷阱段的正解窗口離 45 度放手那一刻至少再多幾格（一格 1/120 秒），鋸齒才擺得進去
const TRAP_GAP := 5
## 陷阱段保證的窗口是一般段落的幾成：窗口太寬的話正解離 45 度太遠，根本排不出陷阱。
## 鋸齒只擋 45 度那條路，從它上面或下面過去的路實際上比保證的寬
const TRAP_WINDOW := 0.45
## 陷阱段的保證窗口最少幾格（一格 1/120 秒），後段窗口本來就窄，不再打折
const TRAP_WINDOW_MIN := 5
## 按下的時間窗是放手的幾倍：按太早舌頭太長會掃到荊棘，要多給一點
const PRESS_WINDOW := 1.5
## 為了找「早晚都過得去」的路線最多試幾條，免得生成時卡一下
const REF_SIDE_TRIES := 10
## 貼著邊放的障礙物，重算一次會差一點點小數，不算擋路
const ROUTE_SLACK := 0.5
## 窗口裡除了正中間以外有幾條旁邊路線：放手早／準／晚 × 按下早／準／晚
const SIDE_COUNT := 8
## 參考青蛙黏住下一個接點時，舌頭最好不要比這個短：太短會轉得很快，下一段放手的時機只剩一瞬間
const REF_ROPE_COMFORT := 170.0

## 0 = 每局不同；填別的數字就每局都一樣（測試用）
@export var seed_value := 0
@export var obstacles_enabled := true

var tuning: Resource
var anchors: Node = null
var difficulty := Difficulty.new()
## 場上的障礙物
var obstacles: Array[Node2D] = []

var _pool: Array[Node2D] = []
var _rng := RandomNumberGenerator.new()
var _last := Vector2.ZERO
var _spawned := 0

## 參考路線的紀錄，測試用來重播：第 i 項是黏住第 i 個接點後過幾格放手、放手後過幾格按下、
## 窗口裡八條旁邊路線有幾條也過得去
var route_log: Array[Vector3i] = []
## 找不到參考路線、只好挪動接點幾次／怎麼挪都沒用幾次（後者一定要是 0）
var route_moves := 0
var route_failures := 0
## 有幾段找不到「早晚都過得去」的路線，只好收窗口比較窄的
var route_tight := 0
## 放了幾顆真的擋在 45 度放手那條路上的鋸齒
var route_traps := 0
## 最後生成的那一段的參考路線和旁邊路線（tests/probe.gd 畫示意圖用）
var last_route := {}
## 參考青蛙：剛黏住 _last 那一刻的擺盪狀態，和正在試的位置、速度
var _ref_swing := SwingPhysics.new()
var _ref_pos := Vector2.ZERO
var _ref_vel := Vector2.ZERO
var _next_arcs: Array[PackedVector2Array] = []
## 上一段按得偏早（舌頭長）和偏晚（舌頭短）的人，剛黏住 _last 那一刻的擺盪狀態
var _carry: Array[SwingPhysics] = []


func reset(start: Vector2) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	for o in obstacles:
		_retire(o)
	obstacles.clear()
	anchors.clear()
	_spawned = 0
	route_log.clear()
	route_moves = 0
	route_failures = 0
	route_tight = 0
	route_traps = 0
	_carry.clear()
	# 第一個接點位置固定，起跳後一定抓得到
	_last = Vector2(start.x + 290.0, tuning.anchor_y_min + 60.0)
	anchors.spawn(_last, 0)
	_spawned = 1
	_ref_launch(start)


## 每個物理格呼叫：focus_x 是青蛙的 x，keep 是青蛙正抓著的接點
func update(focus_x: float, keep: Node2D = null) -> void:
	while _last.x < focus_x + tuning.spawn_ahead:
		_spawn_next()
	var limit: float = focus_x - tuning.despawn_behind
	anchors.recycle_before(limit, keep)
	var i := 0
	while i < obstacles.size():
		if obstacles[i].position.x < limit:
			_retire(obstacles[i])
			obstacles.remove_at(i)
		else:
			i += 1


func pooled_count() -> int:
	return _pool.size()


func _spawn_next() -> void:
	var index := _spawned - 1
	var gap := _rng.randf_range(difficulty.value("gap_min_px", index), difficulty.value("gap_max_px", index))
	var step := difficulty.value("height_step_px", index)
	# 高度一定要和上一個差一截；撞到上下限就改往另一邊
	var dy_pick := _rng.randf_range(minf(tuning.height_step_min, step), step)
	if _rng.randf() < 0.5:
		dy_pick = -dy_pick
	# 接點越低，舌頭能用的長度越短（太長會掃到荊棘），所以最低能到哪裡也跟著難度走
	var low := minf(tuning.anchor_y_max, difficulty.value("anchor_low_px", index))
	if _last.y + dy_pick < tuning.anchor_y_min or _last.y + dy_pick > low:
		dy_pick = -dy_pick
	var y := clampf(_last.y + dy_pick, tuning.anchor_y_min, low)
	var spread := difficulty.value("route_spread_deg", index)
	# 正解不是偏早就是偏晚，不會剛好落在 45 度附近，永遠同一個角度放手才過不了關
	var off := _rng.randf_range(spread * 0.6, spread)
	if _rng.randf() < 0.5:
		off = -off
	var angle: float = tuning.ref_ideal_angle + off
	var rope: float = tuning.ref_rope_length + _rng.randf_range(-REF_ROPE_SPREAD, REF_ROPE_SPREAD)
	var next := Vector2(_last.x + gap, y)
	var trap := _rng.randf() * 1000.0 < difficulty.value("trap_permille", index)
	var window := roundi(difficulty.value("window_ms", index) * 0.5 / 1000.0 / REF_DT)
	var route := _find_route(next, angle, rope, window, trap)
	for shift: float in REF_GAP_TRIES:
		if not route.is_empty():
			break
		# 這個間距接不到：挪一點再找，還是在難度表的範圍裡。只看種子，不會因為玩家而不同
		if gap + shift < difficulty.value("gap_min_px", index) or gap + shift > difficulty.value("gap_max_px", index):
			continue
		route_moves += 1
		next.x = _last.x + gap + shift
		route = _find_route(next, angle, rope, window, trap)
	if route.is_empty():
		route_failures += 1
		push_error("第 %d 個接點找不到過得去的路線（種子 %d）" % [_spawned, seed_value])
		_restart_ref(next)
	last_route = route
	anchors.spawn(next, _rng.randi_range(0, 2))
	_spawned += 1
	if obstacles_enabled and not route.is_empty():
		_spawn_obstacles(next, index, route)
	_last = next


## 障礙物不是亂放的。青蛙從 a 到 b 的路線是：掛在 a 下面盪 → 放開 → 飛一段 → 點一下黏住 b。
## 每一段先有一條走得通的參考路線，再算出放手和按下「早一點、準時、晚一點」的八條旁邊路線，
## 加上上一段按得偏早、偏晚的人會走的路線，障礙物從參考路線往外推，推到這些全部過得去為止。所以：
## - 上方鋸齒：太晚放開（衝太高）會撞到
## - 下方鋸齒：太早放開（又平又低）會撞到
## - 地刺：放在 b 的正下方，黏 b 的時候舌頭太長會掃到
## 參考路線的放手角度每一段都不同，所以固定角度、固定節奏過不了關。
func _spawn_obstacles(b: Vector2, index: int, route: Dictionary) -> void:
	# 正解偏晚放手（飛得高）時，習慣 45 度放手的人飛在下面，陷阱就放下面；偏早就放上面
	var trap_low: bool = route.angle > tuning.ref_ideal_angle
	var has_low := false
	# 該抽的先全部抽好，不管後面用不用得到，抽的次數才固定
	var extra_roll := _rng.randf() * 1000.0
	var spike_roll := _rng.randf() * 1000.0
	var along := _rng.randf()
	var spike_shift := Vector2(_rng.randf_range(-30.0, 30.0), _rng.randf_range(-15.0, 15.0))

	if route.has("trap"):
		if _try_saw(route, index, along, trap_low, true):
			route_traps += 1
			has_low = trap_low
	# 本來就沒有餘裕的段落不再加鋸齒
	if route.sides.size() == SIDE_COUNT and extra_roll < difficulty.value("saw_extra_permille", index):
		if _try_saw(route, index, along, not trap_low, false):
			has_low = has_low or not trap_low
	# 同一段不同時放下方鋸齒和地刺，免得下面整個封死
	if not has_low and spike_roll < difficulty.value("spike_permille", index):
		_try_spike(route, index, b, spike_shift)


func _try_saw(route: Dictionary, index: int, along: float, low: bool, trap: bool) -> bool:
	var bob := difficulty.value("saw_bob_px", index)
	var p := _saw_spot(route, along, difficulty.value("saw_clearance_px", index), bob, 1.0 if low else -1.0, trap)
	if not _saw_fits(p, bob):
		return false
	_place(Obstacle.Kind.SAW, p, tuning.saw_radius, bob, "low" if low else "top")
	return true


## 太低會埋進荊棘，太高會跑出畫面，看不到的不放
func _saw_fits(p: Vector2, bob: float) -> bool:
	return p.y <= tuning.ground_y - tuning.saw_radius - 40.0 - bob and p.y >= tuning.saw_radius + 10.0 + bob


func _try_spike(route: Dictionary, index: int, b: Vector2, shift: Vector2) -> bool:
	var h: float = tuning.ground_y - (b.y + difficulty.value("spike_rope_px", index)) + shift.y
	var x := b.x + shift.x
	# 這幾條路線掃得到就往下縮
	h = minf(h, _spike_room(x, route.path, REF_REACH))
	for side: Dictionary in route.sides:
		h = minf(h, _spike_room(x, side.path, SIDE_REACH))
	for path: PackedVector2Array in route.carried:
		h = minf(h, _spike_room(x, path, SIDE_REACH))
	if h < 50.0:
		return false
	_place(Obstacle.Kind.SPIKE, Vector2(x, tuning.ground_y), h)
	return true


## 鋸齒放哪。trap：放在「每次都 45 度放手」會飛過的路上；不然就放在參考路線飛行那一段的旁邊。
## 兩種都往上（dir = -1）或往下（dir = 1）推到每條該過得去的路線都過得去為止。
func _saw_spot(route: Dictionary, along: float, clear: float, bob: float, dir: float, trap: bool) -> Vector2:
	var around: Array[PackedVector2Array] = route.arcs.duplicate()
	for side: Dictionary in route.sides:
		around.append(side.path)
	around.append_array(route.carried)
	var habits: Array[PackedVector2Array] = route.habits
	if not trap or habits.is_empty():
		var path: PackedVector2Array = route.path
		return _push_clear(path[roundi(lerpf(route.release, route["catch"], lerpf(SAW_ALONG_MIN, SAW_ALONG_MAX, along)))], route.path, around, clear, bob, dir)
	# 沿著最慢和最快那兩條路各試幾個位置，從 along 開始繞一圈，挑擋到最多條的
	# 一條都擋不到的位置不算陷阱，不放
	var best := Vector2(0.0, -INF)
	var most := 0
	for i in HABIT_TRIES:
		var line := habits[i % mini(HABIT_SPEEDS.size(), habits.size())]
		var p := _push_clear(line[int(fposmod(along + float(i) / HABIT_TRIES, 1.0) * (line.size() - 1))], route.path, around, clear, bob, dir)
		if not _saw_fits(p, bob):
			continue
		var caught := 0
		for other in habits:
			if _comes_near(p, other, tuning.saw_radius + HABIT_REACH):
				caught += 1
		if caught > most:
			most = caught
			best = p
	return best


## 從 p 往上或往下移到離每一條路線、每個接點都夠遠
func _push_clear(p: Vector2, path: PackedVector2Array, around: Array[PackedVector2Array], clear: float, bob: float, dir: float) -> Vector2:
	# 每個擋路的點在 x 這條直線上佔一段：中心 y、半長。只要不在任何一段裡就好
	var spans := PackedVector2Array()
	_add_spans(spans, path, p.x, clear + bob)
	for side in around:
		_add_spans(spans, side, p.x, tuning.saw_radius + SIDE_REACH + bob)
	var near := PackedVector2Array()
	for a: Node2D in anchors.active:
		near.append(a.position)
	_add_spans(spans, near, p.x, tuning.saw_anchor_distance + bob)
	var moved := true
	while moved:
		moved = false
		for span in spans:
			if absf(p.y - span.x) < span.y - 0.01:
				p.y = span.x + span.y * dir
				moved = true
	return p


func _add_spans(spans: PackedVector2Array, points: PackedVector2Array, x: float, need: float) -> void:
	for q in points:
		var dx := absf(q.x - x)
		if dx < need:
			spans.append(Vector2(q.y, sqrt(need * need - dx * dx)))


# ---- 參考路線 ----

## 參考青蛙從起點起跳，黏住第一個接點（跟 frog.launch() 一樣：一直按著，快到最高點才吐舌）
func _ref_launch(start: Vector2) -> void:
	_next_arcs.clear()
	_ref_pos = start
	_ref_vel = Vector2(tuning.initial_forward_speed, -tuning.initial_jump_speed)
	for i in 240:
		_ref_fly()
		if _ref_vel.y >= -tuning.auto_first_grab_rise_speed and _ref_can_reach(_last):
			break
	if not _ref_shoot(_last, _ref_swing, PackedVector2Array()):
		push_error("參考青蛙起跳後黏不到第一個接點")
		_restart_ref(_last)


## 從黏住 _last 的狀態出發，找一組「第幾格放手、第幾格按下」黏得到 target 而且沿路沒東西擋。
## 先試想要的角度和舌頭長度，不行再往兩邊找。找不到回傳空的。
## trap：這一段要放陷阱，正解的整個窗口都要落在「45 度放手」那一刻之前或之後；做不到就當一般段落。
## window：放手和按下早、晚這麼多格也要過得去。八種組合都過得去、黏住時舌頭又不會太短的優先，真的沒有才收差一點的。
func _find_route(target: Vector2, angle: float, rope: float, window: int, trap: bool) -> Dictionary:
	var swing := _ref_copy(_ref_swing)
	var track: Array[Dictionary] = []
	var swing_path := PackedVector2Array([swing.get_position()])
	var spare := {}
	var tries := 0
	var inward := 1.0 if angle < tuning.ref_ideal_angle else -1.0
	for trip in REF_PASSES:
		# 掛在 _last 下面盪的過程，盪到第 trip 次往前為止；這一趟沒路才往下算下一趟
		_swing_until_pass_ends(swing, trip, track, swing_path)
		if trap and trip == 0:
			var narrow := maxi(roundi(window * TRAP_WINDOW), mini(window, TRAP_WINDOW_MIN))
			for release in _trap_releases(track, angle, narrow):
				for shift: float in [0.0, -30.0, 30.0]:
					var aim := rope + shift
					var found := _try_route(track[release], swing_path, release + 1, target, aim, -1)
					if found.is_empty() or not _is_route_free(found.path, REF_REACH):
						continue
					found.sides = _side_routes(track, swing_path, release, target, aim, found.press, narrow, SIDE_COUNT)
					if found.sides.size() == SIDE_COUNT:
						found.angle = rad_to_deg(track[release].theta)
						found["pass"] = trip
						found.trap = true
						return _take_route(found, track)
		for shift: Array in REF_TRIES:
			var want := deg_to_rad(clampf(angle + shift[0] * inward, 12.0, REF_SWING_MAX - 2.0))
			var release := -1
			for i in track.size():
				if track[i]["pass"] == trip and track[i].theta >= want:
					release = i
					break
			if release < 0:
				continue
			var aim := clampf(rope + shift[1], 120.0, 400.0)
			var found := _try_route(track[release], swing_path, release + 1, target, aim, -1)
			if found.is_empty() or not _is_route_free(found.path, REF_REACH):
				continue
			tries += 1
			found.angle = rad_to_deg(track[release].theta)
			found["pass"] = trip
			found.sides = _side_routes(track, swing_path, release, target, aim, found.press, window, 0 if spare.is_empty() else spare.sides.size())
			var comfy: bool = found.arrived.length >= REF_ROPE_COMFORT
			if found.sides.size() == SIDE_COUNT and comfy:
				return _take_route(found, track)
			found.score = found.sides.size() * 2 + (1 if comfy else 0)
			if spare.is_empty() or found.score > spare.score:
				spare = found
			if tries >= REF_SIDE_TRIES:
				return _take_tight(spare, track)
		# 這一趟就有路可走，不為了更寬的窗口再等一趟
		if not spare.is_empty():
			break
	if spare.is_empty():
		return {}
	return _take_tight(spare, track)


func _take_tight(spare: Dictionary, track: Array[Dictionary]) -> Dictionary:
	if spare.sides.size() < SIDE_COUNT:
		route_tight += 1
	return _take_route(spare, track)


## 陷阱段可以選的放手時刻
func _trap_releases(track: Array[Dictionary], angle: float, window: int) -> Array[int]:
	var habit := -1
	var wanted := -1
	var last := -1
	for i in track.size():
		if track[i]["pass"] != 0:
			continue
		last = i
		if habit < 0 and track[i].theta >= deg_to_rad(tuning.ref_ideal_angle):
			habit = i
		if wanted < 0 and track[i].theta >= deg_to_rad(angle):
			wanted = i
	var picks: Array[int] = []
	if habit < 0:
		return picks
	if wanted < 0:
		wanted = last
	var apart := window + TRAP_GAP
	var early := mini(wanted, habit - apart)
	var late := maxi(wanted, habit + apart)
	# 優先要人早放：這時 45 度的路線在上面，鋸齒擺得進去。要人晚放時 45 度在下面，兩邊的擺盪弧線佔滿了，鋸齒只能擺很低
	var sides: Array = [[early, -5], [late, 5]]
	for side: Array in sides:
		for n in 2:
			var at: int = side[0] + side[1] * n
			if at - window >= 0 and at <= last:
				picks.append(at)
	return picks


func _swing_until_pass_ends(swing: SwingPhysics, trip: int, track: Array[Dictionary], swing_path: PackedVector2Array) -> void:
	var seen := false
	for i in 360:
		swing.step(REF_DT, tuning.gravity, tuning.swing_damping, tuning.swing_pump_accel, tuning.max_forward_speed)
		swing_path.append(swing.get_position())
		var forward: bool = swing.taut and swing.omega > 0.0
		track.append({"pass": trip if forward and swing.theta > 0.0 else -1, "theta": swing.theta, "pos": swing.get_position(), "vel": swing.get_velocity()})
		if seen and not forward:
			return
		seen = seen or (forward and swing.theta > 0.0)


func _take_route(found: Dictionary, track: Array[Dictionary]) -> Dictionary:
	found.habits = _habit_flights(track, found["pass"])
	var hang := _ref_swing
	_ref_swing = found.arrived
	# 上一段的旁邊路線黏住 _last 之後盪的弧線，只留到這一段放手的角度為止：舌頭長短差一點的人也要盪得過來
	found.arcs = [] as Array[PackedVector2Array]
	for arc: PackedVector2Array in _next_arcs:
		var kept := PackedVector2Array()
		for q in arc:
			var d := q - _last
			if absf(d.x) < 1.0 or d.x < 0.0 or atan2(d.x, d.y) < deg_to_rad(found.angle + ARC_EXTRA):
				kept.append(q)
		found.arcs.append(kept)
	# 第一個接點要能安心掛著：新手還在看怎麼玩，按著不放這幾秒不會撞到東西
	if route_log.is_empty():
		var rest := PackedVector2Array()
		for i in FIRST_HANG_TICKS:
			hang.step(REF_DT, tuning.gravity, tuning.swing_damping, tuning.swing_pump_accel, tuning.max_forward_speed)
			rest.append(hang.get_position())
		found.arcs.append(rest)
	found.carried = [] as Array[PackedVector2Array]
	for state in _carry:
		var path := _carry_route(state, found)
		if not path.is_empty():
			found.carried.append(path)
	_next_arcs.clear()
	_carry.clear()
	for side: Dictionary in found.sides:
		_next_arcs.append(side.path.slice(side["catch"]))
		if side.on_time:
			_carry.append(side.arrived)
	route_log.append(Vector3i(found.release, found.press, found.sides.size()))
	return found


## 同一趟在 45 度放手會飛過哪裡（只看飛的那一段），鋸齒拿這些當陷阱：
## 參考青蛙自己快一點、慢一點的，加上舌頭長短差一點的那幾種
func _habit_flights(track: Array[Dictionary], trip: int) -> Array[PackedVector2Array]:
	var flights: Array[PackedVector2Array] = []
	var habit := deg_to_rad(tuning.ref_ideal_angle)
	for step: Dictionary in track:
		if step["pass"] == trip and step.theta >= habit:
			for ratio: float in HABIT_SPEEDS:
				flights.append(_flight_from(step.pos, step.vel * ratio))
			break
	for arc in _next_arcs:
		for i in arc.size() - 1:
			var d := arc[i] - _last
			if d.x > 0.0 and arc[i + 1].x > arc[i].x and atan2(d.x, d.y) >= habit:
				flights.append(_flight_from(arc[i], (arc[i + 1] - arc[i]) / REF_DT))
				break
	return flights


func _flight_from(pos: Vector2, vel: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array([pos])
	_ref_pos = pos
	_ref_vel = vel
	for i in HABIT_TICKS:
		_ref_fly()
		if _ref_pos.y > _ref_floor():
			break
		path.append(_ref_pos)
	return path


## 窗口裡的八條旁邊路線：放手早 window 格／準時／晚 window 格，各配上按下早一點／照習慣／晚一點。
## 「照習慣」是離接點剩 aim 就按（跟正解同一個習慣），早按晚按是從那一格往前往後移。
## 走不通的不收；已經湊不到 need 條就不往下算。
func _side_routes(track: Array[Dictionary], swing_path: PackedVector2Array, release: int, target: Vector2, aim: float, press: int, window: int, need: int) -> Array[Dictionary]:
	var sides: Array[Dictionary] = []
	var slack := roundi(window * PRESS_WINDOW)
	var missing := 0
	for dr: int in [-window, window, 0]:
		var at: int = release + dr
		var base := press
		if dr != 0:
			var found := {}
			if at >= 0 and at < track.size():
				found = _try_route(track[at], swing_path, at + 1, target, aim, -1)
			if found.is_empty() or not _is_route_free(found.path, SIDE_REACH):
				# 這一刻放手連照習慣按都過不去，早按晚按也不用試了
				missing += 3
				if SIDE_COUNT - missing < need:
					return sides
				continue
			found.on_time = false
			sides.append(found)
			base = found.press
		for dp: int in [-slack, slack]:
			var found := _try_route(track[at], swing_path, at + 1, target, aim, maxi(base + dp, 0))
			if found.is_empty() or not _is_route_free(found.path, SIDE_REACH):
				missing += 1
				if SIDE_COUNT - missing < need:
					return sides
				continue
			found.on_time = dr == 0
			sides.append(found)
	return sides


## 上一段按得偏早或偏晚的人（state 是他剛黏住 _last 的樣子），這一段在同一個角度放手、同一個習慣按下會飛過哪裡。
## 過不去就回傳空的：那種人這一段本來就要自己調整，不替他留路。
func _carry_route(state: SwingPhysics, found: Dictionary) -> PackedVector2Array:
	var swing := _ref_copy(state)
	var track: Array[Dictionary] = []
	var path := PackedVector2Array([swing.get_position()])
	for trip in int(found["pass"]) + 1:
		_swing_until_pass_ends(swing, trip, track, path)
	for i in track.size():
		if track[i]["pass"] == found["pass"] and track[i].theta >= deg_to_rad(found.angle):
			var got := _try_route(track[i], path, i + 1, found.target, found.aim, -1, state.length)
			if got.is_empty() or not _is_route_free(got.path, SIDE_REACH):
				break
			return got.path
	return PackedVector2Array()


## 盪了 release 格後在 from 放手，走一次看看。press_at < 0 就照舌頭長度決定什麼時候按。
## tongue_left：放手時舌頭多長（要收完才能再吐），不給就用參考青蛙的
func _try_route(from: Dictionary, swing_path: PackedVector2Array, release: int, target: Vector2, aim: float, press_at: int, tongue_left := -1.0) -> Dictionary:
	# 超過前進速度上限時放手，速度會被截掉一段，手感不對，不當正解
	if from.vel.x > tuning.max_forward_speed:
		return {}
	_ref_pos = from.pos
	_ref_vel = from.vel
	var path := swing_path.slice(0, release + 1)
	var arrived := SwingPhysics.new()
	var press := _ref_catch(target, _ref_swing.length if tongue_left < 0.0 else tongue_left, aim, press_at, path, arrived)
	var caught := path.size() - 1
	if press < 0 or not _ref_swings_on(arrived, path):
		return {}
	return {"path": path, "release": release, "catch": caught, "press": press, "arrived": arrived, "target": target, "aim": aim}


## 參考青蛙放手後飛過去，離 target 剩 rope 或開始往下掉就按下（press_at 有給就照那一格按）。
## 回傳放手後第幾格按下，接不到回傳 -1
func _ref_catch(target: Vector2, tongue_left: float, rope: float, press_at: int, path: PackedVector2Array, arrived: SwingPhysics) -> int:
	var left := tongue_left
	for i in 180:
		_ref_fly()
		path.append(_ref_pos)
		if _ref_pos.y > _ref_floor():
			return -1
		# 舌頭收回來的那幾格還不能再吐
		if left > 0.0:
			left -= tuning.tongue_retraction_speed * REF_DT
			continue
		var now := _ref_pos.distance_to(target) <= rope or _ref_vel.y > 250.0 if press_at < 0 else i >= press_at
		if now and _ref_can_reach(target):
			return i if _ref_shoot(target, arrived, path) else -1
	return -1


## 跟 frog._fly() 一樣
func _ref_fly() -> void:
	_ref_vel.y += tuning.gravity * REF_DT
	_ref_vel -= _ref_vel * tuning.air_resistance * REF_DT
	_ref_vel.x = minf(_ref_vel.x, tuning.max_forward_speed)
	_ref_pos += _ref_vel * REF_DT


func _ref_can_reach(target: Vector2) -> bool:
	var d := target - _ref_pos
	var dist := d.length()
	if dist > minf(tuning.anchor_search_range, tuning.max_tongue_length) or dist < tuning.min_tongue_length:
		return false
	var up := rad_to_deg(atan2(-d.y, absf(d.x)))
	return up <= tuning.anchor_search_angle_up and up >= -tuning.anchor_search_angle_down


## 舌頭伸到 target 為止青蛙還在飛，跟 tongue_controller 一樣
func _ref_shoot(target: Vector2, arrived: SwingPhysics, path: PackedVector2Array) -> bool:
	var tongue := 0.0
	for i in 120:
		_ref_fly()
		path.append(_ref_pos)
		tongue += tuning.tongue_extension_speed * REF_DT
		var dist := _ref_pos.distance_to(target)
		if dist > tuning.max_tongue_length:
			return false
		if tongue >= dist:
			arrived.attach(target, _ref_pos, _ref_vel, tuning.attach_speed_keep)
			return true
	return false


## 黏住之後往前盪得夠高、不會掃到荊棘，這一步才算數（下一步才接得下去）。
## 舌頭常常鬆著飛過接點、到前面才繃緊；繃緊時已經太前面就沒得選，要等盪回來再一次，等的路也算在 path 裡。
func _ref_swings_on(arrived: SwingPhysics, path: PackedVector2Array) -> bool:
	var swing := _ref_copy(arrived)
	var usable := false
	# 這個迴圈一段要跑幾千格，舌頭繃緊時的算式直接寫在這裡（跟 SwingPhysics.step 一模一樣，一個字都不能差），
	# 不然每一格多兩次函式呼叫，生成一段會慢到畫面頓一下。鬆掉的時候才交回 SwingPhysics 算。
	var gravity: float = tuning.gravity
	var damping: float = tuning.swing_damping
	var pump: float = tuning.swing_pump_accel
	var top_speed: float = tuning.max_forward_speed
	var floor_y := _ref_floor()
	var late := deg_to_rad(REF_SWING_LATE)
	var high := deg_to_rad(REF_SWING_MIN)
	var anchor := swing.anchor
	var length := swing.length
	var theta := swing.theta
	var omega := swing.omega
	var taut := swing.taut
	for i in 480:
		var at: Vector2
		if taut:
			var alpha := -(gravity / length) * sin(theta) - damping * omega
			if pump > 0.0 and omega >= 0.0 and cos(theta) > 0.0 and absf(omega) * length < top_speed:
				alpha += pump / length
			omega += alpha * REF_DT
			theta += omega * REF_DT
			at = anchor + Vector2(sin(theta), cos(theta)) * length
			if length * omega * omega + gravity * cos(theta) < 0.0:
				swing.theta = theta
				swing.omega = omega
				swing._pos = at
				swing._vel = swing.tangent() * (omega * length)
				swing.taut = false
				taut = false
		else:
			swing.step(REF_DT, gravity, damping, pump, top_speed)
			at = swing.get_position()
			if swing.taut:
				taut = true
				theta = swing.theta
				omega = swing.omega
		if at.y > floor_y:
			return false
		path.append(at)
		if not taut or omega <= 0.0:
			usable = false
		elif theta <= late:
			usable = true
		elif usable and theta >= high:
			return true
	return false


func _ref_copy(from: SwingPhysics) -> SwingPhysics:
	var s := SwingPhysics.new()
	for key: StringName in [&"anchor", &"length", &"theta", &"omega", &"taut", &"_keep", &"_pos", &"_vel"]:
		s.set(key, from.get(key))
	return s


## 參考青蛙接不下去時的保底：當作牠好好地掛在這個接點後面
func _restart_ref(at: Vector2) -> void:
	_ref_swing.attach(at, at + Vector2(-150.0, 150.0), Vector2(450.0, 300.0), tuning.attach_speed_keep)
	_carry.clear()
	route_log.append(Vector3i(-1, -1, 0))


func _ref_floor() -> float:
	return tuning.ground_y - THORN_RISE - REF_REACH


## 路線離場上現有的障礙物夠不夠遠。reach 用 REF_REACH 時保證青蛙任何姿勢都過得去
func _is_route_free(path: PackedVector2Array, reach: float) -> bool:
	for o in obstacles:
		if o.position.x < path[0].x - 300.0:
			continue
		if o.kind == Obstacle.Kind.SAW:
			var need: float = minf(o.size + reach, Difficulty.LIMITS["saw_clearance_px"][0])
			if _comes_near(Vector2(o.position.x, o.get_meta("base_y")), path, need + o.bob_amp - ROUTE_SLACK):
				return false
		elif _spike_room(o.position.x, path, reach) < o.size - ROUTE_SLACK:
			return false
	return true


func _comes_near(p: Vector2, path: PackedVector2Array, need: float) -> bool:
	for q in path:
		if absf(q.x - p.x) < need and q.distance_squared_to(p) < need * need:
			return true
	return false


## 在 x 這個位置，地刺最高可以多高才不會掃到路線
func _spike_room(x: float, path: PackedVector2Array, reach: float) -> float:
	var room := INF
	for q in path:
		if absf(q.x - x) < Obstacle.SPIKE_WIDTH * 0.5 + reach:
			room = minf(room, tuning.ground_y - q.y - reach)
	return room


func _place(kind: int, pos: Vector2, size: float, bob := 0.0, where := "") -> void:
	var o: Node2D
	if _pool.is_empty():
		o = ObstacleScene.instantiate()
		add_child(o)
	else:
		o = _pool.pop_back()
	o.rotation = 0.0
	o.setup(kind, pos, size, bob)
	o.set_meta("where", where)
	o.set_meta("base_y", pos.y)
	obstacles.append(o)


func _retire(o: Node2D) -> void:
	o.retire()
	_pool.append(o)
