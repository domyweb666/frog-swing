extends Node2D
## 一個接點。節點的位置就是舌頭黏住的那一點，上面一律有一朵黃花。
## 三種外觀（樹葉、木頭、藤蔓）功能一樣，都是固定接點。

enum Kind { LEAF, BRANCH, VINE }

const PixelArt := preload("res://scripts/world/pixel_art.gd")
const PX := PixelArt.PX
const LEAF := preload("res://assets/art/anchor_leaf.png")
const LOG := preload("res://assets/art/anchor_log.png")
const VINE := preload("res://assets/art/vine.png")
const FLOWER := preload("res://assets/art/flower.png")
const RING_ON := preload("res://assets/art/ring_on.png")
const RING_OFF := preload("res://assets/art/ring_off.png")
## 藤蔓往上接到多高（世界座標），鏡頭跟上去也看不到頭
const VINE_TOP := -1200.0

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
	match kind:
		Kind.LEAF:
			_vine(0.0, -9.0)
			PixelArt.draw_centered(self, LEAF, Vector2(0, -3))
		Kind.BRANCH:
			_vine(-48.0, -12.0)
			_vine(48.0, -12.0)
			PixelArt.draw_centered(self, LOG, Vector2(0, -3))
		Kind.VINE:
			_vine(0.0, 9.0)
	PixelArt.draw_centered(self, FLOWER, Vector2.ZERO)
	if highlighted:
		PixelArt.draw_centered(self, RING_ON if reachable else RING_OFF, Vector2.ZERO)


## 從 bottom 一路往上接藤蔓
func _vine(x: float, bottom: float) -> void:
	var h := VINE.get_height() * PX
	var y := bottom
	while position.y + y > VINE_TOP:
		y -= h
		PixelArt.draw(self, VINE, Vector2(x, y), Vector2(floor(VINE.get_width() * 0.5), 0.0))
