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
	# 直線距離不准超過舌頭搆得到的範圍
	var max_reach: float = tuning.max_tongue_length * tuning.reach_limit_ratio
	var dy := y - _last.y
	if gap * gap + dy * dy > max_reach * max_reach:
		gap = sqrt(maxf(max_reach * max_reach - dy * dy, 100.0 * 100.0))
	var next := Vector2(_last.x + gap, y)
	anchors.spawn(next, _rng.randi_range(0, 2))
	_spawned += 1
	if obstacles_enabled and _last.x - _start_x > tuning.obstacle_start_distance:
		_spawn_obstacles(_last, next, d)
	_last = next


## 障礙物不是亂放的：先估青蛙抓住 a 之後會怎麼飛，再把東西放在「放手時機不對」會經過的地方。
## - 地刺：a 和 b 中間的地面，舌頭抓太長、盪太低會掃到
## - 上方鋸齒：太晚放手會衝到的最高點
## - 下方鋸齒：太早放手會掉到的地方
## 放得剛好的那條路線永遠留著空隙。
func _spawn_obstacles(a: Vector2, b: Vector2, d: float) -> void:
	var clear := lerpf(tuning.saw_clearance_easy, tuning.saw_clearance_hard, d)
	var bob := lerpf(0.0, tuning.saw_bob_hard, clampf(d * 2.0 - 1.0, 0.0, 1.0))
	var placed := 0
	var max_per_gap := 2 if d < 0.6 else 3
	var has_spike := false

	if _rng.randf() < lerpf(tuning.saw_top_chance_easy, tuning.saw_top_chance_hard, d):
		var late := lerpf(tuning.ref_late_angle_easy, tuning.ref_late_angle_hard, d)
		var t_apex: float = tuning.ref_release_speed * sin(deg_to_rad(late)) / tuning.gravity
		var p := _flight_point(a, late, t_apex)
		p.y = minf(p.y, _ideal_y(a, p.x) - clear)
		p = _keep_off_anchor(p, a, -1.0)
		p = _keep_off_anchor(p, b, -1.0)
		# 太高會跑出畫面，看不到的不放
		if p.y >= tuning.saw_radius + 10.0:
			_place(Obstacle.Kind.SAW, p, tuning.saw_radius, bob)
			placed += 1

	if _rng.randf() < lerpf(tuning.spike_chance_easy, tuning.spike_chance_hard, d):
		var h := lerpf(tuning.spike_height_easy, tuning.spike_height_hard, d) + _rng.randf_range(-20.0, 20.0)
		_place(Obstacle.Kind.SPIKE, Vector2((a.x + b.x) * 0.5 + _rng.randf_range(-40.0, 40.0), tuning.ground_y), h)
		placed += 1
		has_spike = true

	# 同一段不同時放地刺和下方鋸齒，免得下面整個封死
	if not has_spike and placed < max_per_gap and _rng.randf() < lerpf(tuning.saw_low_chance_easy, tuning.saw_low_chance_hard, d):
		var early := lerpf(tuning.ref_early_angle_easy, tuning.ref_early_angle_hard, d)
		var p := _flight_point(a, early, 0.42)
		p.y = maxf(p.y, _ideal_y(a, p.x) + clear)
		p = _keep_off_anchor(p, b, 1.0)
		if p.y <= tuning.ground_y - tuning.saw_radius - 40.0:
			_place(Obstacle.Kind.SAW, p, tuning.saw_radius, bob)


## 抓住 a、在 angle_deg 放手後過 time 秒，青蛙大概在哪
func _flight_point(a: Vector2, angle_deg: float, time: float) -> Vector2:
	var th := deg_to_rad(angle_deg)
	var v: float = tuning.ref_release_speed
	var rope: float = tuning.ref_rope_length
	var release: Vector2 = a + Vector2(sin(th), cos(th)) * rope
	return release + Vector2(v * cos(th) * time, -v * sin(th) * time + 0.5 * tuning.gravity * time * time)


## 放得剛好的那條路線，在某個 x 的高度（放手前是圓弧，放手後是拋物線）
func _ideal_y(a: Vector2, x: float) -> float:
	var th := deg_to_rad(tuning.ref_release_angle)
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


func _place(kind: int, pos: Vector2, size: float, bob := 0.0) -> void:
	var o: Node2D
	if _pool.is_empty():
		o = ObstacleScene.instantiate()
		add_child(o)
	else:
		o = _pool.pop_back()
	o.rotation = 0.0
	o.setup(kind, pos, size, bob)
	obstacles.append(o)


func _retire(o: Node2D) -> void:
	o.retire()
	_pool.append(o)
