extends Node
## 跨局保留的東西：最高紀錄、標題有沒有看過。

const SAVE_PATH := "user://frog_swing.cfg"
const PIXELS_PER_METER := 100.0

var best_distance := 0.0
var title_shown := false
## 自動試玩時關掉，才不會蓋掉真的紀錄
var persist := true


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_distance = float(cfg.get_value("score", "best_distance", 0.0))


## 回報這一局的距離，回傳是不是新紀錄
func submit(distance: float) -> bool:
	if distance <= best_distance:
		return false
	best_distance = distance
	if persist:
		var cfg := ConfigFile.new()
		cfg.set_value("score", "best_distance", best_distance)
		cfg.save(SAVE_PATH)
	return true


static func to_meters(pixels: float) -> int:
	return int(floor(pixels / PIXELS_PER_METER))
