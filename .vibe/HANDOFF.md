# 青蛙擺盪 交接（2026-12-20）

## 現況
- Godot 4.7.2，橫式 1280x720（keep_height），GDScript。規格書原文在 docs/規格書.md。
- Phase 1–3 做完：擺盪物理、自動找接點、無限生成、地刺／鋸齒、計分、最高紀錄、開始／結束／重來。
- 全部用程式畫的幾何圖形，沒有正式美術、音效、iOS 匯出（Phase 4 與匯出等多米試玩後再做）。
- 自動試玩 41 項全過（tests/BotTest.tscn）。
- 2026-12-20 多米回饋「上方也要有鋸齒，照滑過去的軌跡放」：level_generator.gd 的 _spawn_obstacles 改成照參考軌跡放（太晚放手的最高點放上方鋸齒、太早放手的落點放下方鋸齒），參數在 tuning 的「放鋸齒用的參考軌跡」。等多米再試玩。
- 等多米試玩回饋三題：抓取直不直覺、擺盪自不自然、放開後速度夠不夠。說明在 docs/試玩說明.md。

- 2026-12-20 多米回饋「手感怪，要點一下就好」：加 tuning.auto_regrab（預設開）。擺盪中點一下＝放開＋自動朝最近的下一個接點吐舌（frog.gd 的 _try_auto_grab、anchor_manager.find_nearest）；起跳後也會自動黏第一個。關掉就是規格書的兩段式。障礙物位置還沒照新操作重排，等多米確認操作後再做。自動試玩 43 項。

## 怎麼跑
- Godot：E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64(_console).exe
- 遊戲：開始玩.bat；測試：跑自動試玩.bat；截圖：godot --path . res://tests/Shots.tscn（存到 shots/）

## 架構
- data/tuning.tres + scripts/game/tuning.gd：所有參數（Inspector 可調，有中文說明）
- scripts/player：frog.gd（狀態機＋自算物理）、swing_physics.gd（擺錘，含鬆繩）、tongue_controller.gd（舌頭長度與繪製）
- scripts/world：anchor_manager.gd（物件池＋評分選接點）、level_generator.gd（生成與回收）、obstacle.gd、camera_controller.gd、backdrop.gd
- scripts/game/game_manager.gd：流程、輸入、死亡判定；autoload/game_state.gd：最高紀錄
- 沒用 class_name，全部 preload；碰撞自己算，沒用引擎物理

## 踩過的坑
- Engine.time_scale 會把 _physics_process 的 delta 一起放大。測試要加速得同時把 physics_ticks_per_second 乘上去。
- 無頭模式一個畫面格會跑很多物理格，測試裡 handle_tap 的同格防重複要先把 _last_tap_frame 設回 -1。
- 輸入只收 InputEventScreenTouch（專案設定：滑鼠模擬觸控開、觸控模擬滑鼠關），避免手機上一次點擊算兩次。

## 我替多米決定、還沒被確認的事
見 docs/試玩說明.md「我替你決定的幾件事」。

## 下一步
1. 照多米的手感回饋調 tuning。
2. 手感確認後 Phase 4：青蛙與森林美術、音效、特效、視差背景。
3. iOS 匯出（要 Mac 或 CI，動工前先問）。
- 這台雙擊 .bat 時 cmd 用 cp950 讀檔，.bat 裡有中文路徑就要存成 cp950（用 UTF-8 會找不到 Godot、視窗一閃就關）。.gitattributes 已設 *.bat -text。
