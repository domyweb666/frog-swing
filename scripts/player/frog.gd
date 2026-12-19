extends Node2D
## 青蛙：狀態機＋自己算的物理（不靠引擎的剛體，手感才調得準）。
## 操作由 tuning 決定，預設（auto_regrab 開、auto_release 開）：
## 按住式（hold_mode 開，預設）：press() 按下、lift() 放手。
## - 按住 → 朝「下一個」接點吐舌黏住，按著就一直黏著盪。還搆不到就等進範圍再吐。
## - 放手 → 舌頭放開，青蛙帶著當下的速度飛出去。還沒黏到就放手，這次取消。
## 兩段式（hold_mode 關、two_tap 開）：
## - 掛著時點一下 → 只放開舌頭。一直不點，盪到 auto_release_angle_two_tap 度也會自己放開。
## - 飛的時候點一下 → 朝「下一個」接點吐舌黏住。還搆不到就先記著，一進範圍就吐。
## 一段式（two_tap 關）：
## - 掛著時點一下 → 放開並自己去黏下一個；舌頭盪到 auto_release_angle 度就自己放開。
## auto_regrab 關掉就是規格書的兩段式：飛行中點一下吐舌，擺盪中點一下收舌。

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

## 按住式：手指現在是不是按著
var holding := false
## 最後黏過的接點編號；下一個目標一定是編號比它大的
var last_index := -1
## 舌頭自己放開了幾次
var auto_release_count := 0

## 這次黏住多久了
var _hold_time := 0.0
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
	holding = false
	last_index = -1
	auto_release_count = 0
	_hold_time = 0.0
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
	holding = true


## 按住式：手指按下。回傳有沒有被接受。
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


## 按住式：手指放開。掛著就放開舌頭；舌頭還在伸就收回來；還在等就取消。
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


## 玩家點了一下。回傳這一下有沒有被接受。
func tap() -> bool:
	match state:
		PlayerState.FLYING:
			if not tuning.auto_regrab:
				_shoot()
				return true
			if auto_grab_pending:
				# 已經在等吐舌了，再點沒有作用
				return false
			auto_grab_pending = true
			_wait_apex = false
			return true
		PlayerState.SWINGING:
			_release()
			# 一段式：放開後自己去黏下一個。兩段式：只放開，要再點才黏
			if tuning.auto_regrab and not tuning.two_tap:
				auto_grab_pending = true
				_wait_apex = false
			return true
	return false


## 接下來要黏的接點（可能還搆不到），給畫面圈起來用
func next_target() -> Node2D:
	if anchor_manager == null:
		return null
	if tuning.auto_regrab:
		return anchor_manager.find_next(global_position, last_index, tuning)
	if state == PlayerState.FLYING:
		return anchor_manager.find_best(global_position, velocity, tuning)
	return null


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
			_step_hold(dt)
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


## 舌頭自己放開的角度
func release_angle_deg() -> float:
	return tuning.auto_release_angle_two_tap if tuning.two_tap else tuning.auto_release_angle


## 黏住之後：往前盪到指定角度，或黏太久，舌頭就自己放開
func _step_hold(dt: float) -> void:
	_hold_time += dt
	if tuning.hold_mode or not tuning.auto_release:
		tongue.strain = 0.0
		return
	var limit := deg_to_rad(release_angle_deg())
	var by_time: float = _hold_time / tuning.tongue_hold_time
	var by_angle := 0.0
	if swing.taut and swing.omega > 0.0:
		by_angle = swing.theta / limit
	tongue.strain = clampf(maxf(by_time, by_angle), 0.0, 1.0)
	if by_angle >= 1.0 or by_time >= 1.0:
		auto_release_count += 1
		_release()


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
			_hold_time = 0.0
			_wait_apex = false
			_squash = 1.0
			grabbed.emit(current_anchor)
		Tongue.Result.MISSED:
			tongue.start_retract(global_position)
			current_anchor = null
			state = PlayerState.RETRACTING
			# 自動模式下沒黏到就繼續找
			auto_grab_pending = holding if tuning.hold_mode else tuning.auto_regrab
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
