extends RefCounted
## 難度表：每顆旋鈕是一串 [第幾個接點, 值, 第幾個接點, 值, ...]，中間直線內插，超過最後一點持平。
## 做法來自 E:\無限難度研究：點照倍數排、最後一點放在硬界線上。
## 第 2 版起開局不難：前幾段不放障礙物、窗口放到最寬，讓新手先學會盪和黏，之後才收緊。
## 進度只看「第幾個接點」，不看時間、距離和玩家的狀態，所以同一個種子一定是同一關。
## 表上任何一點超出硬界線，整份不讀，大聲報錯並改用內建的 DEFAULT。

const PATH := "res://data/difficulty.json"

## 硬界線 [最小, 最大]，寫死在程式裡，難度表不能越過。改這裡之前要重跑 tests/sim.tscn。
const LIMITS := {
	"gap_min_px": [400, 640],          # 相鄰接點水平間距，舌頭最長 430，再遠就飛不到
	"gap_max_px": [400, 640],
	"height_step_px": [25, 150],       # 相鄰接點高度差上限
	"anchor_low_px": [230, 320],       # 接點最低可以到哪（y，越大越低）。越低舌頭能用的長度越短，按下的時機越窄
	"trap_permille": [0, 1000],        # 45 度放手一定撞鋸齒的段落，千分比（多半在上方）
	"saw_extra_permille": [0, 900],    # 參考路線的另一側多一顆鋸齒的千分比（多半在下方）
	"spike_permille": [0, 900],        # 地刺
	"saw_clearance_px": [100, 200],    # 鋸齒中心離參考路線多遠。鋸齒半徑 34 加青蛙伸腿最遠 66，低於 100 就可能真的沒路
	"spike_rope_px": [280, 430],       # 地刺頂端離接點多遠（舌頭比這個長就會掃到）
	"saw_bob_px": [0, 40],             # 鋸齒上下飄的幅度
	"route_spread_deg": [0, 30],       # 參考路線的放手角度在 45 度上下差多少：越大，每一段的正解越不一樣
	"window_ms": [60, 300],            # 放手或按下從最早到最晚多寬都還過得去（障礙物貼著這個範圍放），主要的難度旋鈕
}

## 讀不到 data/difficulty.json 時用的備份，內容要跟它一樣（tests/bot_test.gd 會比對）
const DEFAULT := {
	"window_ms": [0, 300, 4, 280, 10, 220, 20, 170, 40, 130, 100, 95, 250, 72, 1000, 60],
	"trap_permille": [0, 0, 5, 0, 8, 250, 14, 450, 25, 600, 60, 750, 250, 950, 1000, 1000],
	"saw_extra_permille": [0, 0, 2, 0, 4, 450, 10, 400, 20, 350, 40, 350, 100, 400, 250, 560, 1000, 800],
	"spike_permille": [0, 0, 4, 0, 10, 150, 20, 250, 40, 360, 100, 530, 250, 670, 1000, 800],
	"gap_min_px": [0, 410, 10, 430, 20, 445, 40, 465, 100, 480, 250, 500, 1000, 520],
	"gap_max_px": [0, 470, 10, 510, 20, 545, 40, 580, 100, 600, 250, 620, 1000, 640],
	"height_step_px": [0, 35, 10, 55, 20, 80, 40, 105, 100, 120, 250, 135, 1000, 150],
	"anchor_low_px": [0, 240, 10, 260, 20, 280, 40, 300, 100, 320],
	"spike_rope_px": [0, 420, 10, 390, 20, 360, 40, 335, 100, 320, 250, 300, 1000, 280],
	"saw_clearance_px": [0, 100],
	"saw_bob_px": [0, 0, 10, 0, 20, 6, 40, 12, 100, 19, 250, 28, 1000, 40],
	"route_spread_deg": [0, 6, 4, 8, 10, 16, 20, 24, 40, 30],
}

var knobs: Dictionary = DEFAULT.duplicate(true)
var error := ""


func load_file(path := PATH) -> bool:
	error = _read(path)
	if error != "":
		push_error("難度表 %s 不能用：%s，改用內建的表" % [path, error])
		knobs = DEFAULT.duplicate(true)
		return false
	return true


func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "找不到檔案"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed.get("knobs") is Dictionary):
		return "格式不對，要有 knobs"
	var problem := check(parsed["knobs"])
	if problem == "":
		knobs = parsed["knobs"]
	return problem


## 檢查一份旋鈕表，沒問題回傳空字串，有問題回傳原因
static func check(table: Dictionary) -> String:
	for knob: String in table:
		if not LIMITS.has(knob):
			return "不認得 %s" % knob
	for knob: String in LIMITS:
		if not (table.get(knob) is Array):
			return "少了 %s" % knob
		var points: Array = table[knob]
		for p: Variant in points:
			if not (p is float or p is int):
				return "%s 裡有不是數字的東西" % knob
		if points.size() < 2 or points.size() % 2 != 0 or float(points[0]) != 0.0:
			return "%s 要成對，而且從第 0 個接點開始" % knob
		for i in range(0, points.size(), 2):
			if i > 0 and float(points[i]) <= float(points[i - 2]):
				return "%s 的接點編號要越來越大" % knob
			var v := float(points[i + 1])
			if v < LIMITS[knob][0] or v > LIMITS[knob][1]:
				return "%s 在第 %d 個接點是 %d，超出界線 %d～%d" % [knob, points[i], v, LIMITS[knob][0], LIMITS[knob][1]]
	for points: Array in [table["gap_min_px"], table["gap_max_px"]]:
		for i in range(0, points.size(), 2):
			if _lookup(table["gap_min_px"], points[i]) > _lookup(table["gap_max_px"], points[i]):
				return "第 %d 個接點的最小間距比最大間距還大" % points[i]
	return ""


## 某顆旋鈕在第 index 個接點的值
func value(knob: String, index: int) -> float:
	return _lookup(knobs[knob], index)


static func _lookup(points: Array, at: float) -> float:
	var last := points.size() - 2
	if at >= float(points[last]):
		return float(points[last + 1])
	for i in range(0, last, 2):
		var from := float(points[i])
		var to := float(points[i + 2])
		if at < to:
			return lerpf(float(points[i + 1]), float(points[i + 3]), (at - from) / (to - from))
	return float(points[last + 1])


## 難度表最後一點在第幾個接點
func ramp_end() -> int:
	var end := 0
	for knob: String in knobs:
		var points: Array = knobs[knob]
		end = maxi(end, int(points[points.size() - 2]))
	return end
