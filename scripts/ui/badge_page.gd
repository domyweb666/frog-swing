extends CanvasLayer
## 成就頁：十五個徽章排成五欄三列，還沒拿到的是灰的。

const Achievements := preload("res://scripts/game/achievements.gd")
const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const BADGES := preload("res://assets/art/badges.png")
const BACK := Color("ded895")
const INK := Color("543847")
const EDGE := Color("f4f0c0")
## 還沒拿到的字
const FADED := Color("6e5a4e")
const BADGE_CELL := 40.0
const BADGE_PX := 2.0
const COLUMNS := 5

var _title: Label
var _grid: GridContainer


func _ready() -> void:
	layer = 20
	visible = false
	var back := ColorRect.new()
	back.color = BACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var top := Control.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 110.0
	top.offset_right = -110.0
	top.offset_top = 27.0
	top.offset_bottom = 111.0
	add_child(top)
	var button := Button.new()
	button.text = "返回"
	button.focus_mode = Control.FOCUS_NONE
	button.size = Vector2(180, 84)
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 36)
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, EDGE)
	button.pressed.connect(hide)
	top.add_child(button)
	_title = _text(top, 48, INK)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid.offset_left = 80.0
	_grid.offset_right = -80.0
	_grid.offset_top = 141.0
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 27)
	add_child(_grid)


## 每次打開都照現在拿到的重排
func open() -> void:
	_title.text = "成就 %d/%d" % [GameState.achievements.size(), Achievements.LIST.size()]
	for cell in _grid.get_children():
		_grid.remove_child(cell)
		cell.queue_free()
	for i in Achievements.LIST.size():
		_add(i)
	show()


func _add(index: int) -> void:
	var has: bool = GameState.achievements.has(Achievements.LIST[index].id)
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 3)
	_grid.add_child(cell)
	var atlas := AtlasTexture.new()
	atlas.atlas = BADGES
	atlas.region = Rect2(index * BADGE_CELL, 0.0 if has else BADGE_CELL, BADGE_CELL, BADGE_CELL)
	var pic := TextureRect.new()
	pic.texture = atlas
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2.ONE * BADGE_CELL * BADGE_PX
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cell.add_child(pic)
	var ink := INK if has else FADED
	_text(cell, 36, ink).text = Achievements.LIST[index].name
	_text(cell, 24, ink).text = Achievements.LIST[index].how


func _text(parent: Node, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l
