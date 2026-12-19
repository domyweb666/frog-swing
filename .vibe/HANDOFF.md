# 青蛙擺盪 交接（2026-12-20，美術與難度表做完）

## 現況
- Godot 4.7.2，橫式 1280x720，GDScript。規格書原文在 docs/規格書.md。Phase 1–4 與難度表都做完，等多米試玩。
- 操作定案「按住式」：按住黏著、放手飛出去、再按住黏下一個。多米 2026-12-20 說手感可以，**物理不要再動**。
- 2026-12-20 多米說「看起來都有擦到但都沒事」，判定改成照畫面像素（scripts/world/pixel_mask.gd、game_manager._is_frog_hit、obstacle.covers、backdrop.thorn_covers、frog.outline_points），青蛙輪廓有 tuning.hit_pixels（2）顆碰到就死。
- 畫風：多米指定 Flappy Bird 那種像素風（給過截圖），青蛙要看起來有點 3D、翻得劇烈時看得到肚皮。規格在 docs/美術規格.md。
- 2026-12-20 多米要求套用 E:\無限難度研究，做成難度表第 1 版。進度單位是第幾個接點，同種子同關卡，不讀玩家狀態。生成器先走一條參考路線，障礙物只放路線外。模擬中位：新手 6.0、一般 12.8、高手 35.0、零誤差 136.5 秒，四樣檢查全綠（docs/存活表-難度表第1版.md）。模擬玩家沒用真人校準，落點預判誤差 8%／5%／2% 是假設。
- 沒堵住的洞：固定角度、離接點剩 200～230 才按的零誤差盲飛活 10～14.5 秒，比新手久，再收會傷一般玩家。一直按著不放會掛著不死也不加分，這是照多米定案的手感，沒動。
- 廣告：多米 2026-12-20 同意第一版只放死亡畫面正上方的橫幅，玩的時候和起跳前都不放；全螢幕廣告先不開、看影片復活不做。假橫幅做好了（autoload/ads.gd，只在開發版出現），真廣告要等 iOS 匯出。規劃在 docs/廣告規劃.md。
- 自動試玩 85 項全過（10 局的機器人改成照參考路線飛，不再是固定 45 度）。tests/Shots.tscn 會拍 7-hit-*.png：撞死那一格的特寫。

## 等多米
1. 難度：死在幾秒、怎麼死的、有沒有過不去的段落。翻身感覺、九個音效（沒人聽過，只對過音量）、看不看得清楚。清單在 docs/試玩說明.md。
2. iOS 匯出：動工前先問（要 Mac 或 CI）。匯出過濾要加 *.json，不然 data/difficulty.json 包不進去。生成一段在電腦上中位 2.7 毫秒、99% 在 16 毫秒內、最慢 29 毫秒，手機沒量，要在真機看會不會頓。背景音樂沒做，多米沒要。

## 怎麼跑
- Godot：E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64(_console).exe（別的會話也常開著，不要 kill）
- 遊戲：開始玩.bat；測試：跑自動試玩.bat；截圖：godot --path . res://tests/Shots.tscn（存到 shots/，6-tumble 是翻身連拍）
- 存活表：godot --headless --path . res://tests/sim.tscn -- out=sim/結果.jsonl（其他參數看 tests/sim.gd 開頭，sim/ 不進 git），再用 E:\無限難度研究\存活表工具\survival_table.py 出表

## 架構
- data/difficulty.json + scripts/game/difficulty.gd：難度表與硬界線。改 JSON 要同步改 DEFAULT，自動試玩會比對
- data/tuning.tres + scripts/game/tuning.gd：所有參數，「翻身」那組只影響畫面
- scripts/player：frog.gd（狀態機＋物理；_update_pose 以下只管畫面）、frog_sheet.gd（make_frog.py 產生，不要手改）、swing_physics.gd、tongue_controller.gd
- scripts/world：anchor_manager、level_generator、obstacle、camera_controller、backdrop、pixel_art（一顆像素＝3 單位）
- scripts/fx/fx.gd：小方塊、白閃、震動；autoload/sfx.gd：音效；autoload/game_state.gd：最高紀錄；autoload/ads.gd：橫幅廣告（現在是假的）
- tools/：make_frog.py（立體青蛙算圖，約 20 秒）、make_art.py（其他圖）、make_sfx.py（音效）

## 踩過的坑
- Codex 生圖額度 2026-12-20 用完，2027-01-12 才恢復。
- 新增圖檔後要先 godot --headless --path . --import，不然 preload 會失敗。
- const preload 的資源不能直接改屬性，要先指到變數。
- Engine.time_scale 會把 _physics_process 的 delta 一起放大；無頭模式一個畫面格會跑很多物理格，測試裡 _last_tap_frame 要先設回 -1。
- 截圖腳本凍結遊戲拍照時會少跑一格物理，照路線飛的機器人會晚一格；解凍前要先等一個 physics_frame。
- 輸入只收 InputEventScreenTouch（滑鼠模擬觸控）；鍵盤用 physical_keycode，中文輸入法下才收得到。
- .bat 有中文路徑要存 cp950（.gitattributes 已設 *.bat -text）。

美術前的完整紀錄在 .vibe/handoff/archive/2026-12-20-美術前.md。
