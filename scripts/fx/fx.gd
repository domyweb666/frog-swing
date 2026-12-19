extends Node2D
## 畫面特效：硬邊小方塊、死亡白閃、鏡頭震動。只管畫面，不碰物理與判定。
## 方塊放在固定大小的陣列裡輪流用，滿了就蓋掉最舊的。

## 一顆像素的大小
const PX := 3.0
const MAX_BITS := 72

const FLASH_TIME := 0.08
const SHAKE_TIME := 0.22
## 震動最大幅度（像素顆數）
const SHAKE_PX := 3.0
## 快到這個速度才有拖尾（機器人試玩時大約一成的時間會超過），每隔多久掉一顆
const TRAIL_SPEED := 850.0
const TRAIL_INTERVAL := 0.05

const WHITE := Color("ffffff")
const STICK_COLORS: Array[Color] = [Color("ffd93b"), Color("ffffff"), Color("c8f08c")]
const PUFF_COLORS: Array[Color] = [Color("ffffff"), Color("e4ecdc")]
const DUST_COLORS: Array[Color] = [Color("e8d4a0"), Color("c8a870"), Color("a08050")]
const DEATH_COLORS: Array[Color] = [Color("5cc754"), Color("338c38"), Color("ccf299"), Color("ffffff"), Color("543847")]

## 由 Main 塞進來
var frog: Node2D = null
var camera: Camera2D = null

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _color := PackedColorArray()
## 一開始的大小（像素顆數），越接近消失越小
var _cells := PackedInt32Array()
var _gravity := PackedFloat32Array()
var _life := PackedFloat32Array()
var _life_max := PackedFloat32Array()
var _next := 0
## 還有沒有方塊在場上（沒有就不用重畫）
var _busy := false

var _flash_left := 0.0
var _shake_left := 0.0
var _trail_wait := 0.0
var _flash := ColorRect.new()


func _ready() -> void:
	_pos.resize(MAX_BITS)
	_vel.resize(MAX_BITS)
	_color.resize(MAX_BITS)
	_cells.resize(MAX_BITS)
	_gravity.resize(MAX_BITS)
	_life.resize(MAX_BITS)
	_life_max.resize(MAX_BITS)
	# 白閃要蓋過介面，所以放在自己的最上層
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_flash.color = WHITE
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	layer.add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 重來時清乾淨
func clear() -> void:
	_life.fill(0.0)
	_next = 0
	_busy = false
	_flash_left = 0.0
	_flash.visible = false
	_shake_left = 0.0
	_trail_wait = 0.0
	camera.offset = Vector2.ZERO
	queue_redraw()


## 黏住：接點噴幾顆
func stick(at: Vector2) -> void:
	for i in 7:
		var dir := Vector2.from_angle(TAU * (i + randf_range(-0.3, 0.3)) / 7.0)
		_spawn(at + dir * 12.0, dir * randf_range(170.0, 280.0), STICK_COLORS[i % 3], randi_range(3, 4), randf_range(0.3, 0.45), 500.0)


## 放開：青蛙後面留幾顆煙塵
func release_puff(at: Vector2, velocity: Vector2) -> void:
	var back := -velocity.normalized()
	for i in randi_range(3, 5):
		var side := back.orthogonal() * randf_range(-12.0, 12.0)
		_spawn(at + back * (22.0 + i * 9.0) + side, back * randf_range(20.0, 70.0), PUFF_COLORS[i % 2], randi_range(3, 5), randf_range(0.3, 0.45), -60.0)


## 起跳：腳下往兩邊揚起塵土
func jump_dust(feet: Vector2) -> void:
	for i in 10:
		var side := -1.0 if i % 2 == 0 else 1.0
		var from := feet + Vector2(side * randf_range(18.0, 40.0), -6.0)
		_spawn(from, Vector2(side * randf_range(50.0, 190.0), randf_range(-150.0, -40.0)), DUST_COLORS[i % 3], randi_range(3, 5), randf_range(0.3, 0.5), 420.0)


## 死亡：一圈碎塊、白閃、鏡頭震一下
func death(at: Vector2) -> void:
	for i in 16:
		var dir := Vector2.from_angle(TAU * i / 16.0)
		_spawn(at + dir * 18.0, dir * randf_range(280.0, 420.0), DEATH_COLORS[i % DEATH_COLORS.size()], randi_range(3, 5), randf_range(0.45, 0.65), 700.0)
	_flash_left = FLASH_TIME
	_flash.visible = true
	_shake_left = SHAKE_TIME


func _spawn(at: Vector2, velocity: Vector2, color: Color, cells: int, life: float, gravity: float) -> void:
	_pos[_next] = at
	_vel[_next] = velocity
	_color[_next] = color
	_cells[_next] = cells
	_gravity[_next] = gravity
	_life[_next] = life
	_life_max[_next] = life
	_next = (_next + 1) % MAX_BITS
	_busy = true


func _process(dt: float) -> void:
	_step_trail(dt)
	_step_flash_and_shake(dt)
	if not _busy:
		return
	_busy = false
	for i in MAX_BITS:
		if _life[i] <= 0.0:
			continue
		_life[i] -= dt
		_vel[i].y += _gravity[i] * dt
		_pos[i] += _vel[i] * dt
		_busy = true
	queue_redraw()


func _step_trail(dt: float) -> void:
	if frog == null or not frog.is_alive() or frog.velocity.length() < TRAIL_SPEED:
		return
	_trail_wait -= dt
	if _trail_wait > 0.0:
		return
	_trail_wait = TRAIL_INTERVAL
	var back: Vector2 = -frog.velocity.normalized()
	var side := back.orthogonal() * randf_range(-18.0, 18.0)
	_spawn(frog.global_position + back * 30.0 + side, Vector2.ZERO, WHITE, randi_range(1, 2), 0.25, 0.0)


func _step_flash_and_shake(dt: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= dt
		_flash.visible = _flash_left > 0.0
	if _shake_left > 0.0:
		_shake_left -= dt
		if _shake_left <= 0.0:
			camera.offset = Vector2.ZERO
		else:
			# 越晃越小，每次都移整顆像素
			var amp := SHAKE_PX * _shake_left / SHAKE_TIME
			camera.offset = Vector2(randf_range(-amp, amp), randf_range(-amp, amp)).round() * PX


func _draw() -> void:
	for i in MAX_BITS:
		if _life[i] <= 0.0:
			continue
		# 前半段維持原大小，後半段一顆一顆縮小到不見
		var left := minf(2.0 * _life[i] / _life_max[i], 1.0)
		var side := ceilf(_cells[i] * left) * PX
		var corner := (_pos[i] - Vector2(side, side) * 0.5).snapped(Vector2(PX, PX))
		draw_rect(Rect2(corner, Vector2(side, side)), _color[i])
