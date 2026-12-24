extends Node2D
## 青蛙：狀態機＋自己算的物理（不靠引擎的剛體，手感才調得準）。
## 操作是「按住式」：
## - 按住（press）→ 朝「下一個」接點吐舌黏住，按著就一直黏著盪。還搆不到就等進範圍再吐。
## - 放手（lift）→ 舌頭放開，青蛙帶著當下的速度飛出去。還沒黏到就放手，這次取消。

signal grabbed(anchor: Node2D)
signal released(velocity: Vector2)
signal missed
## 放手後那次翻身轉完了，轉了幾圈
signal tumbled(laps: int)

enum PlayerState { READY, FLYING, SHOOTING_TONGUE, SWINGING, RETRACTING, DEAD }

const SwingPhysics := preload("res://scripts/player/swing_physics.gd")
const Tongue := preload("res://scripts/player/tongue_controller.gd")

const Sheet := preload("res://scripts/player/frog_sheet.gd")
const Art := preload("res://assets/art/frog.png")
const PixelMask := preload("res://scripts/world/pixel_mask.gd")
const PX := 3.0
## 輪廓離中心最遠多少，碰撞粗篩用
const REACH := Sheet.CELL * PX * 0.75
## 剩不到一格圖的角度，看起來就是轉完了
const LAP_DONE := TAU / Sheet.TURNS

@export var tuning: Resource

## 由 Main 塞進來，用來找接點
var anchor_manager: Node = null

var state: int = PlayerState.READY
var velocity := Vector2.ZERO
var swing := SwingPhysics.new()
var current_anchor: Node2D = null
## 成功抓住幾次
var grab_count := 0
## 按著、正在等「下一個接點進到範圍就吐舌」
var auto_grab_pending := false

## 按住式：手指現在是不是按著
var holding := false
## 最後黏過的接點編號；下一個目標一定是編號比它大的
var last_index := -1
## 起跳後第一次自動吐舌要等快到最高點
var _wait_apex := false

var _body_rot := 0.0
var _spin := 0.0
var _squash := 0.0
## 繞身體軸轉到哪、還剩多少圈沒轉完、前空翻還剩多少
var _turn := 0.0
var _turn_left := 0.0
var _flip_left := 0.0
## 這次放手要轉幾圈，還沒轉完才大於零
var _laps := 0
## 腿往後拖（負）或往前甩（正）
var _leg := 0.0
var _time := 0.0
var _cell := Vector2i.ZERO

@onready var tongue: Node2D = $Tongue


func reset(pos: Vector2) -> void:
	position = pos
	velocity = Vector2.ZERO
	state = PlayerState.READY
	current_anchor = null
	grab_count = 0
	auto_grab_pending = false
	holding = false
	last_index = -1
	_wait_apex = false
	_body_rot = 0.0
	_spin = 0.0
	_squash = 0.0
	_turn = deg_to_rad(tuning.turn_rest_angle)
	_turn_left = 0.0
	_flip_left = 0.0
	_laps = 0
	_leg = 0.0
	_pick_cell()
	tongue.reset()
	queue_redraw()


## 從起始平台起跳
func launch() -> void:
	if state != PlayerState.READY:
		return
	velocity = Vector2(tuning.initial_forward_speed, -tuning.initial_jump_speed)
	state = PlayerState.FLYING
	_squash = 1.0
	auto_grab_pending = true
	_wait_apex = true
	holding = true


## 手指按下。回傳有沒有被接受。
func press() -> bool:
	if state == PlayerState.DEAD or state == PlayerState.READY:
		return false
	holding = true
	if state == PlayerState.FLYING or state == PlayerState.RETRACTING:
		# 收舌中按下也算，舌頭一收完就吐
		auto_grab_pending = true
		_wait_apex = false
		return true
	return false


## 手指放開。掛著就放開舌頭；舌頭還在伸就收回來；還在等就取消。
func lift() -> void:
	holding = false
	auto_grab_pending = false
	match state:
		PlayerState.SWINGING:
			_release()
		PlayerState.SHOOTING_TONGUE:
			tongue.start_retract(global_position)
			current_anchor = null
			state = PlayerState.RETRACTING


## 接下來要黏的接點（可能還搆不到），給畫面圈起來用
func next_target() -> Node2D:
	if anchor_manager == null:
		return null
	return anchor_manager.find_next(global_position, last_index, tuning)


## 現在吐舌搆不搆得到這個接點
func can_reach(anchor: Node2D) -> bool:
	return anchor != null and anchor_manager.is_reachable(global_position, anchor, tuning)


func _try_auto_grab() -> void:
	if _wait_apex and velocity.y < -tuning.auto_first_grab_rise_speed:
		return
	var target: Node2D = anchor_manager.find_next(global_position, last_index, tuning)
	if not can_reach(target):
		return
	auto_grab_pending = false
	tongue.shoot_at(target, tuning.max_tongue_length)
	current_anchor = target
	state = PlayerState.SHOOTING_TONGUE


func die(knock := true) -> void:
	if state == PlayerState.DEAD:
		return
	tongue.start_retract(global_position)
	state = PlayerState.DEAD
	current_anchor = null
	auto_grab_pending = false
	# 沒翻完就死掉不算
	_laps = 0
	if knock:
		velocity = Vector2(-120.0, -520.0)
	_spin = 9.0


func is_alive() -> bool:
	return state != PlayerState.DEAD


func _release() -> void:
	# 速度原封不動帶走，這裡不准改 velocity
	velocity = swing.get_velocity()
	tongue.start_retract(global_position)
	current_anchor = null
	state = PlayerState.RETRACTING
	_start_tumble()
	released.emit(velocity)


func _physics_process(dt: float) -> void:
	match state:
		PlayerState.FLYING:
			_fly(dt)
			if auto_grab_pending and anchor_manager != null:
				_try_auto_grab()
		PlayerState.SHOOTING_TONGUE:
			_fly(dt)
			_step_shooting(dt)
		PlayerState.SWINGING:
			swing.anchor = current_anchor.global_position
			swing.step(dt, tuning.gravity, tuning.swing_damping, tuning.swing_pump_accel, tuning.max_forward_speed)
			position = swing.get_position()
			velocity = swing.get_velocity()
			tongue.step(dt, global_position, 0.0, 0.0)
		PlayerState.RETRACTING:
			_fly(dt)
			if _step_tongue(dt) == Tongue.Result.RETRACTED:
				state = PlayerState.FLYING
		PlayerState.DEAD:
			velocity.y += tuning.gravity * dt
			position += velocity * dt
			_body_rot += _spin * dt
			_step_tongue(dt)
	_update_pose(dt)
	queue_redraw()


func _fly(dt: float) -> void:
	velocity.y += tuning.gravity * dt
	velocity -= velocity * tuning.air_resistance * dt
	velocity.x = minf(velocity.x, tuning.max_forward_speed)
	position += velocity * dt


func _step_tongue(dt: float) -> int:
	return tongue.step(dt, global_position, tuning.tongue_extension_speed, tuning.tongue_retraction_speed)


func _step_shooting(dt: float) -> void:
	match _step_tongue(dt):
		Tongue.Result.REACHED:
			swing.attach(current_anchor.global_position, global_position, velocity, tuning.attach_speed_keep)
			velocity = swing.get_velocity()
			tongue.stick(current_anchor.global_position, global_position)
			state = PlayerState.SWINGING
			grab_count += 1
			last_index = current_anchor.index
			_wait_apex = false
			_squash = 1.0
			grabbed.emit(current_anchor)
		Tongue.Result.MISSED:
			tongue.start_retract(global_position)
			current_anchor = null
			state = PlayerState.RETRACTING
			# 還按著就繼續找
			auto_grab_pending = holding
			missed.emit()


## 以下只管畫面，不碰物理。
## 青蛙的圖是立體模型算出來的：_body_rot 是在畫面上轉，_turn 是繞著「屁股到頭」那條軸轉，轉到正面就看到肚皮。
func _update_pose(dt: float) -> void:
	_squash = maxf(_squash - dt * 5.0, 0.0)
	_time += dt
	# 翻到一半就黏住下一個，要趕快轉正，嘴巴才對得上舌頭
	var settle: float = tuning.turn_settle_speed * (3.5 if state == PlayerState.SWINGING else 1.0)
	_turn_left *= exp(-settle * dt)
	_flip_left *= exp(-settle * dt)
	if _laps > 0 and absf(_turn_left) < LAP_DONE and absf(_flip_left) < LAP_DONE:
		_finish_laps()
	var turn := deg_to_rad(tuning.turn_rest_angle)
	var target := 0.0
	var rate := 9.0
	match state:
		PlayerState.SWINGING:
			# 頭頂朝向接點；往前盪時轉向鏡頭，往後盪時轉側面
			target = (swing.anchor - global_position).angle() + PI * 0.5
			turn += sin(swing.theta) * deg_to_rad(tuning.turn_swing_angle)
			rate = 16.0
			var drag := clampf(swing.omega * tuning.leg_drag, -2.0, 2.0)
			_leg = lerpf(_leg, drag, 1.0 - exp(-10.0 * dt))
		PlayerState.FLYING, PlayerState.SHOOTING_TONGUE, PlayerState.RETRACTING:
			# 往上飛時頭朝斜上，往下掉時頭朝下
			target = remap(clampf(velocity.y, -700.0, 700.0), -700.0, 700.0, 0.45, 1.5)
			_leg = 0.0
		PlayerState.READY:
			rate = 60.0
		PlayerState.DEAD:
			turn = _turn + _spin * 0.8 * dt
			target = _body_rot
	_turn = lerp_angle(_turn, turn, 1.0 - exp(-8.0 * dt)) if state != PlayerState.DEAD else turn
	_body_rot = lerp_angle(_body_rot, target, 1.0 - exp(-rate * dt))
	_pick_cell()


## 放開得越快翻得越兇：夠快就整個人轉一圈，很快就轉兩圈；往上衝得猛再加一個前空翻
func _start_tumble() -> void:
	# 上一次的還差一點點就又放手，先算給牠
	if _laps > 0:
		_finish_laps()
	var speed := velocity.length()
	if speed > tuning.turn_speed_one:
		_turn_left -= TAU
		_laps += 1
	if speed > tuning.turn_speed_two:
		_turn_left -= TAU
		_laps += 1
	if velocity.y < -tuning.flip_rise_speed:
		_flip_left -= TAU
		_laps += 1


func _finish_laps() -> void:
	var laps := _laps
	_laps = 0
	tumbled.emit(laps)


## 依現在的姿勢和角度挑一格圖，順便告訴舌頭嘴巴在哪
func _pick_cell() -> void:
	var angle := _turn + _turn_left
	var col := posmod(roundi(angle / TAU * Sheet.TURNS), Sheet.TURNS)
	var row := Sheet.ROW_FLIGHT
	match state:
		PlayerState.READY:
			row = Sheet.ROW_READY
			# 每 2.6 秒眨一次眼，其他時間慢慢呼吸
			col = 2 if fmod(_time, 2.6) > 2.48 else int(fmod(_time, 1.0) * 2.0)
		PlayerState.SWINGING:
			row = Sheet.ROW_SWING + clampi(roundi(_leg) + 2, 0, Sheet.SWING_STEPS - 1)
		PlayerState.DEAD:
			row = Sheet.ROW_DEAD
		_:
			var t := clampf(inverse_lerp(-350.0, 450.0, velocity.y), 0.0, 1.0)
			row = Sheet.ROW_FLIGHT + roundi(t * (Sheet.FLIGHT_STEPS - 1))
	_cell = Vector2i(col, row)
	tongue.mouth_offset = (Sheet.MOUTH[row][col] * PX).rotated(_body_rot + _flip_left)
	# 嘴巴轉到背面時，舌頭要被身體擋住
	tongue.show_behind_parent = sin(angle) < -0.15


## 現在畫在畫面上的青蛙輪廓（世界座標），撞到沒有就用這些點去比
func outline_points() -> PackedVector2Array:
	var pose := Transform2D(_body_rot + _flip_left, _pose_scale() * PX, 0.0, global_position)
	return pose * PixelMask.cell_edge(Art, _cell, Sheet.CELL)


func _pose_scale() -> Vector2:
	var stretch := 1.0 + 0.14 * _squash
	return Vector2(1.0 / stretch, stretch)


func _draw() -> void:
	var half := Sheet.CELL * PX * 0.5
	draw_set_transform(Vector2.ZERO, _body_rot + _flip_left, _pose_scale())
	draw_texture_rect_region(Art, Rect2(-half, -half, half * 2.0, half * 2.0),
		Rect2(Vector2(_cell * Sheet.CELL), Vector2(Sheet.CELL, Sheet.CELL)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
