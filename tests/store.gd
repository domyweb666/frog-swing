extends "res://tests/bot_test.gd"
## App Store 商店截圖的原圖：把真的遊戲放進高解析度的小視窗，機器人照路線飛，到指定的那一格拍下來。
## 標題是 tools/store/make_store_shots.py 再疊上去的。
## 用法：godot --path . --fixed-fps 120 --audio-driver Dummy --resolution 320x180 res://tests/store.tscn -- <輸出資料夾> [只拍哪一張，或 scan=種子,種子]
## scan 不拍照，只列出青蛙離鋸齒、地刺很近的那幾格，用來挑畫面；挑好的寫進 SHOTS。

## 名稱: [種子, 起跳後第幾格]，一秒 120 格
const SHOTS := {
	"swing": [33, 540],
	"saws": [101, 1477],
	"flip": [11, 360],
	"thorns": [55, 1530],
	"over": [97, 2454],
}
## 拍大場面之前假裝玩到這裡：最高 64 m、這些成就拿過了，這一局飛到 102 m、擦過一顆鋸齒
const OVER_BEST := 6400.0
const OVER_TRIES := 37
const OVER_HAD: Array[String] = ["dist_10", "dist_50", "flip", "flip_double", "flip_ten", "short_run", "so_close"]
const UNITS := Vector2i(1564, 720)
const SCALE := 2

var view: SubViewport
var out_dir := ""


func _ready() -> void:
	GameState.persist = false
	GameState.best_distance = 0.0
	GameState.attempts = 0
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	view = SubViewport.new()
	view.size = UNITS * SCALE
	view.size_2d_override = UNITS
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	main = MainScene.instantiate()
	view.add_child(main)
	t = main.tuning
	await get_tree().physics_frame
	var pick := args[1] if args.size() > 1 else ""
	if pick.begins_with("scan="):
		for s in pick.trim_prefix("scan=").split(","):
			await _play(int(s), {}, 22.0)
	else:
		for shot_name: String in SHOTS:
			if pick in ["", shot_name]:
				await _play(SHOTS[shot_name][0], {SHOTS[shot_name][1]: shot_name}, 60.0)
	get_tree().quit()


func _play(s: int, wanted: Dictionary, limit: float) -> void:
	main.level.seed_value = s
	main.restart()
	await _tick()
	main._last_tap_frame = -1
	main.handle_press()
	var n := 0
	while main.phase == Main.Phase.PLAYING and n < limit * 120.0:
		_bot_follow(main.frog)
		await _tick()
		n += 1
		if wanted.is_empty():
			_report(s, n)
		if wanted.has(n):
			if wanted[n] == "over":
				GameState.best_distance = OVER_BEST
				GameState.attempts = OVER_TRIES
				GameState.achievements = OVER_HAD.duplicate()
				main._game_over()
				await _wait_frames(150)
			else:
				main.hud.visible = false   # 會拉近裁切，數字切一半不好看
			await _save(wanted[n])
			main.hud.visible = true
			return


## 離障礙物很近的那幾格印出來
func _report(s: int, n: int) -> void:
	var frog: Node2D = main.frog
	var at: Vector2 = frog.global_position
	for o in main.level.obstacles:
		var gap: float
		if o.kind == Obstacle.Kind.SAW:
			gap = at.distance_to(o.global_position) - o.size
		else:
			gap = at.distance_to(o.global_position - Vector2(0.0, o.size))
		if gap < 95.0:
			print("NEAR ", s, " ", n, " ", "SAW" if o.kind == Obstacle.Kind.SAW else "SPIKE", " ", int(gap), " swing=", frog.state == Frog.PlayerState.SWINGING, " d=", o.global_position - at)


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## 拍的時候先凍結，不然機器人會錯過按放的那一格
func _save(shot_name: String) -> void:
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	await _tick()
	main.process_mode = Node.PROCESS_MODE_INHERIT
