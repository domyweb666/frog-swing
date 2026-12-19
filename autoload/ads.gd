extends CanvasLayer
## 橫幅廣告：只在死掉的畫面出現，放正上方。
## 現在畫的是假橫幅，用來定位置和收放時機；接真廣告時換掉這裡，外面的呼叫不用動。
## 規劃在 docs/廣告規劃.md。

## 320×50 點的橫幅，以高 393 點的 iPhone 換算成畫面單位
const BANNER_SIZE := Vector2(586, 92)
## 橫幅左右和下面這麼寬的範圍也不算「再來一次」
const GUARD := 60.0
const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const INK := Color("543847")
const PAPER := Color("f5f5f5")

## 有沒有廣告可以放。假橫幅不准出現在正式版，所以正式版一律當作沒有
var loaded := OS.is_debug_build()

var _banner: Panel


func _ready() -> void:
	layer = 10
	_banner = Panel.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -BANNER_SIZE.x * 0.5
	_banner.offset_right = BANNER_SIZE.x * 0.5
	_banner.offset_bottom = BANNER_SIZE.y
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = INK
	style.set_border_width_all(3)
	_banner.add_theme_stylebox_override("panel", style)
	add_child(_banner)

	var label := Label.new()
	label.text = "假廣告 320×50"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.add_child(label)
	_banner.visible = false


## 沒有廣告就什麼都不做，遊戲不等它
func show_banner() -> void:
	_banner.visible = loaded


func hide_banner() -> void:
	_banner.visible = false


func is_banner_visible() -> bool:
	return _banner.visible


func banner_rect() -> Rect2:
	return _banner.get_global_rect()


## 按在橫幅上或旁邊：是想點廣告，不是想再來一次
func blocks(point: Vector2) -> bool:
	return _banner.visible and banner_rect().grow(GUARD).has_point(point)
