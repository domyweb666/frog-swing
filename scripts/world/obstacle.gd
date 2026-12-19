extends Node2D
## 致命障礙物。SPIKE 是從地面長上來的地刺柱，SAW 是懸空的鋸齒。
## 碰撞自己算（圓對矩形、圓對圓），不靠引擎的物理。

enum Kind { SPIKE, SAW }

const SPIKE_WIDTH := 70.0
const TOOTH := 22.0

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
	var steel := Color(0.78, 0.8, 0.86)
	var steel_dark := Color(0.4, 0.42, 0.5)
	var red := Color(0.9, 0.25, 0.25)
	if kind == Kind.SAW:
		var pts := PackedVector2Array()
		var teeth := 12
		for i in teeth * 2:
			var rad := size if i % 2 == 0 else size * 0.72
			pts.append(Vector2.from_angle(TAU * i / (teeth * 2)) * rad)
		draw_colored_polygon(pts, steel)
		draw_polyline(pts + PackedVector2Array([pts[0]]), steel_dark, 3.0)
		draw_circle(Vector2.ZERO, size * 0.3, red)
		return
	var half := SPIKE_WIDTH * 0.5
	var body_top := -size + TOOTH
	draw_rect(Rect2(-half, body_top, SPIKE_WIDTH, size - TOOTH + 60.0), Color(0.45, 0.33, 0.25))
	draw_rect(Rect2(-half, body_top, SPIKE_WIDTH, 10.0), red)
	var n := 3
	var w := SPIKE_WIDTH / n
	for i in n:
		var x0 := -half + i * w
		draw_colored_polygon(PackedVector2Array([
			Vector2(x0, body_top), Vector2(x0 + w * 0.5, -size), Vector2(x0 + w, body_top)]), steel)
