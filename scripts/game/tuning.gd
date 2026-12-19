extends Resource
## 手感與關卡的所有數字都在這裡。
## 在 Godot 裡點開 data/tuning.tres，右邊 Inspector 就能改，改完直接按 F5 試。
## 長度單位是像素（100 像素算 1 公尺），角度是度，時間是秒。

@export_group("操作")
## 開：點一下就放開舌頭，並自動朝最近的下一個接點再吐舌黏住。
## 關：規格書原本的兩段式（飛行中點一下吐舌、擺盪中點一下放開）。
@export var auto_regrab := true
## 起跳後等青蛙快到最高點才自動吐第一次舌（往上的速度低於這個值才吐）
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
@export var tongue_extension_speed := 2600.0
## 收舌速度
@export var tongue_retraction_speed := 3200.0
## 沒抓到時，舌頭伸到最長的幾成就收回
@export var miss_length_ratio := 0.55

@export_group("擺盪")
## 擺盪阻尼，越大越快停下來
@export var swing_damping := 0.05
## 抓住瞬間保留多少速度。0 是純物理（繩子繃緊會吃掉沿繩方向的速度），1 是速度全留
@export_range(0.0, 1.0) var attach_speed_keep := 0.85
## 往前盪時青蛙自己出的力。0 是純擺錘；太小會越盪越沒力
@export var swing_pump_accel := 500.0

@export_group("找接點")
## 找接點的範圍（實際取這個和舌頭最長兩者較小的）
@export var anchor_search_range := 430.0
## 往上最多找到幾度
@export var anchor_search_angle_up := 85.0
## 往下最多找到幾度
@export var anchor_search_angle_down := 15.0
## 接點至少要在青蛙前方多遠
@export var anchor_min_forward := 10.0
## 最喜歡的方向（前上方幾度）
@export var preferred_angle := 50.0
## 最喜歡的距離，佔搜尋範圍的幾成
@export var preferred_distance_ratio := 0.6
## 評分比重：距離、方向、和目前飛行方向的夾角
@export var score_weight_distance := 1.0
@export var score_weight_direction := 1.2
@export var score_weight_velocity := 0.4

@export_group("關卡")
## 地面危險區的高度（y 往下為正）
@export var ground_y := 690.0
## 接點高度範圍
@export var anchor_y_min := 170.0
@export var anchor_y_max := 320.0
## 接點間距：剛開始
@export var gap_min_easy := 250.0
@export var gap_max_easy := 330.0
## 接點間距：最難時
@export var gap_min_hard := 330.0
@export var gap_max_hard := 440.0
## 相鄰接點高度差上限：剛開始、最難時
@export var height_step_easy := 60.0
@export var height_step_hard := 150.0
## 相鄰接點高度差下限（避免一排都同高）
@export var height_step_min := 25.0
## 相鄰兩個接點的直線距離，不准超過舌頭最長的幾成
@export var reach_limit_ratio := 0.98
## 飛多遠難度到頂
@export var difficulty_ramp_distance := 30000.0
## 前方預先生成多遠、後方多遠就回收
@export var spawn_ahead := 1900.0
@export var despawn_behind := 900.0

@export_group("障礙物")
## 飛過這段距離後才開始出現障礙物
@export var obstacle_start_distance := 900.0
## 地刺出現機率：剛開始、最難時
@export var spike_chance_easy := 0.25
@export var spike_chance_hard := 0.6
## 地刺高度：剛開始、最難時
@export var spike_height_easy := 90.0
@export var spike_height_hard := 170.0
## 鋸齒半徑
@export var saw_radius := 34.0
## 鋸齒上下飄的幅度：最難時（剛開始不飄）
@export var saw_bob_hard := 30.0
## 上方鋸齒出現機率：剛開始、最難時
@export var saw_top_chance_easy := 0.3
@export var saw_top_chance_hard := 0.6
## 下方鋸齒出現機率：剛開始、最難時
@export var saw_low_chance_easy := 0.12
@export var saw_low_chance_hard := 0.4
## 鋸齒離「放手放得剛好」的飛行路線至少多遠：剛開始、最難時
@export var saw_clearance_easy := 135.0
@export var saw_clearance_hard := 100.0
## 鋸齒離任何接點至少多遠
@export var saw_anchor_distance := 120.0

@export_group("放鋸齒用的參考軌跡")
## 假設的舌頭長度與放手速度（用來估青蛙會飛過哪裡）
@export var ref_rope_length := 260.0
@export var ref_release_speed := 850.0
## 放得剛好的放手角度（從正下方往前算）
@export var ref_release_angle := 45.0
## 太晚放手的角度：剛開始、最難時。上方鋸齒放在這條路線的最高點
@export var ref_late_angle_easy := 78.0
@export var ref_late_angle_hard := 66.0
## 太早放手的角度：剛開始、最難時。下方鋸齒放在這條路線上
@export var ref_early_angle_easy := 18.0
@export var ref_early_angle_hard := 28.0

@export_group("鏡頭")
## 青蛙在畫面水平的位置（0 最左、1 最右）
@export_range(0.2, 0.5) var camera_frog_screen_x := 0.375
## 水平跟隨的緊度，越大跟越緊
@export var camera_follow_speed := 12.0
## 垂直跟隨的緊度，小一點才不會晃
@export var camera_vertical_speed := 3.0
## 青蛙離畫面頂端多近才往上跟
@export var camera_top_margin := 140.0
