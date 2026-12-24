extends Node2D
## 整場遊戲的流程：準備 → 遊玩 → 結束 → 再來一次。
## 也負責收玩家的點擊、判定死亡、算距離。

enum Phase { READY, PLAYING, GAME_OVER }

## 起始平台的頂面
const PLATFORM_TOP := Vector2(0.0, 520.0)
## 結束後過多久才收「再來一次」的點擊，避免手滑
const RETRY_DELAY := 0.6
## 破紀錄的音效晚一點放，才不會和死掉的聲音疊在一起
const RECORD_SOUND_DELAY := 0.35
## 每飛過幾公尺提示一聲
const MILESTONE_METERS := 50
const Frog := preload("res://scripts/player/frog.gd")
const RunTally := preload("res://scripts/game/run_tally.gd")
const Achievements := preload("res://scripts/game/achievements.gd")

@export var tuning: Resource

var phase: int = Phase.READY
## 這一局最遠飛到哪（像素）
var distance := 0.0
var elapsed := 0.0
## 這一局翻了幾圈、擦過幾顆鋸齒，換算分數和成就用
var tally := RunTally.new()

var _start := Vector2.ZERO
var _over_time := 0.0
var _last_tap_frame := -1
## 這次是按在「隱私與授權」或「成就」上，放開才打開
var _is_pressing_legal := false
var _is_pressing_badges := false
var _is_new_record := false
## 已經提示過第幾個 50 公尺
var _milestone := 0
## 上一格看到的青蛙狀態，用來抓出吐舌那一刻
var _seen_state: int = Frog.PlayerState.READY

@onready var frog: Node2D = $Frog
@onready var anchors: Node2D = $Anchors
@onready var level: Node2D = $Level
@onready var camera: Camera2D = $Camera
@onready var backdrop: Node2D = $Backdrop
@onready var hud: CanvasLayer = $HUD
@onready var fx: Node2D = $Fx


func _ready() -> void:
	frog.tuning = tuning
	frog.anchor_manager = anchors
	level.tuning = tuning
	level.anchors = anchors
	level.difficulty.load_file()
	camera.tuning = tuning
	camera.target = frog
	backdrop.tuning = tuning
	backdrop.camera = camera
	backdrop.platform_pos = PLATFORM_TOP
	fx.frog = frog
	fx.camera = camera
	frog.grabbed.connect(_on_frog_grabbed)
	frog.released.connect(_on_frog_released)
	frog.tumbled.connect(func(laps: int) -> void: tally.add_laps(laps))
	_start = PLATFORM_TOP - Vector2(0.0, tuning.frog_radius)
	restart()


func restart() -> void:
	phase = Phase.READY
	distance = 0.0
	elapsed = 0.0
	tally = RunTally.new()
	frog.reset(_start)
	level.reset(_start)
	level.update(_start.x)
	camera.snap()
	fx.clear()
	_is_new_record = false
	_milestone = 0
	_seen_state = frog.state
	hud.show_ready(not GameState.title_shown)
	Ads.hide_banner()


func _unhandled_input(event: InputEvent) -> void:
	if hud.is_page_open():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_is_pressing_legal = phase == Phase.READY and hud.is_on_legal(event.position)
			_is_pressing_badges = phase == Phase.READY and hud.is_on_badges(event.position)
			if _is_pressing_legal or _is_pressing_badges:
				return
			# 死掉的畫面上按到廣告，不算再來一次
			if phase == Phase.GAME_OVER and Ads.blocks(event.position):
				return
			handle_press()
		elif _is_pressing_legal:
			_is_pressing_legal = false
			if hud.is_on_legal(event.position):
				hud.open_legal()
		elif _is_pressing_badges:
			_is_pressing_badges = false
			if hud.is_on_badges(event.position):
				hud.open_badges()
		else:
			handle_lift()
	elif event is InputEventKey and not event.echo:
		# 用實體按鍵位置判斷，開著中文輸入法也收得到
		var key: int = event.physical_keycode
		if key == KEY_NONE:
			key = event.keycode
		if key in [KEY_SPACE, KEY_ENTER]:
			if event.pressed:
				handle_press()
			else:
				handle_lift()


## 手指放開
func handle_lift() -> void:
	if phase == Phase.PLAYING:
		frog.lift()


## 手指按下
func handle_press() -> void:
	# 同一個畫面格只收一次
	var frame := Engine.get_process_frames()
	if frame == _last_tap_frame:
		return
	_last_tap_frame = frame
	match phase:
		Phase.READY:
			GameState.title_shown = true
			GameState.count_attempt()
			phase = Phase.PLAYING
			frog.launch()
			Sfx.play("jump")
			fx.jump_dust(PLATFORM_TOP)
			hud.show_playing()
		Phase.PLAYING:
			frog.press()
		Phase.GAME_OVER:
			if _over_time >= RETRY_DELAY:
				restart()
				Sfx.play("retry")


func _physics_process(dt: float) -> void:
	match phase:
		Phase.PLAYING:
			elapsed += dt
			distance = maxf(distance, frog.position.x - _start.x)
			level.update(frog.position.x, frog.current_anchor)
			_update_highlight()
			_check_tongue_sound()
			if _is_frog_hit():
				_game_over()
			else:
				tally.step(dt, frog, level.obstacles)
				hud.update_score(distance, maxf(GameState.best_distance, distance), elapsed)
				_check_milestone()
		Phase.GAME_OVER:
			var before := _over_time
			_over_time += dt
			if _is_new_record and before < RECORD_SOUND_DELAY and _over_time >= RECORD_SOUND_DELAY:
				Sfx.play("record")
			if before < RETRY_DELAY and _over_time >= RETRY_DELAY:
				hud.show_retry_hint()


func _on_frog_grabbed(anchor: Node2D) -> void:
	Sfx.play("stick")
	fx.stick(anchor.global_position)


func _on_frog_released(velocity: Vector2) -> void:
	Sfx.play("release")
	fx.release_puff(frog.global_position, velocity)


func _check_tongue_sound() -> void:
	if frog.state == _seen_state:
		return
	_seen_state = frog.state
	if _seen_state == Frog.PlayerState.SHOOTING_TONGUE:
		Sfx.play("tongue")


func _check_milestone() -> void:
	var reached: int = GameState.to_meters(distance) / MILESTONE_METERS
	if reached > _milestone:
		_milestone = reached
		Sfx.play("milestone")


## 現在點下去會抓到的接點，圈起來給玩家看
func _update_highlight() -> void:
	var target: Node2D = null
	if frog.state == Frog.PlayerState.FLYING or frog.state == Frog.PlayerState.SWINGING:
		target = frog.next_target()
	anchors.set_highlight(target, frog.can_reach(target))


func _is_in_thorns() -> bool:
	return frog.position.y + tuning.frog_radius * 0.5 > tuning.ground_y


## 照畫面上的像素判定：眼睛、手腳、鋸齒尖、荊棘尖都算
func _is_frog_hit() -> bool:
	var center: Vector2 = frog.global_position
	var near: Array[Node2D] = []
	for o in level.obstacles:
		if o.is_near(center, Frog.REACH):
			near.append(o)
	var by_thorns: bool = center.y + Frog.REACH > tuning.ground_y - backdrop.THORN_RISE
	if near.is_empty() and not by_thorns:
		return false
	var touched := 0
	for p in frog.outline_points():
		var hit: bool = by_thorns and backdrop.thorn_covers(p)
		if not hit:
			for o in near:
				if o.covers(p):
					hit = true
					break
		if hit:
			touched += 1
			if touched >= tuning.hit_pixels:
				return true
	return false


func _game_over() -> void:
	phase = Phase.GAME_OVER
	_over_time = 0.0
	Sfx.play("thorns" if _is_in_thorns() else "hit")
	fx.death(frog.global_position)
	frog.die()
	anchors.set_highlight(null)
	var meters: int = GameState.to_meters(distance)
	var best: int = GameState.to_meters(GameState.best_distance)
	var score: int = tally.points(meters)
	var done := Achievements.done(tally, frog.grab_count, meters, best, distance > GameState.best_distance, GameState.attempts)
	var got := done.filter(func(id: String) -> bool: return not GameState.achievements.has(id))
	var is_new: bool = GameState.submit(distance, score, done)
	_is_new_record = is_new
	hud.update_score(distance, GameState.best_distance, elapsed)
	if is_new or not got.is_empty():
		hud.show_moment(meters, score, is_new, got)
	else:
		hud.show_game_over(distance, GameState.best_distance, elapsed)
	Ads.show_banner()
