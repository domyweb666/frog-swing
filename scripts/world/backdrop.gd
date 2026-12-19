extends Node2D
## 背景與地面：遠山兩層視差、起始平台、底部的危險區。全部用程式畫，還沒有正式美術。

var tuning: Resource
var camera: Camera2D = null
var platform_pos := Vector2.ZERO


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if camera == null or tuning == null:
		return
	var view := get_viewport_rect().size
	var cam := camera.position
	var left := cam.x - view.x * 0.5 - 40.0
	var right := cam.x + view.x * 0.5 + 40.0
	var ground: float = tuning.ground_y

	_hills(cam, left, right, 0.15, 520.0, 300.0, ground, Color(0.6, 0.85, 0.78))
	_hills(cam, left, right, 0.35, 380.0, 210.0, ground, Color(0.46, 0.78, 0.6))

	# 起始平台（樹樁）
	var p := platform_pos
	draw_rect(Rect2(p.x - 120.0, p.y, 220.0, ground - p.y + 40.0), Color(0.5, 0.36, 0.22))
	draw_rect(Rect2(p.x - 130.0, p.y, 240.0, 22.0), Color(0.36, 0.68, 0.3))

	# 地面危險區：荊棘
	var tooth := 36.0
	var k := int(floor(left / tooth))
	var x := k * tooth
	var thorn := Color(0.3, 0.16, 0.26)
	while x < right:
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, ground + 14.0), Vector2(x + tooth * 0.5, ground - 16.0), Vector2(x + tooth, ground + 14.0)]), thorn)
		x += tooth
	draw_rect(Rect2(left, ground + 12.0, right - left, 400.0), thorn)


## factor：0 = 黏在畫面上不動，1 = 跟世界一起動
func _hills(cam: Vector2, left: float, right: float, factor: float, spacing: float, radius: float, ground: float, color: Color) -> void:
	var shift := cam.x * (1.0 - factor)
	var k := int(floor((left - shift - radius) / spacing))
	var k_end := int(ceil((right - shift + radius) / spacing))
	while k <= k_end:
		var h := 0.75 + 0.5 * fposmod(sin(k * 12.9898) * 43758.5453, 1.0)
		draw_circle(Vector2(k * spacing + shift, ground + radius * 0.25), radius * h, color)
		k += 1
