extends Node2D
## 無限關卡：照青蛙的位置往前補接點與障礙物，後面的回收。
## 不是純亂數：每個新接點都保證離上一個在舌頭搆得到的距離內。

const ObstacleScene := preload("res://scenes/obstacles/Spike.tscn")
const Obstacle := preload("res://scripts/world/obstacle.gd")

## 0 = 每局不同；填別的數字就每局都一樣（測試用）
@export var seed_value := 0
@export var obstacles_enabled := true

var tuning: Resource
var anchors: Node = null
## 場上的障礙物
var obstacles: Array[Node2D] = []

var _pool: Array[Node2D] = []
var _rng := RandomNumberGenerator.new()
var _start_x := 0.0
var _last := Vector2.ZERO
var _spawned := 0


func reset(start: Vector2) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	for o in obstacles:
		_retire(o)
	obstacles.clear()
	anchors.clear()
	_start_x = start.x
	_spawned = 0
	# 第一個接點位置固定，起跳後一定抓得到
	_last = Vector2(start.x + 290.0, tuning.anchor_y_min + 60.0)
	anchors.spawn(_last, 0)
	_spawned = 1


func difficulty_at(x: float) -> float:
	return clampf((x - _start_x) / tuning.difficulty_ramp_distance, 0.0, 1.0)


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
	var d := difficulty_at(_last.x)
	var gap := _rng.randf_range(
		lerpf(tuning.gap_min_easy, tuning.gap_min_hard, d),
		lerpf(tuning.gap_max_easy, tuning.gap_max_hard, d))
	var step := lerpf(tuning.height_step_easy, tuning.height_step_hard, d)
	# 高度一定要和上一個差一截；撞到上下限就改往另一邊
	var dy_pick := _rng.randf_range(minf(tuning.height_step_min, step), step)
	if _rng.randf() < 0.5:
		dy_pick = -dy_pick
	if _last.y + dy_pick < tuning.anchor_y_min or _last.y + dy_pick > tuning.anchor_y_max:
		dy_pick = -dy_pick
	var y := clampf(_last.y + dy_pick, tuning.anchor_y_min, tuning.anchor_y_max)
	var next := Vector2(_last.x + gap, y)
	anchors.spawn(next, _rng.randi_range(0, 2))
	_spawned += 1
	if obstacles_enabled and _last.x - _start_x > tuning.obstacle_start_distance:
		_spawn_obstacles(_last, next, d)
	_last = next


## 障礙物不是亂放的。青蛙從 a 到 b 的路線是：掛在 a 下面盪 → 放開 → 飛一段 → 點一下黏住 b。
## 飛多高由兩件事決定：
## 1. 黏 a 時舌頭多長：短 → 放開的位置高 → 飛得高；長 → 飛得低。
## 2. 什麼時候放開（只有兩段式玩家能決定）：太晚 → 往上衝很高；太早 → 又平又低。
## - 上方鋸齒：放在「舌頭太短」或「太晚放開」那條路線的最高點
## - 下方鋸齒：放在「舌頭太長」或「太早放開」那條路線上
## - 地刺：放在 b 的正下方，黏 b 的時候舌頭太長會掃到
## 舌頭長度剛好、放開也剛好的那條路線永遠留著空隙。
func _spawn_obstacles(a: Vector2, b: Vector2, d: float) -> void:
	var clear := lerpf(tuning.saw_clearance_easy, tuning.saw_clearance_hard, d)
	var bob := lerpf(0.0, tuning.saw_bob_hard, clampf(d * 2.0 - 1.0, 0.0, 1.0))
	var ideal := _ideal_angle()
	var ref_rope: float = tuning.ref_rope_length
	var has_low := false

	if _rng.randf() < lerpf(tuning.saw_top_chance_easy, tuning.saw_top_chance_hard, d):
		var p: Vector2
		if _player_releases() and _rng.randf() < 0.5:
			var late := lerpf(tuning.ref_late_angle_easy, tuning.ref_late_angle_hard, d)
			p = _flight_point(a, ref_rope, late, _apex_time(late))
		else:
			var rope := lerpf(tuning.ref_short_rope_easy, tuning.ref_short_rope_hard, d)
			p = _flight_point(a, rope, ideal, _apex_time(ideal))
		p.y = minf(p.y, _ideal_y(a, p.x) - clear)
		p = _keep_off_anchor(p, a, -1.0)
		p = _keep_off_anchor(p, b, -1.0)
		# 太高會跑出畫面，看不到的不放
		if p.y >= tuning.saw_radius + 10.0:
			_place(Obstacle.Kind.SAW, p, tuning.saw_radius, bob, "top")

	if _rng.randf() < lerpf(tuning.saw_low_chance_easy, tuning.saw_low_chance_hard, d):
		var p: Vector2
		if _player_releases() and _rng.randf() < 0.5:
			var early := lerpf(tuning.ref_early_angle_easy, tuning.ref_early_angle_hard, d)
			p = _flight_point(a, ref_rope, early, 0.42)
		else:
			var rope := lerpf(tuning.ref_long_rope_easy, tuning.ref_long_rope_hard, d)
			p = _flight_point(a, rope, ideal, _apex_time(ideal))
		p.y = maxf(p.y, _ideal_y(a, p.x) + clear)
		p = _keep_off_anchor(p, b, 1.0)
		if p.y <= tuning.ground_y - tuning.saw_radius - 40.0 and p.x < b.x - 60.0:
			_place(Obstacle.Kind.SAW, p, tuning.saw_radius, bob, "low")
			has_low = true

	# 同一段不同時放下方鋸齒和地刺，免得下面整個封死
	if not has_low and _rng.randf() < lerpf(tuning.spike_chance_easy, tuning.spike_chance_hard, d):
		var limit := lerpf(tuning.spike_rope_limit_easy, tuning.spike_rope_limit_hard, d)
		var h: float = tuning.ground_y - (b.y + limit) + _rng.randf_range(-15.0, 15.0)
		if h >= 50.0:
			_place(Obstacle.Kind.SPIKE, Vector2(b.x + _rng.randf_range(-30.0, 30.0), tuning.ground_y), h)


## 放開的時機是不是玩家自己決定（按住式、兩段式）
func _player_releases() -> bool:
	return tuning.hold_mode or tuning.two_tap


## 放開得剛好的角度：兩段式是玩家自己放（用參考值），一段式是舌頭固定角度自己放
func _ideal_angle() -> float:
	return tuning.ref_ideal_angle if _player_releases() else tuning.auto_release_angle


## 在 angle_deg 放開後，飛到最高點要幾秒
func _apex_time(angle_deg: float) -> float:
	return tuning.ref_release_speed * sin(deg_to_rad(angle_deg)) / tuning.gravity


## 黏住 a、舌頭長度 rope，在 angle_deg 放開後過 time 秒，青蛙大概在哪
func _flight_point(a: Vector2, rope: float, angle_deg: float, time: float) -> Vector2:
	var th := deg_to_rad(angle_deg)
	var v: float = tuning.ref_release_speed
	var release: Vector2 = a + Vector2(sin(th), cos(th)) * rope
	return release + Vector2(v * cos(th) * time, -v * sin(th) * time + 0.5 * tuning.gravity * time * time)


## 剛好的那條路線，在某個 x 的高度（放開前是圓弧，放開後是拋物線）
func _ideal_y(a: Vector2, x: float) -> float:
	var th := deg_to_rad(_ideal_angle())
	var rope: float = tuning.ref_rope_length
	var v: float = tuning.ref_release_speed
	var release: Vector2 = a + Vector2(sin(th), cos(th)) * rope
	if x <= release.x:
		var dx := clampf(x - a.x, -rope, rope)
		return a.y + sqrt(rope * rope - dx * dx)
	var time := (x - release.x) / (v * cos(th))
	return release.y - v * sin(th) * time + 0.5 * tuning.gravity * time * time


## 太靠近接點就往上（dir = -1）或往下（dir = 1）推開
func _keep_off_anchor(p: Vector2, anchor: Vector2, dir: float) -> Vector2:
	var need: float = tuning.saw_anchor_distance
	var dx := absf(p.x - anchor.x)
	if dx >= need:
		return p
	var dy := sqrt(need * need - dx * dx)
	if dir < 0.0:
		p.y = minf(p.y, anchor.y - dy)
	else:
		p.y = maxf(p.y, anchor.y + dy)
	return p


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
	obstacles.append(o)


func _retire(o: Node2D) -> void:
	o.retire()
	_pool.append(o)
