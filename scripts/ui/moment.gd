extends Control
## 破紀錄或拿到新成就才出的大場面：後面變暗，青蛙舉手歡呼，大字公尺、分數、新成就的卡片。
## 只管畫面，不收輸入，什麼時候能重來跟平常一局一樣。

const Achievements := preload("res://scripts/game/achievements.gd")
const FROG := preload("res://assets/art/frog.png")
const BADGES := preload("res://assets/art/badges.png")
## frog.png 裡張開手腳的正面那格（第 4 列第 6 欄），裁掉四邊的空白
const CHEER := Rect2(6 * 48 + 7, 4 * 48 + 9, 34, 33)
const CHEER_PX := 6.0
const BADGE_CELL := 40.0
const BADGE_PX := 3.0
const DIM := Color(48 / 255.0, 28 / 255.0, 40 / 255.0, 0.55)
const YELLOW := Color("ffd64a")
## 上面讓給橫幅和它旁邊不算重來的範圍，下面讓給提示字
const TOP := 156.0
const BOTTOM := 126.0
const CARD := Vector2(396, 156)
const MORE_WIDTH := 126.0
const GAP := 24.0
const POP_TIME := 0.35

## 由 hud 塞進來，借它的字和面板樣式
var hud: CanvasLayer

var _title: Label
var _meters: Label
var _points: Label
var _cheer: TextureRect
var _cards: HBoxContainer
var _pop: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var dim := ColorRect.new()
	dim.color = DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_top = TOP
	column.offset_bottom = -BOTTOM
	_center(column, GAP)
	add_child(column)

	var head := HBoxContainer.new()
	_center(head, 60)
	column.add_child(head)
	_cheer = _picture(head, FROG, CHEER, CHEER_PX)
	var words := VBoxContainer.new()
	_center(words, -9)
	head.add_child(words)
	_title = _outlined(words, 72, YELLOW)
	var numbers := HBoxContainer.new()
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	numbers.add_theme_constant_override("separation", 36)
	words.add_child(numbers)
	_meters = _outlined(numbers, 168, Color.WHITE)
	_points = _outlined(numbers, 48, Color.WHITE)
	_points.size_flags_vertical = Control.SIZE_SHRINK_END
	# 墊高一點，字的底才會跟大字對齊
	var lift := StyleBoxEmpty.new()
	lift.content_margin_bottom = 24
	_points.add_theme_stylebox_override("normal", lift)

	_cards = HBoxContainer.new()
	_center(_cards, GAP)
	column.add_child(_cards)


## got 是這一局新拿到的成就 id
func open(meters: int, score: int, is_new: bool, got: Array[String]) -> void:
	_title.text = "新紀錄！" if is_new else "拿到成就！"
	_meters.text = "%d m" % meters
	_points.text = "%d 分" % score
	_clear_cards()
	var popping: Array[Control] = [_cheer]
	var shown := _pick(got)
	for i in shown:
		popping.append(_card(i))
	if got.size() > shown.size():
		_more(got.size() - shown.size())
	_cards.visible = not got.is_empty()
	show()
	_start_pop(popping)


## 重來時立刻收掉，動畫跑到一半也一樣
func close() -> void:
	if _pop != null:
		_pop.kill()
	hide()
	_clear_cards()


## 排得下幾張就放幾張，左右照說明頁閃開瀏海。放不完時牌子好的先放，排的順序跟成就頁一樣
func _pick(got: Array[String]) -> Array[int]:
	var all: Array[int] = []
	for i in Achievements.LIST.size():
		if got.has(Achievements.LIST[i].id):
			all.append(i)
	var room: float = size.x * (1.0 - 2.0 * hud.LicensePage.SIDE)
	if _fits(room) >= all.size():
		return all
	all.sort_custom(func(a: int, b: int) -> bool:
		var medal_a: int = Achievements.LIST[a].medal
		var medal_b: int = Achievements.LIST[b].medal
		return a > b if medal_a == medal_b else medal_a > medal_b)
	var shown := all.slice(0, maxi(_fits(room - MORE_WIDTH - GAP), 1))
	shown.sort()
	return shown


func _fits(room: float) -> int:
	return floori((room + GAP) / (CARD.x + GAP))


func _card(index: int) -> TextureRect:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 21)
	_box(CARD).add_child(row)
	var badge := _picture(row, BADGES, Rect2(index * BADGE_CELL, 0, BADGE_CELL, BADGE_CELL), BADGE_PX)
	var words := VBoxContainer.new()
	_center(words, 6)
	row.add_child(words)
	_plain(words, 36, Achievements.LIST[index].name)
	_plain(words, 24, Achievements.LIST[index].how)
	return badge


func _more(count: int) -> void:
	var label := _plain(_box(Vector2(MORE_WIDTH, CARD.y)), 36, "還有\n%d 個" % count)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _box(least: Vector2) -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = least
	var style: StyleBoxTexture = hud._panel_style()
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	box.add_theme_stylebox_override("panel", style)
	_cards.add_child(box)
	return box


func _clear_cards() -> void:
	for box in _cards.get_children():
		_cards.remove_child(box)
		box.queue_free()


func _center(box: BoxContainer, gap: float) -> void:
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", int(gap))


## 深色字，沒有描邊，寫在面板上
func _plain(parent: Node, font_size: int, text: String) -> Label:
	var l: Label = hud._label(parent, font_size, hud.OUTLINE)
	l.add_theme_constant_override("outline_size", 0)
	l.text = text
	return l


func _outlined(parent: Node, font_size: int, color: Color) -> Label:
	var l: Label = hud._label(parent, font_size, color)
	l.add_theme_constant_override("outline_size", 18)
	return l


## 圖外面包一層固定大小的框，彈的時候不會被容器拉回去
func _picture(parent: Node, sheet: Texture2D, region: Rect2, px: float) -> TextureRect:
	var frame := Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = region.size * px
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(frame)
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = region
	var pic := TextureRect.new()
	pic.texture = atlas
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.size = region.size * px
	pic.pivot_offset = pic.size * 0.5
	frame.add_child(pic)
	return pic


## 從小彈到大再回到原本大小
func _start_pop(pics: Array[Control]) -> void:
	if _pop != null:
		_pop.kill()
	_pop = create_tween().set_parallel()
	for pic in pics:
		pic.scale = Vector2.ONE * 0.7
		_pop.tween_property(pic, "scale", Vector2.ONE * 1.08, POP_TIME * 0.6)
		_pop.tween_property(pic, "scale", Vector2.ONE, POP_TIME * 0.4).set_delay(POP_TIME * 0.6)
