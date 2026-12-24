extends Node
## 存活表跑批：讓幾檔模擬玩家各玩很多局，每局寫一行，給 E:\無限難度研究\存活表工具\survival_table.py 算表。
## 用法：godot --headless --path . res://tests/sim.tscn -- out=結果.jsonl [runs=每檔局數] [seed=起始種子]
##       [table=難度表路徑] [tiers=新手,一般] [rescue=1]
## 要快就自己分 seed 開幾個行程，再把 jsonl 接起來。算表：
##   python survival_table.py 結果.jsonl --tps 120 --ramp-end <最後一行印的 ramp_end>
## 規則全部用真的：main 的流程與像素判定、frog 的物理與操作、level 的生成，這裡只是不等畫面、一格一格自己推。
## 前瞻（想要在哪一格放手、哪一格按下）用近似的圓形身體算，死不死看真的判定。
## 模擬秒不等於真人秒，只能看「這樣改有沒有變難」的方向。

const MainScene := preload("res://scenes/main/Main.tscn")
const Main := preload("res://scripts/game/game_manager.gd")
const Frog := preload("res://scripts/player/frog.gd")
const SwingPhysics := preload("res://scripts/player/swing_physics.gd")
const Obstacle := preload("res://scripts/world/obstacle.gd")

const TPS := 120
const DT := 1.0 / TPS
const CAP_SECONDS := 300
## 掛著想不到路時，隔幾格再想一次；想幾次還沒有就硬放
const RETHINK_TICKS := 40
const RETHINK_MAX := 8

## sigma：放手與按下的時機誤差（毫秒，沿用極速鳥三檔）。
## guess：落點預判誤差。想像中的飛行速度會差這個比例（常態分布的標準差），放手前估一次、放手後再估一次。
## 這個幅度沒有文獻，是假設：8% 大約等於飛 350 像素時落點差 28 像素。
const TIERS := [
	{"name": "新手", "sigma": 65.0, "guess": 0.08},
	{"name": "一般", "sigma": 38.0, "guess": 0.05},
	{"name": "高手", "sigma": 18.0, "guess": 0.02},
	{"name": "零誤差", "sigma": 0.0, "guess": 0.0},
	# 不看畫面：按住 hold 毫秒、放開 rest 毫秒，一直重複。數字是掃過一輪挑活最久的
	{"name": "閉眼打拍子", "hold": 950, "rest": 400},
	# 永遠在同一個角度放手、舌頭剩同樣長度就按。不看障礙物，但知道接點多遠，所以其實比全盲強
	# 45 度、剩 270 按跟 bot_test 的 _bot_hold 一樣。剩 230 按的變體更會活，數字在 docs/存活表-難度表第1版.md
	{"name": "閉眼固定角度放手", "angle": 45.0, "rope": 270.0},
	# 同一套固定動作，但手會抖：每次放手的角度差個幾度、按下時離接點的距離差個幾十像素（常態分布的標準差）。
	# 8 度和 40 像素大約等於新手那檔的 65 毫秒。閉著眼睛的真人比較像這一檔
	{"name": "閉眼固定角度手抖", "angle": 45.0, "rope": 270.0, "shake_deg": 8.0, "shake_px": 40.0},
	# 照生成器自己留的參考路線按放，證明每一段都過得去（預設不跑，要用 tiers= 點名）
	{"name": "參考路線", "follow": true},
]
const DEFAULT_TIERS := ["新手", "一般", "高手", "零誤差", "閉眼打拍子", "閉眼固定角度放手"]

var main: Node2D
var frog: Node2D
var level: Node2D
var t: Resource
var _rng := RandomNumberGenerator.new()

# 從 tuning 抄出來的，前瞻一局要算幾百萬步，這樣比較快
var _gravity: float
var _air: float
var _top_speed: float
var _tongue_out: float
var _tongue_in: float
var _damping: float
var _pump: float
var _keep: float

# 前瞻用的場景快照
var _saws: Array[Vector3] = []      # x, y, 上下飄多少
var _spikes: Array[Vector2] = []    # x, 頂端 y
var _margin := 0.0
## 選窗口裡的哪個位置，0.5 是正中間
var _aim := 0.5
var _step := 3
var _died_swinging := false


func _ready() -> void:
	var opt := {"out": "user://sim.jsonl", "runs": "200", "seed": "50001", "table": "", "tiers": ",".join(DEFAULT_TIERS), "rescue": "1"}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() != 2:
			_fail("看不懂參數 %s" % arg)
			return
		opt[pair[0]] = pair[1]
	GameState.persist = false
	main = MainScene.instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	frog = main.frog
	level = main.level
	t = main.tuning
	_gravity = t.gravity
	_air = t.air_resistance
	_top_speed = t.max_forward_speed
	_tongue_out = t.tongue_extension_speed
	_tongue_in = t.tongue_retraction_speed
	_damping = t.swing_damping
	_pump = t.swing_pump_accel
	_keep = t.attach_speed_keep
	if opt.table != "" and not level.difficulty.load_file(opt.table):
		_fail("難度表讀不進來：%s" % level.difficulty.error)
		return
	var file := FileAccess.open(opt.out, FileAccess.WRITE)
	if file == null:
		_fail("寫不了 %s" % opt.out)
		return
	var total := 0
	for wanted: String in opt.tiers.split(","):
		var tier := _tier(wanted)
		if tier.is_empty():
			_fail("沒有這一檔：%s" % wanted)
			return
		for n in int(opt.runs):
			var run_seed := int(opt.seed) + n
			var result := _play(tier, run_seed)
			var row := {
				"tier": tier.name, "seed": run_seed, "ticks": result.ticks, "score": result.anchor,
				"alive": result.alive, "cause": _cause(result.alive), "meters": GameState.to_meters(main.distance), "stuck": result.stuck,
				"moves": level.route_moves, "tight": level.route_tight,
				"last": [level.route_log[result.anchor].z, level.route_log[maxi(result.anchor - 1, 0)].z, roundi(frog.swing.anchor.y), roundi(frog.swing.length)], "failures": level.route_failures,
				"grabs": frog.grab_count, "laps": main.tally.laps, "singles": main.tally.singles, "doubles": main.tally.doubles, "grazes": main.tally.grazes,
				"hang": main.tally.longest_hang, "points": main.tally.points(GameState.to_meters(main.distance)), "saw_gaps": main.tally._closest.values(),
			}
			if not result.alive and tier.get("sigma", -1.0) == 0.0 and opt.rescue == "1":
				row["rescue"] = _rescue(tier, run_seed, result)
			file.store_line(JSON.stringify(row))
			total += 1
	file.close()
	print("SIM OK runs=%d ramp_end=%d out=%s" % [total, level.difficulty.ramp_end(), opt.out])
	get_tree().quit()


func _fail(why: String) -> void:
	print("SIM FAILED ", why)
	get_tree().quit(1)


## 名字可以帶參數試別的數字，例如「閉眼固定角度放手:35:250」「閉眼打拍子:800:350」
func _tier(wanted: String) -> Dictionary:
	var parts := wanted.split(":")
	for tier: Dictionary in TIERS:
		if tier.name != parts[0]:
			continue
		var made := tier.duplicate()
		made.name = wanted
		if parts.size() == 3 and tier.has("angle"):
			made.angle = float(parts[1])
			made.rope = float(parts[2])
		elif parts.size() == 3 and tier.has("hold"):
			made.hold = int(parts[1])
			made.rest = int(parts[2])
		return made
	return {}


## 推真的遊戲一格，順序跟引擎一樣：流程與判定 → 障礙物 → 青蛙
func _tick() -> void:
	main._physics_process(DT)
	for o in level.obstacles:
		o._physics_process(DT)
	frog._physics_process(DT)


func _press() -> void:
	main._last_tap_frame = -1
	main.handle_press()


## 玩一局。past 是「先照這份按放紀錄重播到黏住第 resume_at 個接點，之後才自己想」，救援搜尋用的。
func _play(tier: Dictionary, run_seed: int, past: Array = [], resume_at := -1, stop_at := -1) -> Dictionary:
	level.seed_value = run_seed
	main.restart()
	_rng.seed = run_seed * 7919 + 13
	var actions: Array = []
	var tick := 0
	var past_i := 0
	var grabs := 0
	var since := 0              # 黏住或放手之後過幾格
	var release_at := -1
	var press_at := -1
	var rethink := 0
	var stuck := 0
	var was_swinging := false
	var shake_angle := 0.0
	var shake_rope := 0.0
	_press()
	while main.phase == Main.Phase.PLAYING and tick < CAP_SECONDS * TPS:
		var swinging: bool = frog.state == Frog.PlayerState.SWINGING
		var replaying: bool = frog.last_index < resume_at
		if replaying:
			while past_i < past.size() and past[past_i][0] == tick:
				if past[past_i][1]:
					_press()
				else:
					main.handle_lift()
				actions.append(past[past_i])
				past_i += 1
		if frog.grab_count != grabs:
			grabs = frog.grab_count
			since = 0
			rethink = 0
			release_at = -1
			press_at = -1
			shake_angle = _rng.randfn(0.0, 1.0) * tier.get("shake_deg", 0.0)
			shake_rope = _rng.randfn(0.0, 1.0) * tier.get("shake_px", 0.0)
			if stop_at >= 0 and frog.last_index >= stop_at:
				break
		var lift := false
		var press := false
		if not replaying:
			if tier.has("follow"):
				var step: Vector3i = level.route_log[maxi(frog.last_index, 0)]
				lift = swinging and since == step.x
				press = not swinging and not frog.holding and since == step.y
			elif tier.has("hold"):
				var beat: int = tick % int((tier.hold + tier.rest) * TPS / 1000.0)
				lift = beat == int(tier.hold * TPS / 1000.0)
				press = beat == 0 and tick > 0
			elif tier.has("angle"):
				lift = swinging and frog.swing.taut and frog.swing.omega > 0.0 and frog.swing.theta >= deg_to_rad(tier.angle + shake_angle)
				if frog.state == Frog.PlayerState.FLYING and not frog.auto_grab_pending:
					var next: Node2D = frog.next_target()
					press = frog.can_reach(next) and (next.global_position.distance_to(frog.global_position) <= tier.rope + shake_rope or frog.velocity.y > 150.0)
			elif swinging:
				if release_at < 0 or since == rethink:
					var plan := _plan_release(_guess(tier))
					if plan >= 0:
						release_at = since + maxi(1, plan + _slip(tier))
						rethink = -1
					elif release_at < 0 and since >= rethink:
						rethink = since + RETHINK_TICKS
						if since >= RETHINK_TICKS * RETHINK_MAX:
							stuck += 1
							release_at = since + _tick_at_angle(45.0) + _slip(tier)
							rethink = -1
				lift = release_at >= 0 and since >= release_at
			elif press_at >= 0:
				press = not frog.holding and since >= press_at
			if lift:
				main.handle_lift()
				actions.append([tick, false])
				since = 0
				if tier.has("sigma"):
					press_at = maxi(6, _plan_press(_guess(tier)) + _slip(tier))
			elif press:
				_press()
				actions.append([tick, true])
		if was_swinging and not swinging and replaying:
			since = 0
		was_swinging = swinging
		_died_swinging = frog.state == Frog.PlayerState.SWINGING
		_tick()
		tick += 1
		since += 1
	return {"ticks": tick, "alive": main.phase == Main.Phase.PLAYING, "anchor": maxi(frog.last_index, 0), "stuck": stuck, "actions": actions}


## 怎麼死的：掛著還是飛著、撞到什麼
func _cause(alive: bool) -> String:
	if alive:
		return ""
	var what := "荊棘"
	var near := 115.0
	for o in level.obstacles:
		if o.kind == Obstacle.Kind.SAW and o.position.distance_to(frog.position) < near:
			near = o.position.distance_to(frog.position)
			what = "上鋸齒" if o.get_meta("where") == "top" else "下鋸齒"
			what = ("前面" if o.position.x > frog.swing.anchor.x else "後面") + what
		elif o.kind == Obstacle.Kind.SPIKE and absf(o.position.x - frog.position.x) < 100.0 and frog.position.y > o.position.y - o.size - 70.0:
			what = "地刺"
	return ("掛著%s" % ("往前" if frog.swing.omega > 0.0 else "往後") if _died_swinging else "飛著") + what


func _slip(tier: Dictionary) -> int:
	return roundi(_rng.randfn(0.0, 1.0) * tier.sigma * TPS / 1000.0)


func _guess(tier: Dictionary) -> float:
	return 1.0 + _rng.randfn(0.0, 1.0) * tier.guess


## 零誤差死掉時，退回前幾個接點用更密的搜尋再找一次路（一樣在真的遊戲裡玩過去）。
## 回傳從前面第幾個接點開始找得到路；0 代表都找不到，這一段就真的可疑。
func _rescue(tier: Dictionary, run_seed: int, died: Dictionary) -> int:
	var found := 0
	_step = 1
	for back in [0, 1, 2, 3]:
		var from: int = died.anchor - back
		if from < 0:
			break
		for margin: float in [0.0, 8.0, 16.0, -8.0]:
			for aim: float in [0.5, 0.25, 0.75]:
				_margin = margin
				_aim = aim
				var again := _play(tier, run_seed, died.actions, from, died.anchor + 3)
				if again.anchor >= died.anchor + 3:
					found = back + 1
					break
			if found > 0:
				break
		if found > 0:
			break
	_step = 3
	_margin = 0.0
	_aim = 0.5
	return found


# ---- 前瞻 ----

func _look() -> void:
	_saws.clear()
	_spikes.clear()
	var x: float = frog.position.x
	for o in level.obstacles:
		if o.position.x < x - 450.0 or o.position.x > x + 1300.0:
			continue
		if o.kind == Obstacle.Kind.SAW:
			_saws.append(Vector3(o.position.x, o._base_y, o.bob_amp))
		else:
			_spikes.append(Vector2(o.position.x, o.position.y - o.size))


## 飛著的青蛙中心在 p 會不會撞到
func _blocked(p: Vector2) -> bool:
	return _hits(p, 50.0 + _margin, 50.0 + _margin)


## 掛在 anchor 下面的青蛙會不會撞到。身體沿著舌頭的方向，腿往外垂，圓心往外挪一點
func _blocked_hanging(p: Vector2, anchor: Vector2) -> bool:
	return _hits(p + (p - anchor).normalized() * 12.0, 50.0 + _margin, 50.0 + _margin)


func _hits(p: Vector2, body: float, legs: float) -> bool:
	if p.y + legs > 660.0:
		return true
	var reach := 34.0 + body
	for s in _saws:
		var dx := absf(p.x - s.x)
		if dx < reach:
			var dy := maxf(absf(p.y - s.y) - s.z, 0.0)
			if dx * dx + dy * dy < reach * reach:
				return true
	for s in _spikes:
		if absf(p.x - s.x) < 22.0 + body and p.y + legs > s.y:
			return true
	return false


## 想好再過幾格放手。回傳 -1 代表這一段時間裡看不到路。speed：估的飛行速度是真的幾倍
func _plan_release(speed: float) -> int:
	_look()
	var next: Node2D = frog.next_target()
	if next == null:
		return -1
	var after: Vector2 = next.position
	var swing: SwingPhysics = level._ref_copy(frog.swing)
	var tongue: int = ceili(swing.length / (_tongue_in * DT)) + 1
	var best := -1.0
	var pick := -1
	var run_from := -1
	var run_sum := 0.0
	var last := 300 / _step
	for i in range(1, last + 1):
		var blocked := false
		for k in _step:
			swing.step(DT, _gravity, _damping, _pump, _top_speed)
		var p := swing.get_position()
		blocked = _blocked_hanging(p, swing.anchor)
		var v := swing.get_velocity()
		var room := 0
		if not blocked and v.x > 100.0 and p.x > swing.anchor.x - 40.0:
			room = _flight_room(p, v * speed, after, tongue)
		if room >= 8 and i < last:
			if run_from < 0:
				run_from = i
				run_sum = 0.0
			run_sum += room
		elif run_from >= 0:
			# 一段連續放得了手的時間結束：寬的、早的優先
			var width := i - run_from
			var score: float = minf(width * _step, 40.0) + minf(run_sum / width, 40.0) * 0.5 - run_from * _step * 0.03
			if score > best:
				best = score
				pick = roundi(lerpf(run_from, i - 1, _aim)) * _step
			run_from = -1
		if blocked:
			break
	return pick


## 從這裡放手飛出去，按下的時機有幾格可以選（最長的連續一段）
func _flight_room(p: Vector2, v: Vector2, target: Vector2, tongue: int) -> int:
	var run := 0
	var best := 0
	var i := 0
	while i < 130:
		i += 4
		v.y += _gravity * DT * 4.0
		v *= 1.0 - _air * DT * 4.0
		v.x = minf(v.x, _top_speed)
		p.x += v.x * DT * 4.0
		p.y += v.y * DT * 4.0 - _gravity * DT * DT * 6.0
		if _blocked(p) or p.x > target.x + 250.0:
			break
		if i >= tongue and _catches(p, v, target):
			run += 4
			best = maxi(best, run)
		else:
			run = 0
	return best


## 放手那一刻（或飛行中）想好再過幾格按下
func _plan_press(speed: float) -> int:
	_look()
	var next: Node2D = frog.next_target()
	if next == null:
		return 30
	var target: Vector2 = next.position
	var p: Vector2 = frog.position
	var v: Vector2 = frog.velocity * speed
	var tongue: int = ceili(frog.tongue.length / (_tongue_in * DT)) + 1
	var beyond := _anchor_after(next)
	var run_from := -1
	var run_sum := 0.0
	var best := 0.0
	var pick := -1
	# 沒有穩的時機可按：等到離接點最近、舌頭最短的那一刻再賭一把
	var fallback := 1
	var nearest := INF
	var gone := false
	for i in range(1, 160):
		v.y += _gravity * DT
		v *= 1.0 - _air * DT
		v.x = minf(v.x, _top_speed)
		p += v * DT
		if i % _step != 0:
			continue
		var hit := _blocked(p)
		gone = gone or hit
		var reach := p.distance_to(target)
		if not gone and i >= tongue and reach > 95.0 and reach < nearest:
			nearest = reach
			fallback = i
		var ok: bool = i >= tongue and not hit and _catches(p, v, target)
		if ok:
			if run_from < 0:
				run_from = i
				run_sum = 0.0
			run_sum += 0.15 + (_onward(p, v, target, beyond) if beyond != Vector2.ZERO else 1.0)
		elif run_from >= 0:
			# 這一段按得到的時間有多寬、按完之後下一段好不好走，加起來挑最好的
			if run_sum > best:
				best = run_sum
				pick = roundi(lerpf(run_from, i - _step, _aim))
			run_from = -1
	return pick if pick >= 0 else fallback


## next 的再下一個接點，還沒生出來就回傳零
func _anchor_after(next: Node2D) -> Vector2:
	for a in main.anchors.active:
		if a.index == next.index + 1:
			return a.position
	return Vector2.ZERO


## 在 (p, v) 黏住 target 之後，往前盪的那一趟有多少比例的時間放得了手、飛得到 beyond 附近。0 到 1
func _onward(p: Vector2, v: Vector2, target: Vector2, beyond: Vector2) -> float:
	var swing := SwingPhysics.new()
	swing.attach(target, p, v, _keep)
	var good := 0
	for i in 150:
		swing.step(DT, _gravity, _damping, _pump, _top_speed)
		var at := swing.get_position()
		if i % 5 != 0:
			continue
		if _blocked_hanging(at, target):
			break
		if swing.taut and swing.theta > 0.0 and swing.omega <= 0.0:
			break
		var out := swing.get_velocity()
		if out.x > 100.0 and at.x > target.x - 40.0 and _flies_near(at, out, beyond):
			good += 1
	return minf(good / 8.0, 1.0)


func _flies_near(p: Vector2, v: Vector2, target: Vector2) -> bool:
	for i in 26:
		v.y += _gravity * DT * 5.0
		p += v * DT * 5.0
		if _blocked(p):
			return false
		if target.x - p.x < 200.0 and p.y > target.y + 40.0 and p.distance_to(target) < 280.0:
			return true
	return false


## 在 (p, v) 吐舌黏 target，之後盪得過去、盪得夠高、路上沒東西
func _catches(p: Vector2, v: Vector2, target: Vector2) -> bool:
	var d := p - target
	var dist := d.length()
	if dist > 425.0 or dist < 95.0 or d.y < -0.2 * absf(d.x) or p.x > target.x + 110.0:
		return false
	# 舌頭伸出去的兩三格
	var wait := dist / _tongue_out
	p += v * wait
	v.y += _gravity * wait
	d = p - target
	var rope := d.length()
	if target.y + rope + 62.0 + _margin > 660.0 and d.x < 60.0:
		return false
	var h := DT * 2.0
	var steps := 0
	var speed := 0.0
	# 朝著接點飛：舌頭是鬆的，先照原本的速度飛到拉直
	while v.dot(d) < 0.0 or d.length() < rope - 0.5:
		v.y += _gravity * h
		p += v * h
		d = p - target
		steps += 1
		if steps > 60 or _blocked_hanging(p, target):
			return false
	var theta := atan2(d.x, d.y)
	var along := v.x * cos(theta) - v.y * sin(theta)
	if along <= 0.0 or theta > 0.6:
		return false
	speed = lerpf(along, v.length(), _keep)
	var omega := speed / rope
	while theta < 0.95:
		var alpha := -(_gravity / rope) * sin(theta) - _damping * omega
		if omega * rope < _top_speed:
			alpha += _pump / rope
		omega += alpha * h
		theta += omega * h
		steps += 1
		if omega <= 0.0 or steps > 140 or rope * omega * omega + _gravity * cos(theta) < 0.0:
			return false
		if _blocked_hanging(target + Vector2(sin(theta), cos(theta)) * rope, target):
			return false
	return omega * rope > 250.0


func _tick_at_angle(degrees: float) -> int:
	var swing: SwingPhysics = level._ref_copy(frog.swing)
	for i in 360:
		swing.step(DT, _gravity, _damping, _pump, _top_speed)
		if swing.taut and swing.omega > 0.0 and swing.theta >= deg_to_rad(degrees):
			return i + 1
	return 1
