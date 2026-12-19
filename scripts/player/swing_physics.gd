extends RefCounted
## 擺錘物理：繩長固定。繩子繃緊時用角度和角速度算；鬆掉時（青蛙比繩長還靠近支點）照一般拋物線飛。
## theta 是繩子和「正下方」的夾角，往前（右）為正；omega 是角速度。
## 繃緊時 位置 = 支點 + 繩長 × (sin θ, cos θ)

var anchor := Vector2.ZERO
var length := 100.0
var theta := 0.0
var omega := 0.0
## 繩子現在是不是繃緊的
var taut := true

var _keep := 0.0
var _pos := Vector2.ZERO
var _vel := Vector2.ZERO


## 抓住的瞬間：繩長 = 當下的距離。
## 正在遠離支點 → 繩子立刻繃緊開始擺；正在靠近支點 → 繩子是鬆的，先照原本的速度飛，飛到繩長才繃緊。
## keep = 0 時繃緊只留切線方向的速度（純物理），keep = 1 時整個速度都轉成切線方向。
func attach(anchor_pos: Vector2, pos: Vector2, vel: Vector2, keep: float) -> void:
	anchor = anchor_pos
	_keep = clampf(keep, 0.0, 1.0)
	_pos = pos
	_vel = vel
	var d := pos - anchor
	length = maxf(d.length(), 1.0)
	if vel.dot(d) < 0.0:
		taut = false
	else:
		_tighten()


func _tighten() -> void:
	var d := _pos - anchor
	theta = atan2(d.x, d.y)
	var vt := _vel.dot(tangent())
	var speed := lerpf(absf(vt), _vel.length(), _keep)
	omega = (1.0 if vt >= 0.0 else -1.0) * speed / length
	taut = true


func step(dt: float, gravity: float, damping: float, pump: float, max_speed: float) -> void:
	if not taut:
		_vel.y += gravity * dt
		_pos += _vel * dt
		var d := _pos - anchor
		if d.length() > length and _vel.dot(d) > 0.0:
			_tighten()
		return
	var alpha := -(gravity / length) * sin(theta) - damping * omega
	# 往前盪、而且在下半圈時，青蛙自己出一點力
	if pump > 0.0 and omega >= 0.0 and cos(theta) > 0.0 and absf(omega) * length < max_speed:
		alpha += pump / length
	omega += alpha * dt
	theta += omega * dt
	# 盪過頭、速度又不夠時繩子會鬆掉（張力變負），改成自由落下
	if length * omega * omega + gravity * cos(theta) < 0.0:
		_pos = get_position()
		_vel = get_velocity()
		taut = false


func tangent() -> Vector2:
	return Vector2(cos(theta), -sin(theta))


func get_position() -> Vector2:
	if not taut:
		return _pos
	return anchor + Vector2(sin(theta), cos(theta)) * length


func get_velocity() -> Vector2:
	if not taut:
		return _vel
	return tangent() * (omega * length)


## 動能加位能（每單位質量），測試用
func energy(gravity: float) -> float:
	var v := get_velocity()
	var p := get_position() - anchor
	return 0.5 * v.length_squared() - gravity * p.y
