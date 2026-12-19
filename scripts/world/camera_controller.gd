extends Camera2D
## 鏡頭：水平緊跟，讓青蛙停在畫面左側約 37%；垂直只在青蛙飛太高時慢慢跟上去。

var tuning: Resource
var target: Node2D = null


func _wanted() -> Vector2:
	var view := get_viewport_rect().size
	var x: float = target.position.x + view.x * (0.5 - tuning.camera_frog_screen_x)
	# 平常畫面底部對齊地面下緣；青蛙太靠近頂端才往上
	var rest_y: float = tuning.ground_y + 30.0 - view.y * 0.5
	var y: float = minf(rest_y, target.position.y - tuning.camera_top_margin + view.y * 0.5)
	return Vector2(x, y)


func snap() -> void:
	if target != null:
		position = _wanted()
		reset_smoothing()


func _physics_process(dt: float) -> void:
	if target == null:
		return
	var want := _wanted()
	position.x = lerpf(position.x, want.x, 1.0 - exp(-tuning.camera_follow_speed * dt))
	position.y = lerpf(position.y, want.y, 1.0 - exp(-tuning.camera_vertical_speed * dt))
