extends Node
## 音效：全部由 tools/make_sfx.py 合成。用幾個播放器輪流播，聲音疊在一起也不會互相切掉。

const VOICES := 6
## 每次播放音高隨機的幅度（比例）。有旋律的幅度小，才不會走音。
const PITCH_SPREAD := {
	"jump": 0.04,
	"tongue": 0.06,
	"stick": 0.06,
	"release": 0.06,
	"hit": 0.04,
	"thorns": 0.04,
	"record": 0.005,
	"retry": 0.01,
	"milestone": 0.01,
}

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	# 沒有畫面（自動試玩）就不出聲
	if DisplayServer.get_name() == "headless":
		return
	for sound: String in PITCH_SPREAD:
		_streams[sound] = load("res://assets/audio/%s.wav" % sound)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func play(sound: String) -> void:
	if not PITCH_SPREAD.has(sound):
		push_error("沒有這個音效：%s" % sound)
		return
	if _voices.is_empty():
		return
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	var spread: float = PITCH_SPREAD[sound]
	voice.stream = _streams[sound]
	voice.pitch_scale = randf_range(1.0 - spread, 1.0 + spread)
	voice.play()
