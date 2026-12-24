extends CanvasLayer
## 畫面上的字：距離（上方置中的大數字）、最高紀錄、時間、嘗試次數、標題、開始提示、結束面板。
## 破紀錄或拿到成就時，結束面板換成 moment.gd 的大場面。

const PX := 3.0
const LicensePage := preload("res://scripts/ui/license_page.gd")
const BadgePage := preload("res://scripts/ui/badge_page.gd")
const Moment := preload("res://scripts/ui/moment.gd")
const Achievements := preload("res://scripts/game/achievements.gd")
const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const DIGITS := preload("res://assets/art/digits.png")
const TITLE := preload("res://assets/art/title.png")
const OUTLINE := Color("543847")
const PANEL := Color("ded895")
const PANEL_EDGE := Color("f4f0c0")
## digits.png 每格多大，字元照這個順序排
const DIGIT_CELL := Vector2(14, 18)
const DIGIT_ORDER := "0123456789m"
## 字與字的間隔（像素顆數），比格子窄一點才不會太鬆
const DIGIT_STEP := 12.0
## 提示字的底離畫面底多遠；大場面的卡片比較低，字要再往下讓
const HINT_BOTTOM := 96.0
const HINT_BOTTOM_MOMENT := 45.0

var _score: Control
var _info: Label
var _title: TextureRect
var _hint: Label
var _panel: PanelContainer
var _result: Label
var _moment: Control
## 準備起跳時右上角的兩顆按鈕
var _entries: HBoxContainer
var _legal: PanelContainer
var _legal_page: CanvasLayer
var _badges: PanelContainer
var _badges_label: Label
var _badge_page: CanvasLayer

var _score_text := "0m"


func _ready() -> void:
	# 像素字不做平滑，邊才會是硬的
	var font: FontFile = FONT
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(root)

	_score = Control.new()
	_score.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_score.offset_top = 27
	_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score.draw.connect(_draw_score)
	root.add_child(_score)

	_info = _label(root, 24, Color.WHITE)
	_info.position = Vector2(36, 27)

	_title = TextureRect.new()
	_title.texture = TITLE
	_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var size := TITLE.get_size() * PX
	_title.offset_left = -size.x * 0.5
	_title.offset_right = size.x * 0.5
	_title.offset_top = 81
	_title.offset_bottom = 81 + size.y
	root.add_child(_title)

	# 大場面會把後面都蓋暗，提示字要在它上面
	_moment = Moment.new()
	_moment.hud = self
	root.add_child(_moment)

	_hint = _label(root, 36, Color.WHITE)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -230
	_hint.offset_bottom = -HINT_BOTTOM
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(_panel)
	_result = _label(_panel, 36, OUTLINE)
	_result.add_theme_constant_override("outline_size", 0)
	_result.add_theme_constant_override("line_spacing", 9)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.visible = false

	# 成就、隱私與授權的入口：只在準備起跳時出現，放右上角，離拇指最遠
	_entries = HBoxContainer.new()
	_entries.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entries.add_theme_constant_override("separation", 27)
	_entries.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_entries.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_entries.offset_right = -60
	_entries.offset_left = -60
	_entries.offset_top = 27
	root.add_child(_entries)
	_badges = _entry()
	_badges_label = _badges.get_child(0)
	_legal = _entry()
	_legal.get_child(0).text = "隱私與授權"
	_legal_page = LicensePage.new()
	add_child(_legal_page)
	_badge_page = BadgePage.new()
	add_child(_badge_page)


func _entry() -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _panel_style()
	style.content_margin_left = 21
	style.content_margin_right = 21
	style.content_margin_top = 15
	style.content_margin_bottom = 15
	box.add_theme_stylebox_override("panel", style)
	_entries.add_child(box)
	var label := _label(box, 24, OUTLINE)
	label.add_theme_constant_override("outline_size", 0)
	return box


## 米黃色面板：深色外框、裡面一圈亮邊，都是一顆像素粗
func _panel_style() -> StyleBoxTexture:
	var n := 7
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var edge := mini(mini(x, y), mini(n - 1 - x, n - 1 - y))
			img.set_pixel(x, y, OUTLINE if edge == 0 else PANEL_EDGE if edge == 1 else PANEL)
	for c in [Vector2i(0, 0), Vector2i(n - 1, 0), Vector2i(0, n - 1), Vector2i(n - 1, n - 1)]:
		img.set_pixelv(c, Color.TRANSPARENT)
	img.resize(n * int(PX), n * int(PX), Image.INTERPOLATE_NEAREST)
	var style := StyleBoxTexture.new()
	style.texture = ImageTexture.create_from_image(img)
	style.set_texture_margin_all(3 * PX)
	style.content_margin_left = 48
	style.content_margin_right = 48
	style.content_margin_top = 33
	style.content_margin_bottom = 33
	return style


func _label(parent: Node, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", 12)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _draw_score() -> void:
	var step := DIGIT_STEP * PX
	var x := roundf((_score.size.x - step * _score_text.length()) * 0.5)
	for c in _score_text:
		var i := DIGIT_ORDER.find(c)
		_score.draw_texture_rect_region(DIGITS, Rect2(Vector2(x, 0), DIGIT_CELL * PX),
			Rect2(Vector2(i * DIGIT_CELL.x, 0), DIGIT_CELL))
		x += step


## 按在「隱私與授權」上：是想看說明，不是想起跳
func is_on_legal(point: Vector2) -> bool:
	return _entries.visible and _legal.get_global_rect().grow(12.0).has_point(point)


func open_legal() -> void:
	_legal_page.open()


func is_on_badges(point: Vector2) -> bool:
	return _entries.visible and _badges.get_global_rect().grow(12.0).has_point(point)


func open_badges() -> void:
	_badge_page.open()


## 說明頁或成就頁蓋著的時候，遊戲不收任何按鍵
func is_page_open() -> bool:
	return _legal_page.visible or _badge_page.visible


func show_ready(show_title: bool) -> void:
	_entries.visible = true
	_badges_label.text = "成就 %d/%d" % [GameState.achievements.size(), Achievements.LIST.size()]
	_panel.visible = false
	_moment.close()
	_title.visible = show_title
	# 有標題時數字先收起來，免得疊在一起
	_score.visible = not show_title
	_hint.visible = true
	_hint.offset_bottom = -HINT_BOTTOM
	_hint.text = "按住起跳\n按住就黏著，放手就吐掉\n再按住黏下一個"
	# 讓到樹樁右邊，字才不會壓在樹皮上
	_hint.anchor_left = 0.34
	_hint.offset_left = 130
	update_score(0.0, GameState.best_distance, 0.0)


func show_playing() -> void:
	_entries.visible = false
	_title.visible = false
	_score.visible = true
	_hint.visible = false
	_panel.visible = false


func update_score(distance: float, best: float, time: float) -> void:
	var text := "%dm" % GameState.to_meters(distance)
	if text != _score_text:
		_score_text = text
		_score.queue_redraw()
	_info.text = "最高 %d m　%s\n嘗試 %d 次" % [GameState.to_meters(best), _clock(time), GameState.attempts]


## 沒破紀錄也沒拿到成就的一局
func show_game_over(distance: float, best: float, time: float) -> void:
	_panel.visible = true
	# 面板裡已經有這次的公尺數，上面讓給橫幅廣告
	_score.visible = false
	_result.text = "遊戲結束\n這次 %d m\n最高 %d m\n時間 %s" % [
		GameState.to_meters(distance), GameState.to_meters(best), _clock(time)]


## 破紀錄或拿到成就。got 是這一局新拿到的成就 id
func show_moment(meters: int, score: int, is_new: bool, got: Array[String]) -> void:
	_score.visible = false
	_hint.offset_bottom = -HINT_BOTTOM_MOMENT
	_moment.open(meters, score, is_new, got)


func show_retry_hint() -> void:
	_hint.visible = true
	_hint.text = "按一下再來一次"
	_hint.anchor_left = 0.0
	_hint.offset_left = 0


func _clock(time: float) -> String:
	var s := int(time)
	return "%d:%02d" % [s / 60, s % 60]
