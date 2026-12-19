extends Node2D
## 一個接點。節點的位置就是舌頭黏住的那一點。
## 三種外觀（樹葉、樹枝、藤蔓）功能一樣，都是固定接點。

enum Kind { LEAF, BRANCH, VINE }

var kind: int = Kind.LEAF
## 由左到右的編號
var index := 0
## 被圈起來時，現在搆不搆得到（搆不到畫淡一點）
var reachable := true:
	set(value):
		if reachable != value:
			reachable = value
			queue_redraw()
## 還能不能抓
var usable := true
## 現在點下去會抓到這一個
var highlighted := false:
	set(value):
		if highlighted != value:
			highlighted = value
			queue_redraw()


func setup(pos: Vector2, new_kind: int) -> void:
	position = pos
	kind = new_kind
	usable = true
	highlighted = false
	visible = true
	queue_redraw()


func _draw() -> void:
	var leaf := Color(0.3, 0.7, 0.3)
	var leaf_dark := Color(0.18, 0.5, 0.22)
	var wood := Color(0.55, 0.38, 0.22)
	var wood_dark := Color(0.38, 0.25, 0.14)
	match kind:
		Kind.LEAF:
			draw_line(Vector2(0, -70), Vector2(0, -8), leaf_dark, 5.0)
			draw_set_transform(Vector2(0, -6), 0.0, Vector2(1.7, 0.8))
			draw_circle(Vector2.ZERO, 24.0, leaf_dark)
			draw_circle(Vector2.ZERO, 20.0, leaf)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		Kind.BRANCH:
			draw_line(Vector2(-70, -14), Vector2(62, -4), wood_dark, 20.0)
			draw_line(Vector2(-70, -14), Vector2(60, -4), wood, 14.0)
			draw_circle(Vector2(52, -22), 15.0, leaf_dark)
			draw_circle(Vector2(52, -22), 12.0, leaf)
		Kind.VINE:
			draw_line(Vector2(0, -150), Vector2(0, -6), leaf_dark, 8.0)
			draw_line(Vector2(0, -150), Vector2(0, -6), leaf, 4.0)
			for i in 3:
				draw_circle(Vector2(8 if i % 2 == 0 else -8, -40 - i * 36), 9.0, leaf)
	# 抓取點
	draw_circle(Vector2.ZERO, 13.0, Color(1, 1, 1, 0.95))
	draw_circle(Vector2.ZERO, 9.0, Color(1.0, 0.75, 0.2))
	if highlighted:
		if reachable:
			draw_arc(Vector2.ZERO, 23.0, 0.0, TAU, 28, Color(1.0, 0.45, 0.62), 5.0, true)
		else:
			draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.7), 3.0, true)
