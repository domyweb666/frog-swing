extends Resource
## 手感與關卡的所有數字都在這裡。
## 在 Godot 裡點開 data/tuning.tres，右邊 Inspector 就能改，改完直接按 F5 試。
## 長度單位是像素（100 像素算 1 公尺），角度是度，時間是秒。

@export_group("操作")
## 起跳後等青蛙快到最高點才吐第一次舌（往上的速度低於這個值才吐）
@export var auto_first_grab_rise_speed := 150.0

@export_group("飛行")
## 重力，越大掉得越快
@export var gravity := 1800.0
## 空氣阻力，每秒損失的速度比例
@export var air_resistance := 0.05
## 起跳時往前的速度
@export var initial_forward_speed := 450.0
## 起跳時往上的速度
@export var initial_jump_speed := 650.0
## 往前速度上限
@export var max_forward_speed := 1100.0
## 青蛙身體半徑（也是碰撞大小）
@export var frog_radius := 26.0

@export_group("舌頭")
## 舌頭最長能伸多遠
@export var max_tongue_length := 430.0
## 比這個還近的接點不抓（太近會原地打轉）
@export var min_tongue_length := 90.0
## 伸舌速度
@export var tongue_extension_speed := 12000.0
## 收舌速度
@export var tongue_retraction_speed := 9000.0
@export_group("擺盪")
## 擺盪阻尼，越大越快停下來
@export var swing_damping := 0.05
## 抓住瞬間保留多少速度。0 是純物理（繩子繃緊會吃掉沿繩方向的速度），1 是速度全留
@export_range(0.0, 1.0) var attach_speed_keep := 0.85
## 往前盪時青蛙自己出的力。0 是純擺錘；太小會越盪越沒力
@export var swing_pump_accel := 500.0

@export_group("翻身（只影響畫面）")
## 平常身體朝鏡頭轉幾度。0 是正側面，90 是肚子正對鏡頭
@export var turn_rest_angle := 35.0
## 盪到前後兩端時多轉幾度
@export var turn_swing_angle := 40.0
## 放開時速度超過這個，整個人轉一圈（看得到肚皮和背）
@export var turn_speed_one := 650.0
## 超過這個就轉兩圈
@export var turn_speed_two := 900.0
## 往上的速度超過這個，再加一個前空翻
@export var flip_rise_speed := 560.0
## 翻身收得多快，越大越快轉完
@export var turn_settle_speed := 4.0
## 盪的時候腿被甩開的程度
@export var leg_drag := -0.6

@export_group("找接點")
## 找接點的範圍（實際取這個和舌頭最長兩者較小的）
@export var anchor_search_range := 430.0
## 接點最多可以在青蛙斜上方幾度（90 是正上方）
@export var anchor_search_angle_up := 88.0
## 接點最多可以比青蛙低幾度
@export var anchor_search_angle_down := 15.0

@export_group("關卡")
## 越來越難的那些數字（間距、出現機率、空隙）在 data/difficulty.json，不在這裡
## 地面危險區的高度（y 往下為正）
@export var ground_y := 690.0
## 接點高度範圍
@export var anchor_y_min := 170.0
@export var anchor_y_max := 320.0
## 相鄰接點高度差下限（避免一排都同高）
@export var height_step_min := 25.0
## 前方預先生成多遠、後方多遠就回收
@export var spawn_ahead := 2400.0
@export var despawn_behind := 900.0

@export_group("障礙物")
## 青蛙的輪廓要有幾顆像素碰到才算撞到。1 最嚴，調大就比較寬鬆
@export var hit_pixels := 2
## 鋸齒半徑
@export var saw_radius := 34.0
## 鋸齒離任何接點至少多遠
@export var saw_anchor_distance := 120.0

@export_group("放障礙物用的參考軌跡")
## 舌頭長度剛好時的長度
@export var ref_rope_length := 220.0
## 放開得剛好的角度（從正下方往前算），每一段會在這上下變動
@export var ref_ideal_angle := 45.0

@export_group("鏡頭")
## 青蛙在畫面水平的位置（0 最左、1 最右）
@export_range(0.2, 0.5) var camera_frog_screen_x := 0.34
## 水平跟隨的緊度，越大跟越緊
@export var camera_follow_speed := 12.0
## 垂直跟隨的緊度，小一點才不會晃
@export var camera_vertical_speed := 3.0
## 青蛙離畫面頂端多近才往上跟
@export var camera_top_margin := 140.0
