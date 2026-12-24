extends Node
## 跨局保留的東西：最高紀錄、最高分、拿到的成就、總共試了幾次、標題有沒有看過。

const SAVE_PATH := "user://frog_swing.cfg"
const PIXELS_PER_METER := 100.0
const Achievements := preload("res://scripts/game/achievements.gd")

var best_distance := 0.0
var best_score := 0
## 拿到的成就 id
var achievements: Array[String] = []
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
		best_score = int(cfg.get_value("score", "best_score", 0))
		achievements.clear()
		var saved: Variant = cfg.get_value("score", "achievements", [])
		if saved is Array:
			_unlock(saved)
		else:
			push_error("存檔裡的成就看不懂，當作還沒拿到：%s" % saved)
		# 加成就之前就飛到過的距離，直接補給他，不跳大場面
		_unlock(Achievements.by_distance(to_meters(best_distance)))


## 起跳就算一次，當下就存，玩到一半關掉也算
func count_attempt() -> void:
	attempts += 1
	_save()


## 回報這一局的距離、分數、做到的成就，有變才存。回傳是不是新紀錄
func submit(distance: float, score := 0, done: Array[String] = []) -> bool:
	var is_new := distance > best_distance
	if _unlock(done) or is_new or score > best_score:
		best_distance = maxf(best_distance, distance)
		best_score = maxi(best_score, score)
		_save()
	return is_new


## 記下拿到的成就，不認得的和重複的不收。回傳有沒有多
func _unlock(ids: Array) -> bool:
	var before := achievements.size()
	for id: Variant in ids:
		if id is String and Achievements.has_id(id) and not achievements.has(id):
			achievements.append(id)
	return achievements.size() > before


func _save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("score", "best_distance", best_distance)
	cfg.set_value("score", "attempts", attempts)
	cfg.set_value("score", "best_score", best_score)
	cfg.set_value("score", "achievements", achievements)
	var err := cfg.save(save_path)
	if err != OK:
		push_error("紀錄存不進去：%s" % error_string(err))


static func to_meters(pixels: float) -> int:
	return int(floor(pixels / PIXELS_PER_METER))
