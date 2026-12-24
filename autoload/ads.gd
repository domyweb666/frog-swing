extends CanvasLayer
## 橫幅廣告：只在死掉的畫面出現，放正上方。
## iPhone 上是 AdMob 的真橫幅，電腦上畫假橫幅，用來看位置和收放時機。
## 沒網路、沒載到都當成沒有廣告，遊戲不等它。
## 規劃在 docs/廣告規劃.md。

## 320×50 點的橫幅，以高 393 點的 iPhone 換算成畫面單位
const BANNER_SIZE := Vector2(586, 92)
## 橫幅左右和下面這麼寬的範圍也不算「再來一次」
const GUARD := 60.0
const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const INK := Color("543847")
const PAPER := Color("f5f5f5")

## 2026-12-24 起是正式廣告。試玩時不要點，點自己的廣告 AdMob 帳號可能被停權。
## App ID 在 project.godot 的 admob/general/ios/app_id，兩個要一起換
const BANNER_UNIT_ID := "ca-app-pub-7643759977011671/1910317073"
## 橫幅的大小，單位是 iPhone 的點
const AD_POINTS := Vector2(320, 50)
## 沒載到時，隔這麼久才准再要一次
const RETRY_MS := 30000

## 有沒有廣告可以放。假橫幅不准出現在正式版，所以正式版要等真的載到
var loaded := OS.is_debug_build()

var _banner: Panel
var _ad: AdView
var _is_wanted := false
var _is_loading := false
var _request_ms := 0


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

	if OS.has_feature("ios"):
		loaded = false
		var listener := OnInitializationCompleteListener.new()
		listener.on_initialization_complete = _on_initialized
		MobileAds.initialize(listener)


func _on_initialized(_status: InitializationStatus) -> void:
	# 青蛙和像素風容易吸引小孩，廣告內容只收最保守那級
	var config := RequestConfiguration.new()
	config.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_G
	MobileAds.set_request_configuration(config)
	_ad = AdView.new(BANNER_UNIT_ID, AdSize.BANNER, AdPosition.TOP)
	_ad.ad_listener.on_ad_loaded = _on_loaded
	_ad.ad_listener.on_ad_failed_to_load = _on_load_failed
	_ad.hide()
	_request()


func _request() -> void:
	if _ad == null or loaded or _is_loading:
		return
	_is_loading = true
	_request_ms = Time.get_ticks_msec()
	var request := AdRequest.new()
	# 只要非個人化廣告，不跳「允許追蹤」
	request.extras = {"npa": "1"}
	_ad.load_ad(request)


## 外掛載好會自己顯示，自動換下一則時也會再進來；玩家可能正在飛，要馬上收掉
func _on_loaded() -> void:
	_is_loading = false
	loaded = true
	if _is_wanted:
		_ad.show()
	else:
		_ad.hide()


func _on_load_failed(error: LoadAdError) -> void:
	_is_loading = false
	push_warning("橫幅沒載到：%s" % ("沒有說明" if error == null else error.message))


## 沒有廣告就什麼都不做，遊戲不等它
func show_banner() -> void:
	_is_wanted = true
	if _ad == null:
		_banner.visible = loaded
	elif loaded:
		_ad.show()


func hide_banner() -> void:
	_is_wanted = false
	_banner.visible = false
	if _ad == null:
		return
	_ad.hide()
	if Time.get_ticks_msec() - _request_ms >= RETRY_MS:
		_request()


func is_banner_visible() -> bool:
	return _banner.visible if _ad == null else _is_wanted and loaded


func banner_rect() -> Rect2:
	if _ad == null:
		return _banner.get_global_rect()
	# 真橫幅由系統畫，照這支手機的點數換算成畫面單位
	var view := get_viewport().get_visible_rect().size
	var height_points := DisplayServer.window_get_size().y / DisplayServer.screen_get_scale()
	var size := AD_POINTS * view.y / height_points
	return Rect2(Vector2((view.x - size.x) * 0.5, 0.0), size)


## 按在橫幅上或旁邊：是想點廣告，不是想再來一次
func blocks(point: Vector2) -> bool:
	return is_banner_visible() and banner_rect().grow(GUARD).has_point(point)
