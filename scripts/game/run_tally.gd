extends RefCounted
## 這一局的計數：翻了幾圈、擦過幾顆鋸齒、同一朵花掛了多久，還有換算成幾分。只記，不影響遊戲。

const Frog := preload("res://scripts/player/frog.gd")
const Obstacle := preload("res://scripts/world/obstacle.gd")

const POINTS_METER := 10
const POINTS_LAP := 50
const POINTS_DOUBLE := 120
const POINTS_GRAZE := 30
## 青蛙輪廓離鋸齒邊緣多近算擦過（像素）。30 是模擬玩家跑出來的：一般那檔大約 17 秒擦過一顆
const GRAZE_GAP := 30.0

## 總共翻了幾圈
var laps := 0
## 只轉一圈的飛行、轉兩圈以上的飛行各幾次
var singles := 0
var doubles := 0
var grazes := 0
var longest_hang := 0.0

var _hang := 0.0
## 每顆鋸齒靠到多近、哪些已經離開。鋸齒的節點會回收再用，所以拿 x 當名字（鋸齒只會上下飄）
var _closest := {}
var _left := {}


## 一次飛行翻完了幾圈
func add_laps(count: int) -> void:
	laps += count
	if count >= 2:
		doubles += 1
	else:
		singles += 1


## 每格一次，確定還活著才叫
func step(dt: float, frog: Node2D, obstacles: Array) -> void:
	_hang = _hang + dt if frog.state == Frog.PlayerState.SWINGING else 0.0
	longest_hang = maxf(longest_hang, _hang)
	for o in obstacles:
		if o.kind != Obstacle.Kind.SAW:
			continue
		var x: float = o.position.x
		if _left.has(x):
			continue
		if o.is_near(frog.global_position, Frog.REACH):
			_closest[x] = minf(_closest.get(x, INF), _gap(frog, o))
		elif _closest.get(x, INF) <= GRAZE_GAP:
			# 離開了還活著才算，同一顆不算第二次
			_left[x] = true
			grazes += 1


func _gap(frog: Node2D, saw: Node2D) -> float:
	var near := INF
	for p: Vector2 in frog.outline_points():
		near = minf(near, p.distance_squared_to(saw.global_position))
	return sqrt(near) - saw.size


func points(meters: int) -> int:
	return meters * POINTS_METER + singles * POINTS_LAP + doubles * POINTS_DOUBLE + grazes * POINTS_GRAZE
