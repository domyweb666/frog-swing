# 第一次送 TestFlight：多米要親手做的三件事

打包在 GitHub 的雲端 Mac 上跑，流程在 `.github/workflows/ios.yml`，跟極速鳥、小朋友下樓梯、蘿蔔旅行同一套，不用自己的 Mac。下面三件要登入 Apple 或碰到金鑰，只有你能做。

## 一、登記 App ID

1. 開 https://developer.apple.com/account/resources/identifiers/list ，按「+」，選 App IDs、App。
2. Description 填 `Frog Swing`。
3. Bundle ID 選 Explicit，填 `org.domyweb.frogswing`。送出第一版之後不能改。
4. Capabilities 不用勾，Continue、Register。

## 二、在 App Store Connect 建 app 記錄

1. 開 https://appstoreconnect.apple.com/apps ，按「+」、New App，勾 iOS。
2. Name 填 `青蛙擺盪`，被用掉了就換一個，上架前還能改。
3. Primary Language 選 Chinese (Traditional)，Bundle ID 選 `org.domyweb.frogswing`。
4. SKU 填 `frogswing-ios`，User Access 選 Full Access，Create。
5. 類別選遊戲，不要勾兒童類別。

## 三、放六個 secrets

開 repo 的 Settings → Secrets and variables → Actions，按 New repository secret，一個一個加。跟蘿蔔旅行那個 repo 放的一模一樣：`APPLE_DIST_P12_BASE64`、`APPLE_DIST_P12_PASSWORD`、`APPLE_TEAM_ID`、`ASC_PRIVATE_KEY`、`ASC_KEY_ID`、`ASC_ISSUER_ID`。GitHub 不給人讀出來，要從你電腦上原本的檔案再放一次。

## 之後每出一版

1. 改 `testflight_notes.txt` 的測試說明，提交、推上去。
2. 推一個 `tf-` 開頭的標籤，例如 `git tag tf-1` 再 `git push origin tf-1`。標籤下一版用 tf-2，不能重複。

只想確認編得過、不上傳：`gh workflow run ios.yml -f compile_only=true`。

版號在 `export_presets.cfg` 的 `short_version`。圖示是 `python tools/make_icon.py` 產生的 `assets/art/app_icon.png`。

死亡畫面上方接了 AdMob 橫幅，2026-12-24 起是正式廣告，試玩時不要點。編號在兩個地方，要一起改：`autoload/ads.gd` 的 `BANNER_UNIT_ID`、`project.godot` 的 `admob/general/ios/app_id`。
