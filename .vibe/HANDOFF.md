# 青蛙擺盪 交接（2026-12-20，美術做完）

## 現況
- Godot 4.7.2，橫式 1280x720，GDScript。規格書原文在 docs/規格書.md。Phase 1–4 都做完，等多米試玩美術版。
- 操作定案「按住式」：按住黏著、放手飛出去、再按住黏下一個。多米 2026-12-20 說手感可以，**物理、障礙物位置不要再動**。
- 2026-12-20 多米說「看起來都有擦到但都沒事」，判定改成照畫面像素（scripts/world/pixel_mask.gd、game_manager._is_frog_hit、obstacle.covers、backdrop.thorn_covers、frog.outline_points），青蛙輪廓有 tuning.hit_pixels（2）顆碰到就死。機器人中位數從 139 m 降到 74 m，障礙物位置沒跟著放寬，等多米說難不難。
- 畫風：多米指定 Flappy Bird 那種像素風（給過截圖），青蛙要看起來有點 3D、翻得劇烈時看得到肚皮。規格在 docs/美術規格.md。
- 自動試玩 59 項全過。tests/Shots.tscn 會拍 7-hit-*.png：撞死那一格的特寫。

## 等多米
1. 翻身感覺、九個音效（沒人聽過，只對過音量）、看不看得清楚。清單在 docs/試玩說明.md。
2. iOS 匯出：動工前先問（要 Mac 或 CI）。背景音樂沒做，多米沒要。

## 怎麼跑
- Godot：E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64(_console).exe（別的會話也常開著，不要 kill）
- 遊戲：開始玩.bat；測試：跑自動試玩.bat；截圖：godot --path . res://tests/Shots.tscn（存到 shots/，6-tumble 是翻身連拍）

## 架構
- data/tuning.tres + scripts/game/tuning.gd：所有參數，「翻身」那組只影響畫面
- scripts/player：frog.gd（狀態機＋物理；_update_pose 以下只管畫面）、frog_sheet.gd（make_frog.py 產生，不要手改）、swing_physics.gd、tongue_controller.gd
- scripts/world：anchor_manager、level_generator、obstacle、camera_controller、backdrop、pixel_art（一顆像素＝3 單位）
- scripts/fx/fx.gd：小方塊、白閃、震動；autoload/sfx.gd：音效；autoload/game_state.gd：最高紀錄
- tools/：make_frog.py（立體青蛙算圖，約 20 秒）、make_art.py（其他圖）、make_sfx.py（音效）

## 踩過的坑
- Codex 生圖額度 2026-12-20 用完，2027-01-12 才恢復。
- 新增圖檔後要先 godot --headless --path . --import，不然 preload 會失敗。
- const preload 的資源不能直接改屬性，要先指到變數。
- Engine.time_scale 會把 _physics_process 的 delta 一起放大；無頭模式一個畫面格會跑很多物理格，測試裡 _last_tap_frame 要先設回 -1。
- 輸入只收 InputEventScreenTouch（滑鼠模擬觸控）；鍵盤用 physical_keycode，中文輸入法下才收得到。
- .bat 有中文路徑要存 cp950（.gitattributes 已設 *.bat -text）。

美術前的完整紀錄在 .vibe/handoff/archive/2026-12-20-美術前.md。
