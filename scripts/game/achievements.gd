extends RefCounted
## 十五個成就。順序就是 badges.png 的順序，改順序要連 tools/make_badges.py 一起改。
## id 會寫進存檔，定了就不要改。

## meters：飛到幾公尺就拿到（距離類才有）。medal：牌色，0 銅、1 銀、2 金
const LIST: Array[Dictionary] = [
	{"id": "dist_10", "name": "離地了", "how": "飛到 10 m", "medal": 0, "meters": 10},
	{"id": "dist_50", "name": "抓到節奏", "how": "飛到 50 m", "medal": 0, "meters": 50},
	{"id": "dist_100", "name": "百米青蛙", "how": "飛到 100 m", "medal": 1, "meters": 100},
	{"id": "dist_200", "name": "停不下來", "how": "飛到 200 m", "medal": 1, "meters": 200},
	{"id": "dist_500", "name": "沒有落地過", "how": "飛到 500 m", "medal": 2, "meters": 500},
	{"id": "flip", "name": "翻身", "how": "空中翻一整圈", "medal": 0},
	{"id": "flip_double", "name": "頭有點暈", "how": "一次轉兩圈", "medal": 1},
	{"id": "flip_many", "name": "體操選手", "how": "一局翻 50 圈", "medal": 2},
	{"id": "graze", "name": "好險", "how": "貼著鋸齒飛過去", "medal": 0},
	{"id": "graze_five", "name": "貼著飛", "how": "一局擦過 5 顆", "medal": 1},
	{"id": "grab_30", "name": "舌頭很忙", "how": "一局黏 30 朵花", "medal": 1},
	{"id": "short_run", "name": "出師不利", "how": "不到 10 m 就掛", "medal": 0},
	{"id": "so_close", "name": "就差一點", "how": "差 3 m 沒破紀錄", "medal": 0},
	{"id": "try_100", "name": "再一次就好", "how": "總共試 100 次", "medal": 1},
	{"id": "hang_10", "name": "賴著不走", "how": "掛著盪 10 秒", "medal": 0},
]


static func has_id(id: String) -> bool:
	return LIST.any(func(a: Dictionary) -> bool: return a.id == id)


## 飛到這麼遠，距離類的該有哪些
static func by_distance(meters: int) -> Array[String]:
	var out: Array[String] = []
	for a in LIST:
		if a.has("meters") and meters >= a.meters:
			out.append(a.id)
	return out


## 這一局做到了哪些（不管以前拿過沒有）。
## tally 是這一局的 run_tally；best 是這一局之前的最高紀錄，公尺都用畫面上看到的整數。
static func done(tally: RefCounted, grabs: int, meters: int, best: int, is_new: bool, attempts: int) -> Array[String]:
	var out := by_distance(meters)
	var others := {
		"flip": tally.laps >= 1,
		"flip_double": tally.doubles >= 1,
		"flip_many": tally.laps >= 50,
		"graze": tally.grazes >= 1,
		"graze_five": tally.grazes >= 5,
		"grab_30": grabs >= 30,
		"short_run": meters < 10,
		"so_close": best > 0 and not is_new and best - meters <= 3,
		"try_100": attempts >= 100,
		"hang_10": tally.longest_hang >= 10.0,
	}
	for id: String in others:
		if others[id]:
			out.append(id)
	return out
