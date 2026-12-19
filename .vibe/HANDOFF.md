# 青蛙擺盪 交接（2026-12-20）

## 現況
- Godot 4.7.2，橫式 1280x720（keep_height），GDScript。規格書原文在 docs/規格書.md。
- Phase 1–3 做完：擺盪物理、自動找接點、無限生成、地刺／鋸齒、計分、最高紀錄、開始／結束／重來。
- 全部用程式畫的幾何圖形，沒有正式美術、音效、iOS 匯出（Phase 4 與匯出等多米試玩後再做）。
- 自動試玩 41 項全過（tests/BotTest.tscn）。
- 2026-12-20 多米回饋「上方也要有鋸齒，照滑過去的軌跡放」：level_generator.gd 的 _spawn_obstacles 改成照參考軌跡放（太晚放手的最高點放上方鋸齒、太早放手的落點放下方鋸齒），參數在 tuning 的「放鋸齒用的參考軌跡」。等多米再試玩。
- 等多米試玩回饋三題：抓取直不直覺、擺盪自不自然、放開後速度夠不夠。說明在 docs/試玩說明.md。

- 2026-12-20 多米回饋「手感怪，要點一下就好」：加 tuning.auto_regrab（預設開）。擺盪中點一下＝放開＋自動朝最近的下一個接點吐舌（frog.gd 的 _try_auto_grab、anchor_manager.find_nearest）；起跳後也會自動黏第一個。關掉就是規格書的兩段式。障礙物位置還沒照新操作重排，等多米確認操作後再做。自動試玩 43 項。
- 2026-12-20 多米確認「點一下」操作可以，再提三件，都做了（自動試玩 44 項）：
  - 接點太密會盪過頭 → 間距拉到 430～640，目標固定是「下一個」編號的接點（anchor.index、anchor_manager.find_next／is_reachable、frog.last_index），不跳過。
  - 舌頭盪到一半要自己收回 → tuning.auto_release（預設開）、auto_release_angle 45 度、tongue_hold_time 1.6 秒；frog._step_hold。放開後不會自動再黏，要玩家點。
  - 障礙物照新路線重排 → 飛多高只看舌頭長度：短舌頭路線最高點放上方鋸齒、長舌頭路線放下方鋸齒、地刺在下一個接點正下方（level_generator._spawn_obstacles）。參考值用機器人實測校正（舌頭 220、速度 750）。
  - 等多米試玩這一版。
- 2026-12-20 多米問要不要拆成按兩次，同意做折衷版比較：tuning.two_tap（預設開）＝掛著點一下只放開、飛行中點一下黏下一個、不點的話 70 度自己放（auto_release_angle_two_tap）。關掉就是上一版一段式。遊戲中鍵盤 1／2 可切換（game_manager，只改當次執行）。障礙物在兩段式多了「太晚／太早放開」兩條參考路線。舌頭伸出收回速度已加倍到 5200。等多米比較後選一種，選定後可以拿掉另一種與 1／2 鍵。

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
- 多米回報「按 1／2 沒反應」：原本用 keycode 判斷，開著中文輸入法收不到。改用 physical_keycode（另收數字鍵盤、F1／F2、Tab），並在準備畫面右上角加可點的切換鈕（hud.gd 的 _input 收，Main 的 _unhandled_input 收不準，因為會被鏡頭位移影響座標）。
- 無頭模式下 Input.parse_input_event 的座標會被視窗縮放，要測點擊位置得開真視窗（tests/Shots.tscn 有測）。
- context 已到 320K 以上，下一個大任務請開新會話從這份交接檔接續。
- 2026-12-20 多米要「按住不放，放掉就吐掉，再按住」：加 tuning.hold_mode（預設開，優先於 two_tap）。frog.press()／lift()，game_manager.handle_tap／handle_lift；按住式不會自動放開。現在共三種操作，右上角鈕或鍵盤 1／2／3／Tab 切換（set_mode）。障礙物在按住式與兩段式共用「玩家決定放開時機」的擺法。自動試玩 48 項，三種都過。等多米選定一種後把其他的拿掉。
- 2026-12-20 多米定案留按住式：兩段式、一段式、切換鈕、鍵盤 1／2／3 全部移除（tuning 的 hold_mode／two_tap／auto_regrab／auto_release 與 frog.tap()、find_best 都刪了；輸入只剩 game_manager.handle_press／handle_lift → frog.press()／lift()）。前面幾條講到三種模式的紀錄是歷史，程式裡已經沒有。
- 同日：青蛙飛過接點後還能往回黏（anchor_manager.find_next 改成「落後超過舌頭長度才換下一個」，is_reachable 不再要求接點在前方）；舌頭伸出 12000、收回 9000。自動試玩 45 項。等多米試玩。
