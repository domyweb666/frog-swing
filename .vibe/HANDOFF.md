# 青蛙擺盪 交接（2026-12-20，TestFlight 第二版 build 5 已上傳，等多米真機試玩）

## 2026-12-24：1.0.0（7）已送審，等 Apple（這段跟下面衝突時以這段為準）
- **做完的**：開機徽章、正式廣告、隱私與授權頁、結尾改版（平常一局留舊面板；破紀錄或拿到成就出大場面 scripts/ui/moment.gd；分數 scripts/game/run_tally.gd；15 個成就 scripts/game/achievements.gd；成就頁 scripts/ui/badge_page.gd）。重來維持 0.6 秒後按哪裡都行，多米很在意，不要變慢。自動試玩 147 項全過。
- **線上**：網頁、GitHub main、TestFlight 1.0.0（7）都好了，送審用建置 7。商店後台的文字、截圖、審查影片、備註都填好，讀回來一致，設成通過後自動上架。
- **審查影片**：多米真機錄的，剪掉 TestFlight 說明頁、糊掉主畫面其他 app，存在 tools/ios/store/review.mp4。影片裡沒有廣告（正式廣告還沒有量），沒拍到隱私與授權頁，備註已照實寫。
- App 隱私問卷 2026-12-24 多米同意後按了發佈（六項、追蹤全填否）。
- **2026-12-24 已送審**：1.0.0（7），等待審查，審過自動上架。被退件的話看 E:\豆鍵\.aso\上架經驗.md 和 E:\人篸修煉\docs\上架經驗.md；重送用 asc.yml 的 prepare 加網頁回覆，不要再跑 fill 或 submit。
- **上架後要做**：到 AdMob 把 app 連到商店頁面，等 app-ads.txt 驗證（https://domyweb.org/app-ads.txt 已在線上）；在真機確認正式廣告有出現，不要點。
- 成就門檻：體操選手從 10 圈改成 50 圈（模擬第一局就拿到）。離地了、翻身、頭有點暈第一局幾乎必拿，當見面禮留著。最高分有存但畫面上沒地方看。只拿成就沒破紀錄時沒有音效。
- 改分數、成就數量或按鈕位置時，domyweb 的 frogswing 支援頁、隱私頁和 asc_listing.json 要一起改。
- 沒驗：真機上的正式廣告、說明頁在手機上能不能滑、隱私政策鈕開網頁、靜音鍵。tf-3 雲端編譯過。
- emulate_mouse_from_touch 改成 true，說明頁的按鈕和捲動才收得到手指；遊戲本身只收 ScreenTouch，不受影響。

## 現況
- Godot 4.7.2，橫式 1280x720，GDScript。規格書原文在 docs/規格書.md。Phase 1–4 與難度表都做完，等多米試玩。
- 操作定案「按住式」：按住黏著、放手飛出去、再按住黏下一個。多米 2026-12-20 說手感可以，**物理不要再動**。
- 2026-12-20 多米說「看起來都有擦到但都沒事」，判定改成照畫面像素（scripts/world/pixel_mask.gd、game_manager._is_frog_hit、obstacle.covers、backdrop.thorn_covers、frog.outline_points），青蛙輪廓有 tuning.hit_pixels（2）顆碰到就死。
- 畫風：多米指定 Flappy Bird 那種像素風（給過截圖），青蛙要看起來有點 3D、翻得劇烈時看得到肚皮。規格在 docs/美術規格.md。
- 2026-12-20 多米要求套用 E:\無限難度研究，做成難度表第 1 版。進度單位是第幾個接點，同種子同關卡，不讀玩家狀態。生成器先走一條參考路線，障礙物只放路線外。模擬中位：新手 6.0、一般 12.8、高手 35.0、零誤差 136.5 秒，四樣檢查全綠（docs/存活表-難度表第1版.md）。模擬玩家沒用真人校準，落點預判誤差 8%／5%／2% 是假設。
- 2026-12-20 晚多米試玩後說太難、新手抓不到時機，要求重新模擬軌跡決定障礙位置。做成難度表第 2 版（docs/存活表-難度表第2版.md、docs/障礙位置示意-難度表第2版.png）：留路從五條線改成九宮格（放手早準晚 × 按下早準晚）、上一段按偏早偏晚的人也留路（_carry_route）、前三段不放障礙、前五段沒陷阱、開局窗口 300 毫秒、開局接點排近排高（新旋鈕 anchor_low_px）。第 20 段以後跟第 1 版一樣難。多米看過後說把陷阱提前，同一天修訂：陷阱段保證窗口改四成五、最少 5 格（TRAP_WINDOW、TRAP_WINDOW_MIN），trap_permille 第 8 個接點就 250。修訂後模擬中位：新手 10.5、一般 15.2、高手 37.5 秒，參考路線重播 40 局全活滿。上面第 1 版的數字是舊的。
- 第 2 版的紅燈：固定 45 度放手的機器人活 19.4 秒、加手抖的 12.8 秒，還是比模擬新手久（修訂前 26.5 和 22）。再收試過：trap_permille 拉到六到九成，一般 10.2、高手 23 秒，比第 1 版還難，所以沒用。高手那檔對 TRAP_WINDOW_MIN 很敏感（4 格 27.8 秒、5 格 37.5、6 格 78）。零誤差那檔（含救援搜尋）這版沒跑完。一直按著不放會掛著不死也不加分，這是照多米定案的手感，沒動。
- 量時機的工具：tests/probe.tscn（每段把放手 × 按下全試一遍，gen=1 只生成、draw=1 輸出路線），tools/probe_report.py 出統計，tools/draw_routes.py 畫示意圖。
- level_generator._ref_swings_on 的迴圈是把 SwingPhysics.step 的算式直接抄進去的（為了速度），改 swing_physics.gd 的算式要兩邊一起改。
- 廣告：多米 2026-12-20 同意第一版只放死亡畫面正上方的橫幅，玩的時候和起跳前都不放；全螢幕廣告先不開、看影片復活不做。autoload/ads.gd：iPhone 走 AdMob 真橫幅（addons/admob，Poing Studios 5.1.0，從極速鳥搬來，不要在編輯器啟用），電腦上畫假橫幅。現在用 Google 測試編號，換正式要一起改 ads.gd 的 BANNER_UNIT_ID 和 project.godot 的 admob/general/ios/app_id。iPhone 上還沒看過。AdMob 的 app 與橫幅單元已由「廣告投放討論」會話建好，不要重建，正式編號在 docs/廣告規劃.md「正式廣告編號」；等多米看過 TestFlight 的測試廣告再換。帶外掛的版本雲端只編譯通過（run 50642820182）。規劃在 docs/廣告規劃.md。
- 自動試玩 92 項全過（10 局的機器人改成照參考路線飛，不再是固定 45 度）。tests/Shots.tscn 會拍 7-hit-*.png：撞死那一格的特寫。

## 等多米
1. 難度（第 2 版）：開頭會不會太無聊、中段靠固定節奏過不過得去、死在幾秒怎麼死的、有沒有過不去的段落。翻身感覺、九個音效（沒人聽過，只對過音量）、看不看得清楚。清單在 docs/試玩說明.md。
2. TestFlight：多米 2026-12-20 說要做。打包流程寫好了（.github/workflows/ios.yml、tools/ios/、export_presets.cfg，照極速鳥那套抄，拿掉音檔加密）。repo 是公開的 https://github.com/domyweb666/frog-swing（多米選的，本機 master 對 GitHub 的 main，可以直接 push）。Bundle ID org.domyweb.frogswing，描述檔名 Frog Swing CI App Store。圖示是草稿（tools/make_icon.py）。TestFlight 版死亡畫面上方會是 Google 的測試廣告。
   - 2026-12-20 tf-1 已上傳（run 50641019865，簽章、上傳、測試說明全過），等多米真機回饋。六個 secrets 都在 repo 裡；.p12 和密碼的原檔在多米電腦的 voicetype-signing 資料夾，發佈憑證 2027-10-31 到期。
   - 出下一版：改 tools/ios/testflight_notes.txt、提交推上去，再 `git tag tf-3 && git push origin tf-3`。2026-12-21 tf-2 已上傳（build 5，run 50649956212，Apple 處理完成）：加嘗試次數、Google 測試橫幅，等多米看橫幅位置、誤點、會不會頓、飛航模式。
   - 只想確認編得過：`gh workflow run ios.yml -R domyweb666/frog-swing -f compile_only=true`。
   - 生成一段在電腦上中位 4.4 毫秒、99% 在 12 毫秒內、最慢 20.5 毫秒，手機沒量，要在真機看會不會頓。背景音樂沒做，多米沒要。

## 怎麼跑
- Godot：E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64(_console).exe（別的會話也常開著，不要 kill）
- 遊戲：開始玩.bat；測試：跑自動試玩.bat；截圖：godot --path . res://tests/Shots.tscn（存到 shots/，6-tumble 是翻身連拍）
- 存活表：godot --headless --path . res://tests/sim.tscn -- out=sim/結果.jsonl（其他參數看 tests/sim.gd 開頭，sim/ 不進 git），再用 E:\無限難度研究\存活表工具\survival_table.py 出表

## 架構
- data/difficulty.json + scripts/game/difficulty.gd：難度表與硬界線。改 JSON 要同步改 DEFAULT，自動試玩會比對
- data/tuning.tres + scripts/game/tuning.gd：所有參數，「翻身」那組只影響畫面
- scripts/player：frog.gd（狀態機＋物理；_update_pose 以下只管畫面）、frog_sheet.gd（make_frog.py 產生，不要手改）、swing_physics.gd、tongue_controller.gd
- scripts/world：anchor_manager、level_generator、obstacle、camera_controller、backdrop、pixel_art（一顆像素＝3 單位）
- scripts/fx/fx.gd：小方塊、白閃、震動；autoload/sfx.gd：音效；autoload/game_state.gd：最高紀錄、總嘗試次數（起跳就加一並存檔）；autoload/ads.gd：橫幅廣告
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
