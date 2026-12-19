extends "res://tests/bot_test.gd"
## 開真的視窗讓機器人玩一小段，把幾個畫面存到 shots/，用來看畫面有沒有跑掉。
## 執行：godot --path . res://tests/Shots.tscn

func _ready() -> void:
	GameState.persist = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	main = MainScene.instantiate()
	add_child(main)
	t = main.tuning
	var frog: Node2D = main.frog
	main.level.seed_value = 88
	main.restart()
	await _wait(0.4)
	await _shot("1-ready")
	# 用真的輸入管線點右上角的切換鈕：應該切換、而且不會起跳
	var before: bool = t.two_tap
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = main.hud.mode_rect().get_center()
	Input.parse_input_event(touch)
	await _wait(0.3)
	print("TOGGLE_CLICK changed=", t.two_tap != before, " still_ready=", main.phase == Main.Phase.READY)
	await _shot("0-toggled")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_1 if before else KEY_2
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(0.3)
	print("TOGGLE_KEY back=", t.two_tap == before, " still_ready=", main.phase == Main.Phase.READY)
	main.handle_tap()
	var swing_shot := false
	var fly_shot := false
	var far_shot := false
	while main.phase == Main.Phase.PLAYING and main.elapsed < 40.0:
		if frog.state != Frog.PlayerState.SHOOTING_TONGUE and frog.state != Frog.PlayerState.RETRACTING and _bot_decide(frog):
			frog.tap()
		if not swing_shot and frog.state == Frog.PlayerState.SWINGING and frog.grab_count == 2 and absf(frog.swing.theta) < 0.3:
			swing_shot = true
			await _shot("2-swing")
		if not fly_shot and frog.state == Frog.PlayerState.FLYING and frog.grab_count == 3:
			fly_shot = true
			await _shot("3-fly")
		if not far_shot and main.distance > 3000.0 and frog.state == Frog.PlayerState.FLYING:
			far_shot = true
			await _shot("4-far")
		await _tick()
	if main.phase == Main.Phase.PLAYING:
		main._game_over()
	await _wait(1.0)
	await _shot("5-over")
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % shot_name)
