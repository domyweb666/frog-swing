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
	_last = Vector2(start.x + 290.0, tuning.anchor_y_min + 90.0)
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


func _spawn_obstacles(a: Vector2, b: Vector2, d: float) -> void:
	var mid_x := (a.x + b.x) * 0.5
	var placed_low := false
	if _rng.randf() < lerpf(tuning.spike_chance_easy, tuning.spike_chance_hard, d):
		var h := lerpf(tuning.spike_height_easy, tuning.spike_height_hard, d) + _rng.randf_range(-20.0, 20.0)
		_place(Obstacle.Kind.SPIKE, Vector2(mid_x + _rng.randf_range(-40.0, 40.0), tuning.ground_y), h)
		placed_low = true
	if _rng.randf() < lerpf(0.0, tuning.saw_chance_hard, d):
		var bob := lerpf(0.0, tuning.saw_bob_hard, clampf(d * 2.0 - 1.0, 0.0, 1.0))
		var low_y := maxf(a.y, b.y) + _rng.randf_range(250.0, 320.0)
		var high_y := minf(a.y, b.y) - _rng.randf_range(210.0, 270.0)
		# 下方已經有地刺就放高處，不然放低處；不把上下同時封死
		var y := high_y if (placed_low or _rng.randf() < 0.25 * d) else low_y
		_place(Obstacle.Kind.SAW, Vector2(mid_x, y), tuning.saw_radius, bob)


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
