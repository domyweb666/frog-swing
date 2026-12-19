extends Node2D
## 青蛙：狀態機＋自己算的物理（不靠引擎的剛體，手感才調得準）。
## 操作有兩種，由 tuning.auto_regrab 決定：
## 開（預設）：擺盪中點一下 → 放開舌頭，之後自動朝最近的下一個接點吐舌黏住。
## 關：飛行中點一下吐舌，擺盪中點一下收舌。

signal grabbed(anchor: Node2D)
signal released(velocity: Vector2)
signal missed

enum PlayerState { READY, FLYING, SHOOTING_TONGUE, SWINGING, RETRACTING, DEAD }

const SwingPhysics := preload("res://scripts/player/swing_physics.gd")
const Tongue := preload("res://scripts/player/tongue_controller.gd")

const BODY := Color(0.36, 0.78, 0.33)
const BODY_DARK := Color(0.2, 0.55, 0.22)
const BELLY := Color(0.8, 0.95, 0.6)

@export var tuning: Resource

## 由 Main 塞進來，用來找接點
var anchor_manager: Node = null

var state: int = PlayerState.READY
var velocity := Vector2.ZERO
var swing := SwingPhysics.new()
var current_anchor: Node2D = null
## 成功抓住幾次
var grab_count := 0
## 正在等「有接點進到範圍就自動吐舌」
var auto_grab_pending := false

## 剛放開的接點，自動吐舌時不抓回去
var _skip_anchor: Node2D = null
## 起跳後第一次自動吐舌要等快到最高點
var _wait_apex := false

var _body_rot := 0.0
var _spin := 0.0
var _squash := 0.0

@onready var tongue: Node2D = $Tongue


func reset(pos: Vector2) -> void:
	position = pos
	velocity = Vector2.ZERO
	state = PlayerState.READY
	current_anchor = null
	grab_count = 0
	auto_grab_pending = false
	_skip_anchor = null
	_wait_apex = false
	_body_rot = 0.0
	_spin = 0.0
	_squash = 0.0
	tongue.reset()
	queue_redraw()


## 從起始平台起跳
func launch() -> void:
	if state != PlayerState.READY:
		return
	velocity = Vector2(tuning.initial_forward_speed, -tuning.initial_jump_speed)
	state = PlayerState.FLYING
	_squash = 1.0
	if tuning.auto_regrab:
		auto_grab_pending = true
		_wait_apex = true


## 玩家點了一下。回傳這一下有沒有被接受。
func tap() -> bool:
	match state:
		PlayerState.FLYING:
			if tuning.auto_regrab:
				# 已經在等自動吐舌了，再點沒有作用
				return false
			_shoot()
			return true
		PlayerState.SWINGING:
			var from := current_anchor
			_release()
			if tuning.auto_regrab:
				auto_grab_pending = true
				_skip_anchor = from
				_wait_apex = false
			return true
	return false


## 點下去（或自動吐舌）會抓到哪個接點，給畫面圈起來用
func next_target() -> Node2D:
	if anchor_manager == null:
		return null
	if tuning.auto_regrab:
		var skip := current_anchor if state == PlayerState.SWINGING else _skip_anchor
		return anchor_manager.find_nearest(global_position, tuning, skip)
	if state == PlayerState.FLYING:
		return anchor_manager.find_best(global_position, velocity, tuning)
	return null


func _try_auto_grab() -> void:
	if _wait_apex and velocity.y < -tuning.auto_first_grab_rise_speed:
		return
	var target: Node2D = anchor_manager.find_nearest(global_position, tuning, _skip_anchor)
	if target == null:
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
	if knock:
		velocity = Vector2(-120.0, -520.0)
	_spin = 9.0


func is_alive() -> bool:
	return state != PlayerState.DEAD


func _shoot() -> void:
	var target: Node2D = null
	if anchor_manager != null:
		target = anchor_manager.find_best(global_position, velocity, tuning)
	if target != null:
		tongue.shoot_at(target, tuning.max_tongue_length)
		current_anchor = target
	else:
		var dir := Vector2.from_angle(-deg_to_rad(tuning.preferred_angle))
		tongue.shoot_miss(dir, tuning.max_tongue_length * tuning.miss_length_ratio)
		current_anchor = null
	state = PlayerState.SHOOTING_TONGUE


func _release() -> void:
	# 速度原封不動帶走，這裡不准改 velocity
	velocity = swing.get_velocity()
	tongue.start_retract(global_position)
	current_anchor = null
	state = PlayerState.RETRACTING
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
			_skip_anchor = null
			_wait_apex = false
			_squash = 1.0
			grabbed.emit(current_anchor)
		Tongue.Result.MISSED:
			tongue.start_retract(global_position)
			current_anchor = null
			state = PlayerState.RETRACTING
			# 自動模式下沒黏到就繼續找
			auto_grab_pending = tuning.auto_regrab
			missed.emit()


func _update_pose(dt: float) -> void:
	_squash = maxf(_squash - dt * 5.0, 0.0)
	var target := _body_rot
	match state:
		PlayerState.SWINGING:
			# 頭頂朝向接點
			target = (swing.anchor - global_position).angle() + PI * 0.5
		PlayerState.FLYING, PlayerState.SHOOTING_TONGUE, PlayerState.RETRACTING:
			target = clampf(velocity.y / 1400.0, -0.7, 0.7)
		PlayerState.READY:
			target = 0.0
		PlayerState.DEAD:
			return
	_body_rot = lerp_angle(_body_rot, target, 1.0 - exp(-14.0 * dt))


func _draw() -> void:
	var r: float = tuning.frog_radius
	var stretch := 1.0 + 0.18 * _squash
	draw_set_transform(Vector2.ZERO, _body_rot, Vector2(1.0 / stretch, stretch))
	# 後腿
	draw_circle(Vector2(-r * 0.75, r * 0.55), r * 0.42, BODY_DARK)
	draw_circle(Vector2(r * 0.55, r * 0.7), r * 0.36, BODY_DARK)
	# 身體
	draw_circle(Vector2.ZERO, r + 2.5, BODY_DARK)
	draw_circle(Vector2.ZERO, r, BODY)
	draw_circle(Vector2(r * 0.12, r * 0.3), r * 0.62, BELLY)
	# 眼睛
	for ex in [-0.35, 0.5]:
		var c := Vector2(r * ex, -r * 0.72)
		draw_circle(c, r * 0.4, BODY_DARK)
		draw_circle(c, r * 0.33, Color.WHITE)
		if state == PlayerState.DEAD:
			var s := r * 0.18
			draw_line(c + Vector2(-s, -s), c + Vector2(s, s), Color.BLACK, 3.0)
			draw_line(c + Vector2(-s, s), c + Vector2(s, -s), Color.BLACK, 3.0)
		else:
			var big := 0.2 if state == PlayerState.SWINGING else 0.16
			draw_circle(c + Vector2(r * 0.09, 0), r * big, Color.BLACK)
	# 嘴
	if state == PlayerState.SHOOTING_TONGUE or state == PlayerState.SWINGING:
		draw_circle(Vector2(r * 0.45, -r * 0.1), r * 0.2, Color(0.5, 0.1, 0.2))
	else:
		draw_arc(Vector2(r * 0.3, -r * 0.15), r * 0.35, 0.2, 1.6, 8, BODY_DARK, 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
