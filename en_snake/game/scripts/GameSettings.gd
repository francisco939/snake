extends RefCounted
class_name GameSettings

## 全局设置：音效音量、蛇速、减少动效。独立于句子进度持久化。

const DEFAULT_PATH := "user://sentence_snake_settings.json"
const VOLUME_KEYS := ["off", "low", "high"]
const SPEED_KEYS := ["slow", "normal", "fast"]
const HINT_KEYS := ["guided", "recall", "blind"]

static var volume := "high"
static var speed := "normal"
static var hint := "guided"
static var reduce_motion := false
static var save_path := DEFAULT_PATH

static func load_from(path := DEFAULT_PATH, force_defaults := false) -> void:
	save_path = path
	volume = "high"
	speed = "normal"
	hint = "guided"
	reduce_motion = false
	if force_defaults or not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var v := str(parsed.get("volume", "high"))
	var s := str(parsed.get("speed", "normal"))
	var h := str(parsed.get("hint", "guided"))
	volume = v if VOLUME_KEYS.has(v) else "high"
	speed = s if SPEED_KEYS.has(s) else "normal"
	hint = h if HINT_KEYS.has(h) else "guided"
	reduce_motion = bool(parsed.get("reduce_motion", false))

static func save() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"volume": volume,
		"speed": speed,
		"hint": hint,
		"reduce_motion": reduce_motion,
	}, "  "))

static func set_volume(key: String) -> void:
	volume = key if VOLUME_KEYS.has(key) else "high"
	save()

static func set_speed(key: String) -> void:
	speed = key if SPEED_KEYS.has(key) else "normal"
	save()

static func set_hint(key: String) -> void:
	hint = key if HINT_KEYS.has(key) else "guided"
	save()

static func set_reduce_motion(on: bool) -> void:
	reduce_motion = on
	save()

static func volume_db() -> float:
	match volume:
		"off":
			return -80.0
		"low":
			return -14.0
		_:
			return 0.0

static func speed_mult() -> float:
	match speed:
		"slow":
			return 1.16
		"fast":
			return 0.84
		_:
			return 1.0

static func speed_label() -> String:
	match speed:
		"slow":
			return "慢"
		"fast":
			return "快"
		_:
			return "标准"
