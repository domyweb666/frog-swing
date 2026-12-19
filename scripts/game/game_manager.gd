extends Node2D
## 整場遊戲的流程：準備 → 遊玩 → 結束 → 再來一次。
## 也負責收玩家的點擊、判定死亡、算距離。

enum Phase { READY, PLAYING, GAME_OVER }

## 起始平台的頂面
const PLATFORM_TOP := Vector2(0.0, 520.0)
## 結束後過多久才收「再來一次」的點擊，避免手滑
const RETRY_DELAY := 0.6
const Frog := preload("res://scripts/player/frog.gd")

@export var tuning: Resource

var phase: int = Phase.READY
## 這一局最遠飛到哪（像素）
var distance := 0.0
var elapsed := 0.0

var _start := Vector2.ZERO
var _over_time := 0.0
var _last_tap_frame := -1

@onready var frog: Node2D = $Frog
@onready var anchors: Node2D = $Anchors
@onready var level: Node2D = $Level
@onready var camera: Camera2D = $Camera
@onready var backdrop: Node2D = $Backdrop
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	frog.tuning = tuning
	frog.anchor_manager = anchors
	level.tuning = tuning
	level.anchors = anchors
	camera.tuning = tuning
	camera.target = frog
	backdrop.tuning = tuning
	backdrop.camera = camera
	backdrop.platform_pos = PLATFORM_TOP
	hud.mode_toggle_requested.connect(func() -> void: set_mode((current_mode() + 1) % 3))
	_start = PLATFORM_TOP - Vector2(0.0, tuning.frog_radius)
	restart()


func restart() -> void:
	match current_mode():
		0:
			hud.hint_text = "按住起跳\n按住就黏著，放手就吐掉，再按住黏下一個"
			hud.mode_text = "操作：按住式\n點這裡換成兩段式"
		1:
			hud.hint_text = "點一下起跳\n掛著時點一下放開，飛的時候點一下黏下一個"
			hud.mode_text = "操作：兩段式\n點這裡換成一段式"
		2:
			hud.hint_text = "點一下起跳\n舌頭盪到一半會自己放開，再點一下黏下一個"
			hud.mode_text = "操作：一段式\n點這裡換成按住式"
	phase = Phase.READY
	distance = 0.0
	elapsed = 0.0
	frog.reset(_start)
	level.reset(_start)
	level.update(_start.x)
	camera.snap()
	hud.show_ready(not GameState.title_shown)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			handle_tap()
		else:
			handle_lift()
	elif event is InputEventKey and not event.echo:
		# 用實體按鍵位置判斷，開著中文輸入法也收得到
		var key: int = event.physical_keycode
		if key == KEY_NONE:
			key = event.keycode
		if key in [KEY_SPACE, KEY_ENTER]:
			if event.pressed:
				handle_tap()
			else:
				handle_lift()
		elif event.pressed:
			if key in [KEY_1, KEY_KP_1, KEY_F1]:
				set_mode(0)
			elif key in [KEY_2, KEY_KP_2, KEY_F2]:
				set_mode(1)
			elif key in [KEY_3, KEY_KP_3, KEY_F3]:
				set_mode(2)
			elif key == KEY_TAB:
				set_mode((current_mode() + 1) % 3)


## 0 = 按住式，1 = 兩段式，2 = 一段式
func current_mode() -> int:
	if tuning.hold_mode:
		return 0
	return 1 if tuning.two_tap else 2


## 試玩比較用：切換操作方式並重新開始。只改這次執行，不會存回 tuning.tres
func set_mode(mode: int) -> void:
	tuning.hold_mode = (mode == 0)
	tuning.two_tap = (mode == 1)
	restart()


## 手指放開（只有按住式會用到）
func handle_lift() -> void:
	if phase == Phase.PLAYING and tuning.hold_mode:
		frog.lift()


## 整個遊戲唯一的操作
func handle_tap() -> void:
	# 同一個畫面格只收一次
	var frame := Engine.get_process_frames()
	if frame == _last_tap_frame:
		return
	_last_tap_frame = frame
	match phase:
		Phase.READY:
			GameState.title_shown = true
			phase = Phase.PLAYING
			frog.launch()
			hud.show_playing()
		Phase.PLAYING:
			if tuning.hold_mode:
				frog.press()
			else:
				frog.tap()
		Phase.GAME_OVER:
			if _over_time >= RETRY_DELAY:
				restart()


func _physics_process(dt: float) -> void:
	match phase:
		Phase.PLAYING:
			elapsed += dt
			distance = maxf(distance, frog.position.x - _start.x)
			level.update(frog.position.x, frog.current_anchor)
			_update_highlight()
			if _is_frog_hit():
				_game_over()
			else:
				hud.update_score(distance, maxf(GameState.best_distance, distance), elapsed)
		Phase.GAME_OVER:
			var before := _over_time
			_over_time += dt
			if before < RETRY_DELAY and _over_time >= RETRY_DELAY:
				hud.show_retry_hint()


## 現在點下去會抓到的接點，圈起來給玩家看
func _update_highlight() -> void:
	var target: Node2D = null
	if frog.state == Frog.PlayerState.FLYING or frog.state == Frog.PlayerState.SWINGING:
		target = frog.next_target()
	anchors.set_highlight(target, frog.can_reach(target))


func _is_frog_hit() -> bool:
	var r: float = tuning.frog_radius
	if frog.position.y + r * 0.5 > tuning.ground_y:
		return true
	for o in level.obstacles:
		if o.hits(frog.global_position, r):
			return true
	return false


func _game_over() -> void:
	phase = Phase.GAME_OVER
	_over_time = 0.0
	frog.die()
	anchors.set_highlight(null)
	var is_new: bool = GameState.submit(distance)
	hud.update_score(distance, GameState.best_distance, elapsed)
	hud.show_game_over(distance, GameState.best_distance, is_new, elapsed)
