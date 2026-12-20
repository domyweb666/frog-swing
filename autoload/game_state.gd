extends Node
## 跨局保留的東西：最高紀錄、總共試了幾次、標題有沒有看過。

const SAVE_PATH := "user://frog_swing.cfg"
const PIXELS_PER_METER := 100.0

var best_distance := 0.0
## 從裝好到現在總共起跳幾次
var attempts := 0
var title_shown := false
## 自動試玩時關掉，才不會蓋掉真的紀錄
var persist := true
var save_path := SAVE_PATH


func _ready() -> void:
	load_save()


func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK:
		best_distance = float(cfg.get_value("score", "best_distance", 0.0))
		attempts = int(cfg.get_value("score", "attempts", 0))


## 起跳就算一次，當下就存，玩到一半關掉也算
func count_attempt() -> void:
	attempts += 1
	_save()


## 回報這一局的距離，回傳是不是新紀錄
func submit(distance: float) -> bool:
	if distance <= best_distance:
		return false
	best_distance = distance
	_save()
	return true


func _save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("score", "best_distance", best_distance)
	cfg.set_value("score", "attempts", attempts)
	var err := cfg.save(save_path)
	if err != OK:
		push_error("紀錄存不進去：%s" % error_string(err))


static func to_meters(pixels: float) -> int:
	return int(floor(pixels / PIXELS_PER_METER))
