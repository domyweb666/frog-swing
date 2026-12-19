extends Node2D
## 舌頭：管伸出、黏住、收回的長度與尖端位置，也負責畫出來。
## 不碰青蛙的物理，青蛙每個物理格呼叫 step() 問結果。

enum Mode { IDLE, EXTENDING, STUCK, RETRACTING }
enum Result { NONE, REACHED, MISSED, RETRACTED }

const COLOR := Color(1.0, 0.45, 0.62)
const COLOR_DARK := Color(0.85, 0.28, 0.45)

var mode: int = Mode.IDLE
var length := 0.0
## 舌尖的世界座標
var tip := Vector2.ZERO

## 0 = 剛黏住，1 = 快要自己放開了（越接近 1 舌頭越細越白）
var strain := 0.0

var _target: Node2D = null
var _dir := Vector2.RIGHT
var _limit := 0.0
var _wobble := 0.0


func reset() -> void:
	mode = Mode.IDLE
	length = 0.0
	strain = 0.0
	_target = null
	queue_redraw()


func shoot_at(target: Node2D, max_length: float) -> void:
	mode = Mode.EXTENDING
	length = 0.0
	_target = target
	_limit = max_length


func shoot_miss(dir: Vector2, reach: float) -> void:
	mode = Mode.EXTENDING
	length = 0.0
	_target = null
	_dir = dir.normalized()
	_limit = reach


func stick(point: Vector2, mouth: Vector2) -> void:
	mode = Mode.STUCK
	tip = point
	length = mouth.distance_to(point)


func start_retract(mouth: Vector2) -> void:
	if mode == Mode.IDLE:
		return
	var d := tip - mouth
	length = d.length()
	if length > 0.001:
		_dir = d / length
	mode = Mode.RETRACTING
	_target = null
	_wobble = 1.0
	strain = 0.0


func step(dt: float, mouth: Vector2, extend_speed: float, retract_speed: float) -> int:
	var result: int = Result.NONE
	match mode:
		Mode.EXTENDING:
			length += extend_speed * dt
			if _target != null:
				var d := _target.global_position - mouth
				var dist := d.length()
				if dist > 0.001:
					_dir = d / dist
				if dist > _limit:
					# 伸到一半接點已經太遠，當作沒抓到
					length = minf(length, _limit)
					result = Result.MISSED
				elif length >= dist:
					length = dist
					result = Result.REACHED
			elif length >= _limit:
				length = _limit
				result = Result.MISSED
			tip = mouth + _dir * length
		Mode.STUCK:
			length = mouth.distance_to(tip)
		Mode.RETRACTING:
			length -= retract_speed * dt
			_wobble = maxf(_wobble - dt * 6.0, 0.0)
			if length <= 0.0:
				length = 0.0
				mode = Mode.IDLE
				result = Result.RETRACTED
			tip = mouth + _dir * length
	queue_redraw()
	return result


func _draw() -> void:
	if mode == Mode.IDLE or length < 2.0:
		return
	var end := to_local(tip)
	var points := PackedVector2Array()
	var normal := end.normalized().orthogonal()
	var steps := 12
	for i in steps + 1:
		var t := float(i) / steps
		var p := end * t
		if mode == Mode.RETRACTING:
			# 收回時甩一下
			p += normal * sin(t * TAU * 1.5 + _wobble * 9.0) * 10.0 * _wobble * sin(t * PI)
		points.append(p)
	var thin := 1.0
	var color := COLOR
	if mode == Mode.STUCK:
		thin = 1.0 - 0.55 * strain
		color = COLOR.lerp(Color.WHITE, strain * strain * 0.8)
	draw_polyline(points, COLOR_DARK, 11.0 * thin, true)
	draw_polyline(points, color, 7.0 * thin, true)
	draw_circle(end, 8.0, COLOR_DARK)
	draw_circle(end, 5.5, COLOR)
