extends RefCounted
## 像素圖的共用小工具：圖裡一顆像素＝3 個世界單位。

const PX := 3.0


## 把圖畫在 canvas 上，pivot 是圖裡對準 pos 的那一點（單位：圖的像素）
static func draw(canvas: CanvasItem, tex: Texture2D, pos: Vector2, pivot: Vector2, mod := Color.WHITE) -> void:
	canvas.draw_texture_rect(tex, Rect2(pos - pivot * PX, tex.get_size() * PX), false, mod)


static func draw_centered(canvas: CanvasItem, tex: Texture2D, pos: Vector2, mod := Color.WHITE) -> void:
	draw(canvas, tex, pos, (tex.get_size() * 0.5).floor(), mod)
