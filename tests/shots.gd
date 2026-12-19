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
	# 真的輸入管線：按住空白鍵起跳並黏住，放開就放手
	var sp := InputEventKey.new()
	sp.physical_keycode = KEY_SPACE
	sp.pressed = true
	Input.parse_input_event(sp)
	await _wait(1.2)
	print("HOLD swinging=", frog.state == Frog.PlayerState.SWINGING)
	await _shot("0-hold")
	var up := InputEventKey.new()
	up.physical_keycode = KEY_SPACE
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(0.05)
	print("LIFT released=", frog.state != Frog.PlayerState.SWINGING)
	main.restart()
	await _wait(0.2)
	main.handle_press()
	var swing_shot := false
	var fly_shot := false
	var far_shot := false
	var was_swinging := false
	var strips := 0
	while main.phase == Main.Phase.PLAYING and main.elapsed < 40.0:
		_bot_follow(frog)
		if not swing_shot and frog.state == Frog.PlayerState.SWINGING and frog.grab_count == 2 and absf(frog.swing.theta) < 0.3:
			swing_shot = true
			await _shot("2-swing")
		if not fly_shot and frog.state == Frog.PlayerState.FLYING and frog.grab_count == 3:
			fly_shot = true
			await _shot("3-fly")
		if not far_shot and main.distance > 3000.0 and frog.state == Frog.PlayerState.FLYING:
			far_shot = true
			await _shot("4-far")
		# 放開後連拍，看翻身的過程
		var swinging: bool = frog.state == Frog.PlayerState.SWINGING
		if far_shot and was_swinging and not swinging and strips < 4:
			strips += 1
			await _strip("6-tumble%d" % strips, frog)
		was_swinging = swinging
		await _tick()
	if main.phase == Main.Phase.PLAYING:
		main._game_over()
	# 各個種子死掉的那一格停住拍下來，確認真的有碰到
	for s in [11, 22, 33, 44, 55, 99]:
		await _death_shot(s, frog)
	await _wait(1.0)
	await _shot("5-over")
	# 真的輸入管線：按廣告不重來。再換成手機那種更寬的畫面看一次，按旁邊才重來
	await _real_touch(Ads.banner_rect().get_center())
	print("TOUCH banner stays=", main.phase == Main.Phase.GAME_OVER)
	get_window().size = Vector2i(1170, 540)
	await _wait(0.5)
	await _shot("5-over-wide")
	await _real_touch(Ads.banner_rect().get_center())
	print("TOUCH banner stays (wide)=", main.phase == Main.Phase.GAME_OVER)
	await _real_touch(get_viewport().get_visible_rect().size - Vector2(150, 120))
	print("TOUCH thumb restarts=", main.phase == Main.Phase.READY, " banner hidden=", not Ads.is_banner_visible())
	await _shot("8-ready-again")
	get_tree().quit()


func _real_touch(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.position = get_viewport().get_final_transform() * at
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	# 拍的時候先凍結，不然照路線飛的機器人會錯過按放的那一格
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % shot_name)
	await _tick()
	main.process_mode = Node.PROCESS_MODE_INHERIT


## 每隔兩個畫面格截一次青蛙附近，拼成一長條
func _strip(shot_name: String, frog: Node2D) -> void:
	print("%s speed=%d vy=%d" % [shot_name, frog.velocity.length(), frog.velocity.y])
	var frames: Array[Image] = []
	for i in 12:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var at: Vector2 = get_viewport().get_screen_transform() * frog.get_global_transform_with_canvas().origin
		frames.append(img.get_region(Rect2i(Vector2i(at) - Vector2i(80, 80), Vector2i(160, 160))))
		for k in 2:
			await get_tree().process_frame
	var strip := Image.create(160 * frames.size(), 160, false, frames[0].get_format())
	for i in frames.size():
		strip.blit_rect(frames[i], Rect2i(0, 0, 160, 160), Vector2i(i * 160, 0))
	strip.save_png("res://shots/%s.png" % shot_name)


func _death_shot(s: int, frog: Node2D) -> void:
	main.level.seed_value = s
	main.restart()
	await _tick()
	main._last_tap_frame = -1
	main.handle_press()
	main.fx.process_mode = Node.PROCESS_MODE_DISABLED
	while main.phase == Main.Phase.PLAYING and main.elapsed < 30.0:
		_bot_hold(frog)
		await _tick()
		if main._is_frog_hit():
			break
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var at: Vector2 = get_viewport().get_screen_transform() * frog.get_global_transform_with_canvas().origin
	var part := img.get_region(Rect2i(Vector2i(at) - Vector2i(110, 110), Vector2i(220, 220)))
	part.resize(440, 440, Image.INTERPOLATE_NEAREST)
	part.save_png("res://shots/7-hit-%d.png" % s)
	main.process_mode = Node.PROCESS_MODE_INHERIT
	main.fx.process_mode = Node.PROCESS_MODE_INHERIT
