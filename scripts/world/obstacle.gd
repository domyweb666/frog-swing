extends Node2D
## 致命障礙物。SPIKE 是從地面長上來的地刺柱，SAW 是懸空的鋸齒。
## 碰撞照畫出來的像素算，不靠引擎的物理。

enum Kind { SPIKE, SAW }

const SPIKE_WIDTH := 70.0
const PX := 3.0
const PixelMask := preload("res://scripts/world/pixel_mask.gd")
const SAW_ART := preload("res://assets/art/saw.png")
const SPIKE_ART := preload("res://assets/art/spike.png")

var kind: int = Kind.SPIKE
## SPIKE：柱子高度；SAW：半徑
var size := 100.0
var bob_amp := 0.0
var _base_y := 0.0
var _time := 0.0


func setup(new_kind: int, pos: Vector2, new_size: float, bob := 0.0) -> void:
	kind = new_kind
	position = pos
	size = new_size
	bob_amp = bob
	_base_y = pos.y
	_time = fposmod(pos.x * 0.01, TAU)
	visible = true
	set_physics_process(true)
	queue_redraw()


func retire() -> void:
	visible = false
	set_physics_process(false)


func _physics_process(dt: float) -> void:
	if kind != Kind.SAW:
		return
	_time += dt
	if bob_amp > 0.0:
		position.y = _base_y + sin(_time * 2.0) * bob_amp
	rotation += dt * 5.0


## 青蛙有沒有可能碰到（先用距離粗篩，夠近才逐顆像素比）
func is_near(center: Vector2, reach: float) -> bool:
	if not visible:
		return false
	if kind == Kind.SAW:
		return center.distance_to(global_position) < size + reach
	return absf(center.x - global_position.x) < SPIKE_WIDTH + reach and center.y > global_position.y - size - reach


## 世界座標的這一點有沒有落在畫出來的障礙物上
func covers(point: Vector2) -> bool:
	var p := to_local(point)
	if kind == Kind.SAW:
		var at := (p + Vector2(size, size)) / (size * 2.0) * SAW_ART.get_size()
		return PixelMask.solid(SAW_ART, floori(at.x), floori(at.y))
	var row := mini(floori((p.y + size) / PX), SPIKE_ART.get_height() - 1)
	return PixelMask.solid(SPIKE_ART, floori(p.x / PX + SPIKE_ART.get_width() * 0.5), row)


func _draw() -> void:
	if kind == Kind.SAW:
		var d := size * 2.0
		draw_texture_rect(SAW_ART, Rect2(-size, -size, d, d), false)
		return
	# 上半截照圖畫；柱子比圖高的部分，把最底一排往下拉長（直條紋，拉長看不出來）
	var w := SPIKE_ART.get_width() * PX
	var h := SPIKE_ART.get_height() * PX
	var total := size + 60.0
	var shown := minf(h, total)
	draw_texture_rect_region(SPIKE_ART, Rect2(-w * 0.5, -size, w, shown), Rect2(0, 0, SPIKE_ART.get_width(), shown / PX))
	if total > h:
		draw_texture_rect_region(SPIKE_ART, Rect2(-w * 0.5, -size + h, w, total - h), Rect2(0, SPIKE_ART.get_height() - 1, SPIKE_ART.get_width(), 1))
