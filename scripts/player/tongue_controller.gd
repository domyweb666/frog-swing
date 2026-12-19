extends Node2D
## 舌頭：管伸出、黏住、收回的長度與尖端位置，也負責畫出來。
## 不碰青蛙的物理，青蛙每個物理格呼叫 step() 問結果。

enum Mode { IDLE, EXTENDING, STUCK, RETRACTING }
enum Result { NONE, REACHED, MISSED, RETRACTED }

const PX := 3.0
const COLOR := Color("f7668f")
const COLOR_LIGHT := Color("ffa3bd")
const COLOR_OUTLINE := Color("543847")

var mode: int = Mode.IDLE
var length := 0.0
## 舌尖的世界座標
var tip := Vector2.ZERO

## 嘴巴在青蛙身上的位置，只影響畫面，長度還是從青蛙中心算
var mouth_offset := Vector2.ZERO

var _target: Node2D = null
var _dir := Vector2.RIGHT
var _limit := 0.0
var _wobble := 0.0


func reset() -> void:
	mode = Mode.IDLE
	length = 0.0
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
	# 從嘴巴畫到舌尖，一塊一塊的方格，跟其他像素圖同樣粗細
	var start := mouth_offset
	var end := to_local(tip)
	var span := end - start
	var count := int(maxf(absf(span.x), absf(span.y)) / PX)
	if count < 1:
		return
	var normal := span.normalized().orthogonal()
	var cells := PackedVector2Array()
	for i in count + 1:
		var t := float(i) / count
		var p := start + span * t
		if mode == Mode.RETRACTING:
			# 收回時甩一下
			p += normal * sin(t * TAU * 1.5 + _wobble * 9.0) * 12.0 * _wobble * sin(t * PI)
		cells.append((p / PX).round() * PX)
	_blocks(cells, 5.0, COLOR_OUTLINE)
	_tip((end / PX).round() * PX, 7.0, COLOR_OUTLINE)
	_blocks(cells, 3.0, COLOR)
	_tip((end / PX).round() * PX, 5.0, COLOR)
	_blocks(cells, 1.0, COLOR_LIGHT)


func _blocks(cells: PackedVector2Array, width: float, color: Color) -> void:
	var s := width * PX
	for c in cells:
		draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), color)


## 舌尖比較肥，四個角削掉
func _tip(c: Vector2, width: float, color: Color) -> void:
	var s := width * PX
	var thin := s - 2.0 * PX
	draw_rect(Rect2(c - Vector2(s, thin) * 0.5, Vector2(s, thin)), color)
	draw_rect(Rect2(c - Vector2(thin, s) * 0.5, Vector2(thin, s)), color)
