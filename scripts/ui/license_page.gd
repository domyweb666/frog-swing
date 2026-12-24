extends CanvasLayer
## 隱私與授權頁：右上角連到隱私政策（App Store 規定 app 裡要找得到），下面是字型、廣告外掛、引擎的授權。
## 清單照 docs/素材授權清單.md，兩邊要一起改。內容很長，第一次打開才建。

const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const BACK := Color("ded895")
const INK := Color("543847")
const EDGE := Color("f4f0c0")
const FONT_LICENSE_PATH := "res://assets/fonts/Cubic_11_OFL.txt"
const ADMOB_LICENSE_PATH := "res://addons/admob/LICENSE"
const PRIVACY_URL := "https://domyweb.org/tools/frogswing/privacy/"
## 左右各留這麼寬，閃開瀏海
const SIDE := 0.1

var _scroll: ScrollContainer
var _list: VBoxContainer


func _ready() -> void:
	layer = 20
	visible = false
	var back := ColorRect.new()
	back.color = BACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.anchor_left = SIDE
	column.anchor_right = 1.0 - SIDE
	column.offset_top = 24.0
	column.offset_bottom = -36.0
	column.add_theme_constant_override("separation", 18)
	add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	_button(top, "返回").pressed.connect(hide)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	_button(top, "隱私政策").pressed.connect(func() -> void: OS.shell_open(PRIVACY_URL))

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)


func open() -> void:
	if _list == null:
		_fill()
	_scroll.scroll_vertical = 0
	show()


func _button(parent: Node, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(210, 84)
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", 36)
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, EDGE)
	parent.add_child(b)
	return b


func _fill() -> void:
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_list.add_theme_constant_override("separation", 18)
	_scroll.add_child(_list)

	_text("字型：Cubic 11（俐方體11號）", 36)
	_text(FileAccess.get_file_as_string(FONT_LICENSE_PATH), 24)
	_text("廣告外掛：Godot AdMob Plugin（Poing Studios）", 36)
	_text(FileAccess.get_file_as_string(ADMOB_LICENSE_PATH), 24)
	_text("遊戲引擎：Godot Engine", 36)
	_text(Engine.get_license_text(), 24)
	_text("Godot 用到的第三方元件", 36)
	for component in Engine.get_copyright_info():
		var lines := PackedStringArray([component["name"]])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("© " + holder)
			lines.append("License: " + part["license"])
		_text("\n".join(lines), 24)
	var licenses := Engine.get_license_info()
	for license_name: String in licenses:
		_text("%s\n\n%s" % [license_name, licenses[license_name]], 24)


func _text(text: String, font_size: int) -> void:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", INK)
	_list.add_child(l)
