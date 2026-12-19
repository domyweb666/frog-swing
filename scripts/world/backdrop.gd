extends Node2D
## 背景與地面：天空、雲、遠樹、草叢三層視差，加上起始樹樁與底部的荊棘。

const PixelArt := preload("res://scripts/world/pixel_art.gd")
const PX := PixelArt.PX
const PixelMask := preload("res://scripts/world/pixel_mask.gd")
const SKY := Color("4ec0ca")
const CLOUDS := preload("res://assets/art/bg_clouds.png")
const FAR := preload("res://assets/art/bg_far.png")
const NEAR := preload("res://assets/art/bg_near.png")
const STUMP := preload("res://assets/art/stump.png")
const THORNS := preload("res://assets/art/thorns.png")
const THORN_FILL := Color("4a2858")
## 荊棘的尖端比判定線高多少
const THORN_RISE := 33.0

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
	var top := cam.y - view.y * 0.5 - 40.0
	var ground: float = tuning.ground_y

	draw_rect(Rect2(left, top, right - left, ground + 200.0 - top), SKY)
	_layer(CLOUDS, cam.x, left, right, 0.08, ground - 78.0)
	_layer(FAR, cam.x, left, right, 0.2, ground - 24.0)
	_layer(NEAR, cam.x, left, right, 0.45, ground + 24.0)

	# 起始平台：圖的最上面一排就是青蛙踩的地方
	PixelArt.draw(self, STUMP, platform_pos, Vector2(STUMP.get_width() * 0.5, 1.0))

	_tiles(THORNS, 0.0, left, right, ground - THORN_RISE)
	var below := ground - THORN_RISE + THORNS.get_height() * PX
	draw_rect(Rect2(left, below - 1.0, right - left, 400.0), THORN_FILL)


## 世界座標的這一點有沒有落在荊棘上（跟 _tiles 的排法一致：奇數張左右相反）
func thorn_covers(point: Vector2) -> bool:
	var y := floori((point.y - (tuning.ground_y - THORN_RISE)) / PX)
	if y < 0:
		return false
	if y >= THORNS.get_height():
		return true
	var w := THORNS.get_width()
	var x := floori(point.x / PX)
	var col := posmod(x, w)
	if posmod(floori(float(x) / w), 2) == 1:
		col = w - 1 - col
	return PixelMask.solid(THORNS, col, y)


## factor：0 = 黏在畫面上不動，1 = 跟世界一起動。bottom 是這層的底邊，底下補同一排的顏色
func _layer(tex: Texture2D, cam_x: float, left: float, right: float, factor: float, bottom: float) -> void:
	var shift := cam_x * (1.0 - factor)
	_tiles(tex, shift, left, right, bottom - tex.get_height() * PX)


## 一張正的一張左右相反輪流排，接縫才看不出來
func _tiles(tex: Texture2D, shift: float, left: float, right: float, y: float) -> void:
	var size := tex.get_size() * PX
	var k := int(floor((left - shift) / size.x))
	while k * size.x + shift < right:
		var rect := Rect2(k * size.x + shift, y, size.x, size.y)
		if posmod(k, 2) == 1:
			rect.size.x = -size.x
		draw_texture_rect(tex, rect, false)
		k += 1
