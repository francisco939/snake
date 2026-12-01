extends Node

## 全局音频总线：单实例循环 BGM + 按钮反馈音，切换场景不叠加。
## 所有声音都由程序生成，不依赖外部版权素材。

var bgm: AudioStreamPlayer
var click: AudioStreamPlayer
var _vol_applied := 999.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_players()

func _ensure_players() -> void:
	if bgm == null or not is_instance_valid(bgm):
		bgm = AudioStreamPlayer.new()
		bgm.name = "Bgm"
		bgm.stream = UI.music_loop()
		add_child(bgm)
	if click == null or not is_instance_valid(click):
		click = AudioStreamPlayer.new()
		click.name = "Click"
		click.stream = UI.click_tick()
		add_child(click)
	_apply_volume()
	if bgm != null and not bgm.playing and GameSettings.volume != "off":
		bgm.play()

func play_click() -> void:
	_ensure_players()
	if click != null:
		click.play()

func _process(_delta: float) -> void:
	if bgm == null or not is_instance_valid(bgm):
		return
	var v := GameSettings.volume_db()
	if absf(v - _vol_applied) > 0.01:
		_apply_volume()

func _apply_volume() -> void:
	_vol_applied = GameSettings.volume_db()
	if bgm != null:
		bgm.volume_db = _vol_applied - 9.0
	if click != null:
		click.volume_db = _vol_applied - 2.0

func bgm_volume_db() -> float:
	return bgm.volume_db if bgm != null else -80.0

func click_volume_db() -> float:
	return click.volume_db if click != null else -80.0

func bgm_playing() -> bool:
	return bgm != null and bgm.playing

func player_count() -> int:
	var n := 0
	for c in get_children():
		if c is AudioStreamPlayer:
			n += 1
	return n
