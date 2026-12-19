extends Node2D
## 致命障礙物。SPIKE 是從地面長上來的地刺柱，SAW 是懸空的鋸齒。
## 碰撞自己算（圓對矩形、圓對圓），不靠引擎的物理。

enum Kind { SPIKE, SAW }

const SPIKE_WIDTH := 70.0
const PX := 3.0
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


## 圓（青蛙）有沒有碰到
func hits(center: Vector2, radius: float) -> bool:
	if not visible:
		return false
	# 判定比畫面小一點，擦邊不算
	var r := radius * 0.8
	if kind == Kind.SAW:
		return center.distance_to(global_position) < size * 0.9 + r
	var half := SPIKE_WIDTH * 0.5 - 6.0
	var top := global_position.y - size + 6.0
	var nearest := Vector2(
		clampf(center.x, global_position.x - half, global_position.x + half),
		maxf(center.y, top))
	return center.distance_to(nearest) < r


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
