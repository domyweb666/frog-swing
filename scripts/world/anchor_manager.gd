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


## 下一個目標：編號比 after_index 大的接點裡最前面的那一個，一次只認這一個。
## 青蛙飛過頭了也還是它，只要舌頭往回還搆得到；真的落後到搆不到了才換下一個。
func find_next(from: Vector2, after_index: int, t: Resource) -> Node2D:
	var reach: float = minf(t.anchor_search_range, t.max_tongue_length)
	for a in active:
		if a.usable and a.index > after_index and a.global_position.x - from.x >= -reach:
			return a
	return null


## 舌頭現在搆不搆得到：距離與角度都要合格。接點在前面或後面都可以。
func is_reachable(from: Vector2, a: Node2D, t: Resource) -> bool:
	var reach: float = minf(t.anchor_search_range, t.max_tongue_length)
	var d: Vector2 = a.global_position - from
	var dist := d.length()
	if dist > reach or dist < t.min_tongue_length:
		return false
	var angle_up := rad_to_deg(atan2(-d.y, absf(d.x)))
	return angle_up <= t.anchor_search_angle_up and angle_up >= -t.anchor_search_angle_down
