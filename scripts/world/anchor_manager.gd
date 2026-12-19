extends Node2D
## 管所有接點：生成、回收（物件池）、以及「現在點下去該抓哪一個」。

const AnchorScene := preload("res://scenes/anchors/AnchorPoint.tscn")

## 場上的接點，由左到右
var active: Array[Node2D] = []
var _pool: Array[Node2D] = []
var _next_index := 0


func spawn(pos: Vector2, kind: int) -> Node2D:
	var a: Node2D
	if _pool.is_empty():
		a = AnchorScene.instantiate()
		add_child(a)
	else:
		a = _pool.pop_back()
	a.setup(pos, kind)
	a.index = _next_index
	_next_index += 1
	active.append(a)
	return a


## 回收 x 小於 limit_x 的接點；keep 是青蛙正抓著的那一個，不收
func recycle_before(limit_x: float, keep: Node2D = null) -> void:
	var i := 0
	while i < active.size():
		var a := active[i]
		if a.position.x < limit_x and a != keep:
			_retire(a)
			active.remove_at(i)
		else:
			i += 1


func clear() -> void:
	for a in active:
		_retire(a)
	active.clear()
	_next_index = 0


func pooled_count() -> int:
	return _pool.size()


func _retire(a: Node2D) -> void:
	a.visible = false
	a.usable = false
	a.highlighted = false
	_pool.append(a)


func set_highlight(target: Node2D, reachable := true) -> void:
	for a in active:
		a.highlighted = (a == target)
	if target != null:
		target.reachable = reachable


## 下一個目標：編號比 after_index 大、而且還在青蛙前方的接點裡最前面的那一個。
## 一次只認這一個，不會跳過它去抓更遠的。可能還搆不到。
func find_next(from: Vector2, after_index: int, t: Resource) -> Node2D:
	for a in active:
		if a.usable and a.index > after_index and a.global_position.x - from.x >= t.anchor_min_forward:
			return a
	return null


## 舌頭現在搆不搆得到：距離與角度都要合格
func is_reachable(from: Vector2, a: Node2D, t: Resource) -> bool:
	var reach: float = minf(t.anchor_search_range, t.max_tongue_length)
	var d: Vector2 = a.global_position - from
	if d.x < t.anchor_min_forward:
		return false
	var dist := d.length()
	if dist > reach or dist < t.min_tongue_length:
		return false
	var angle_up := rad_to_deg(atan2(-d.y, d.x))
	return angle_up <= t.anchor_search_angle_up and angle_up >= -t.anchor_search_angle_down


## 幫每個合格的接點打分數，回傳最高分的；沒有合格的回傳 null。
## 合格：在前方、在舌頭搆得到的範圍、角度在允許範圍內、還能抓。
func find_best(from: Vector2, vel: Vector2, t: Resource) -> Node2D:
	var reach: float = minf(t.anchor_search_range, t.max_tongue_length)
	var best: Node2D = null
	var best_score := -INF
	var vel_dir := vel.normalized() if vel.length() > 1.0 else Vector2.ZERO
	for a in active:
		if not a.usable:
			continue
		var d: Vector2 = a.global_position - from
		if d.x < t.anchor_min_forward:
			continue
		var dist := d.length()
		if dist > reach or dist < t.min_tongue_length:
			continue
		var angle_up := rad_to_deg(atan2(-d.y, d.x))
		if angle_up > t.anchor_search_angle_up or angle_up < -t.anchor_search_angle_down:
			continue
		var s_dist: float = 1.0 - absf(dist - reach * t.preferred_distance_ratio) / reach
		var s_dir: float = cos(deg_to_rad(angle_up - t.preferred_angle))
		var s_vel: float = (vel_dir.dot(d / dist) + 1.0) * 0.5
		var score: float = t.score_weight_distance * s_dist + t.score_weight_direction * s_dir + t.score_weight_velocity * s_vel
		if score > best_score:
			best_score = score
			best = a
	return best
