extends CanvasLayer
## 畫面上的字：距離、最高紀錄、時間、開始提示、結束面板。

## 玩家點了右上角的操作切換鈕
signal mode_toggle_requested

var _distance: Label
var _info: Label
var _title: Label
var _hint: Label
var _panel: PanelContainer
var _result: Label
var _mode_panel: PanelContainer
var _mode: Label


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_distance = _label(root, 64, Color.WHITE)
	_distance.position = Vector2(36, 20)
	_info = _label(root, 24, Color(1, 1, 1, 0.9))
	_info.position = Vector2(40, 100)

	_title = _label(root, 96, Color.WHITE)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 110
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.text = "青蛙擺盪"

	_hint = _label(root, 34, Color.WHITE)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -230
	_hint.offset_bottom = -110
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	# 右上角的操作切換鈕（只在準備畫面出現；點擊由 Main 判斷）
	_mode_panel = PanelContainer.new()
	_mode_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mode_style := StyleBoxFlat.new()
	mode_style.bg_color = Color(0.1, 0.2, 0.15, 0.8)
	mode_style.set_corner_radius_all(18)
	mode_style.set_content_margin_all(16)
	_mode_panel.add_theme_stylebox_override("panel", mode_style)
	_mode_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_mode_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_mode_panel.position += Vector2(-24, 24)
	root.add_child(_mode_panel)
	_mode = _label(_mode_panel, 26, Color.WHITE)
	_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.2, 0.15, 0.88)
	style.set_corner_radius_all(28)
	style.set_content_margin_all(40)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(_panel)
	_result = _label(_panel, 40, Color.WHITE)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.visible = false


## 切換鈕的點擊在這裡收（這一層不受鏡頭位移影響），收到就不再往下傳，才不會同時起跳
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and mode_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
		mode_toggle_requested.emit()


func _label(parent: Node, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.25, 0.2))
	l.add_theme_constant_override("outline_size", maxi(size / 6, 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 開始畫面的操作提示，由 Main 依操作模式設定
var hint_text := "點一下起跳"
var mode_text := ""


## 切換鈕在畫面上的範圍（沒顯示時是空的）
func mode_rect() -> Rect2:
	if not _mode_panel.visible:
		return Rect2()
	return _mode_panel.get_global_rect().grow(12.0)


func show_ready(show_title: bool) -> void:
	_panel.visible = false
	_title.visible = show_title
	_hint.visible = true
	_hint.text = hint_text
	_mode.text = mode_text
	_mode_panel.visible = mode_text != ""
	update_score(0.0, GameState.best_distance, 0.0)


func show_playing() -> void:
	_mode_panel.visible = false
	_title.visible = false
	_hint.visible = false
	_panel.visible = false


func update_score(distance: float, best: float, time: float) -> void:
	_distance.text = "%d m" % GameState.to_meters(distance)
	_info.text = "最高 %d m　%s" % [GameState.to_meters(best), _clock(time)]


func show_game_over(distance: float, best: float, is_new: bool, time: float) -> void:
	_panel.visible = true
	var head := "新紀錄！" if is_new else "遊戲結束"
	_result.text = "%s\n\n這次 %d m\n最高 %d m\n時間 %s" % [
		head, GameState.to_meters(distance), GameState.to_meters(best), _clock(time)]


func show_retry_hint() -> void:
	_hint.visible = true
	_hint.text = "點一下再來一次"


func _clock(time: float) -> String:
	var s := int(time)
	return "%d:%02d" % [s / 60, s % 60]
