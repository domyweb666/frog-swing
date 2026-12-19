extends RefCounted
## 照圖上的像素算碰撞：畫面上碰到才算碰到。

static var _bitmaps := {}
static var _edges := {}


## 這張圖哪些像素是實心的
static func bitmap(tex: Texture2D) -> BitMap:
	if not _bitmaps.has(tex):
		var img := tex.get_image()
		assert(img != null and not img.is_empty(), "讀不到圖，碰撞會失效：%s" % tex.resource_path)
		if img.is_compressed():
			img.decompress()
		var b := BitMap.new()
		b.create_from_image_alpha(img, 0.5)
		_bitmaps[tex] = b
	return _bitmaps[tex]


## 圖上 (x, y) 那顆像素是不是實心，超出圖算空的
static func solid(tex: Texture2D, x: int, y: int) -> bool:
	var b := bitmap(tex)
	var size := b.get_size()
	return x >= 0 and y >= 0 and x < size.x and y < size.y and b.get_bit(x, y)


## 大圖裡某一格的輪廓像素，座標以那一格的中心為原點（單位：圖的像素）
static func cell_edge(tex: Texture2D, cell: Vector2i, cell_size: int) -> PackedVector2Array:
	var key := Vector3i(cell.x, cell.y, tex.get_instance_id())
	if not _edges.has(key):
		var pts := PackedVector2Array()
		var b := bitmap(tex)
		var from := cell * cell_size
		var half := Vector2(cell_size, cell_size) * 0.5
		for y in cell_size:
			for x in cell_size:
				if not b.get_bit(from.x + x, from.y + y):
					continue
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n: Vector2i = Vector2i(x, y) + d
					if n.x < 0 or n.y < 0 or n.x >= cell_size or n.y >= cell_size or not b.get_bit(from.x + n.x, from.y + n.y):
						pts.append(Vector2(x + 0.5, y + 0.5) - half)
						break
		_edges[key] = pts
	return _edges[key]
