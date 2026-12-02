extends Control

const ScreenContext := preload("res://scripts/ScreenContext.gd")
const PROGRESS_PATH := "user://sentence_snake_progress.json"
const RESIZE_DEBOUNCE := 0.18

var data: Array = []
var progress: Dictionary = {}
var screen: Control
var backdrop: Backdrop
var current_index := 0
var current_mode := "practice"
var last_result: Dictionary = {}
var test_mode := false
var progress_path := PROGRESS_PATH
var resize_pending := false
var resize_wait := 0.0
var drill_level: Dictionary = {}
var drill_source: Dictionary = {}
var drill_idx := -1
# 分级测试：新用户先做 3 道诊断题，按失误数决定从哪一章起步，
# 避免已经有 B1 底子的玩家被迫重刷 20 关基础。
var placement_active := false
var placement_queue: Array[int] = []
var placement_mistakes: Array[int] = []
const PLACEMENT_SIZE := 3

func _ready() -> void:
	GameSettings.load_from(GameSettings.DEFAULT_PATH, false)
	_apply_cli_size()
	_apply_stretch_base()
	# 布局按 1440×900 硬编码，窗口过小会让 stretch 缩得比基准更小；锁住下限保证字号不被压缩
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_min_size(Vector2i(1280, 800))
	_load_data()
	_load_progress()
	backdrop = Backdrop.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根 Viewport 即 Window：canvas_items 下逻辑尺寸不变，但 size_changed 仍是物理窗口信号，
	# 配合 _screen_matches_viewport 里的窄屏比对即可触发切换，无需二次连接。
	get_viewport().size_changed.connect(_on_viewport_resized)
	show_menu()
	if OS.get_cmdline_user_args().has("--menu-shot"):
		await get_tree().process_frame
		await get_tree().process_frame
		await _save_shot("menu_preview.png")
		get_tree().quit(0)

func _apply_cli_size() -> void:
	var size_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			size_arg = a.substr(7)
	if size_arg == "":
		return
	var parts := size_arg.split("x")
	if parts.size() != 2:
		return
	var target := Vector2i(int(parts[0]), int(parts[1]))
	var win := get_window()
	win.size = target
	DisplayServer.window_set_size(target)
	win.position = Vector2i(40, 30)

func _load_data() -> void:
	var f := FileAccess.open("res://data/sentences.json", FileAccess.READ)
	if f == null:
		push_error("sentences.json 打开失败")
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("sentences"):
		data = parsed["sentences"]
	if data.is_empty():
		push_error("sentences.json 为空或格式错误")
		return
	for e in sentence_schema_errors(data):
		push_error("sentences.json: " + e)
	data.sort_custom(_sentence_before)

# 句子库的结构契约：关卡加载、分级测试和语法树都默认这些字段存在且类型正确。
# 语义校验（块顺序、难度曲线）由自测单独覆盖。
static func sentence_schema_errors(rows: Array) -> Array[String]:
	var errs: Array[String] = []
	for i in rows.size():
		var s = rows[i]
		if typeof(s) != TYPE_DICTIONARY:
			errs.append("sentences[%d] 不是对象" % i)
			continue
		for key in ["ls", "zh", "tag", "theme", "backbone"]:
			if not _is_filled_text(s.get(key)):
				errs.append("sentences[%d].%s 缺失或为空" % [i, key])
		var lv = s.get("level")
		if not _is_int_value(lv) or int(lv) < 1 or int(lv) > 3:
			errs.append("sentences[%d].level 必须是 1-3 的整数" % i)
		var cs = s.get("chunks")
		if typeof(cs) != TYPE_ARRAY or (cs as Array).size() < 3 or (cs as Array).size() > 6:
			errs.append("sentences[%d].chunks 必须是 3-6 个块的数组" % i)
			continue
		for j in cs.size():
			var c = cs[j]
			if typeof(c) != TYPE_DICTIONARY:
				errs.append("sentences[%d].chunks[%d] 不是对象" % [i, j])
				continue
			for key in ["en", "zh", "role"]:
				if not _is_filled_text(c.get(key)):
					errs.append("sentences[%d].chunks[%d].%s 缺失或为空" % [i, j, key])
			if not UI.ROLE_COLORS.has(str(c.get("role", ""))):
				errs.append("sentences[%d].chunks[%d].role 未知：%s" % [i, j, str(c.get("role", ""))])
			var a = c.get("attach")
			if not _is_int_value(a) or int(a) < -1 or int(a) >= j:
				errs.append("sentences[%d].chunks[%d].attach 必须指向更早的块" % [i, j])
	return errs

static func _is_filled_text(v) -> bool:
	return typeof(v) == TYPE_STRING and str(v).strip_edges() != ""

static func _is_int_value(v) -> bool:
	if typeof(v) == TYPE_INT:
		return true
	return typeof(v) == TYPE_FLOAT and float(v) == floorf(float(v))

func _sentence_before(a: Dictionary, b: Dictionary) -> bool:
	var la := int(a.get("level", 2))
	var lb := int(b.get("level", 2))
	if la != lb:
		return la < lb
	var ca: int = (a.get("chunks", []) as Array).size()
	var cb: int = (b.get("chunks", []) as Array).size()
	if ca != cb:
		return ca < cb
	return str(a.get("ls", "")) < str(b.get("ls", ""))

func _load_progress() -> void:
	progress = {}
	if FileAccess.file_exists(progress_path):
		var f := FileAccess.open(progress_path, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				progress = parsed

func _save_progress() -> void:
	var f := FileAccess.open(progress_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(progress, "  "))

func _vp() -> Vector2:
	var s := get_viewport_rect().size
	if s.x < 10.0 or s.y < 10.0:
		s = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 1440)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
		)
	return s

# ------------------------------------------------------------------ resize
func _on_viewport_resized() -> void:
	# 基准分辨率必须先随窗口切换，否则窄屏会按桌面基准重排
	_apply_stretch_base()
	if _screen_matches_viewport():
		return
	resize_pending = true
	resize_wait = RESIZE_DEBOUNCE

func _screen_matches_viewport() -> bool:
	if screen == null or not is_instance_valid(screen):
		return true
	var sw = screen.get("vw")
	var sh = screen.get("vh")
	if sw == null or sh == null:
		return true
	var vs := _vp()
	if absf(float(sw) - vs.x) >= 2.0 or absf(float(sh) - vs.y) >= 2.0:
		return false
	# canvas_items 下逻辑尺寸恒定，但窄屏断点随物理窗口变化，必须一并比较，否则窄屏永远不重建
	var have_narrow = screen.get("narrow")
	if have_narrow != null:
		return bool(have_narrow) == UI.is_narrow(vs)
	return true

func _ensure_screen_size() -> void:
	if not _screen_matches_viewport():
		_reflow(_vp())

func _process(delta: float) -> void:
	if not resize_pending:
		return
	if _screen_matches_viewport():
		resize_pending = false
		return
	resize_wait -= delta
	if resize_wait > 0.0:
		return
	resize_pending = false
	_reflow(_vp())

func _reflow(vs: Vector2) -> void:
	if screen is MenuScreen:
		var sel: int = screen.selected
		var m: String = screen.mode
		show_menu()
		var ms = screen
		ms.selected = sel
		ms.mode = m
		ms.refresh_cards()
		ms._refresh_modes()
	elif screen is PrepScreen:
		show_prep(current_index, current_mode)
	elif screen is TreeScreen:
		show_tree(last_result)
	elif screen is GameScreen:
		var snap: Dictionary = screen.snapshot()
		if str(screen.mode) == "drill" and not drill_level.is_empty():
			_open_drill(snap)
		else:
			show_game(current_index, current_mode)
			screen.restore(snap)

# ------------------------------------------------------------------ routing
func _context() -> ScreenContext:
	var c := ScreenContext.new()
	c.data = data
	c.progress = progress
	c.test_mode = test_mode
	c.save_progress = _save_progress
	return c

func _swap(s: Control) -> void:
	if screen and is_instance_valid(screen):
		screen.queue_free()
	screen = s
	add_child(s)
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not test_mode:
		UI.fade_in(s, 0.24)

func show_menu() -> void:
	# 玩家在分级过程中从死亡面板退出时，必须清掉流程状态，否则下一局的结算会被误吞
	placement_active = false
	placement_queue.clear()
	placement_mistakes.clear()
	var s := MenuScreen.new()
	s.setup(_context(), _vp())
	s.start_requested.connect(_on_menu_start)
	_swap(s)

func _on_menu_start(idx: int, mode: String) -> void:
	# 新用户首局先做分级测试；已分级用户与测试模式直接进关
	if not test_mode and not bool(progress.get("_placement_done", false)):
		start_placement()
		return
	show_prep(idx, mode)

# ------------------------------------------------------------------ 分级测试
# 3 道诊断题各测一种结构：后置定语（基础）→ 定语从句 → 宾语从句。
# 判定不看用时和分数，只看「吃错次数」——那是语序判断失败的直接信号。
func placement_sentences() -> Array[int]:
	var picks: Array[int] = []
	for i in data.size():
		if int(data[i].get("level", 1)) == 1 and str(data[i].get("tag", "")).contains("介词定语"):
			picks.append(i)
			break
	for i in data.size():
		if int(data[i].get("level", 1)) == 2 and str(data[i].get("tag", "")).contains("定语从句"):
			picks.append(i)
			break
	for i in data.size():
		if str(data[i].get("tag", "")).contains("宾语从句"):
			picks.append(i)
			break
	var i2 := 0
	while picks.size() < PLACEMENT_SIZE and i2 < data.size():
		if not picks.has(i2):
			picks.append(i2)
		i2 += 1
	return picks

func start_placement() -> void:
	placement_active = true
	placement_queue = placement_sentences()
	placement_mistakes.clear()
	_next_placement()

func _next_placement() -> void:
	if placement_queue.is_empty():
		_finish_placement()
		return
	show_game(placement_queue.pop_front(), "practice")

func _first_index_of_level(lv: int) -> int:
	for i in data.size():
		if int(data[i].get("level", 1)) == lv:
			return i
	return 0

func _finish_placement() -> void:
	placement_active = false
	var total := 0
	for m in placement_mistakes:
		total += m
	var start_at := 0
	var band := "入门阶段"
	if total <= 1:
		band = "从句阶段"
		start_at = _first_index_of_level(2)
	elif total <= 4:
		band = "基础阶段"
		start_at = _first_index_of_level(1) + 10
		if start_at >= data.size():
			start_at = 0
	progress["_placement_done"] = true
	progress["_placement_start"] = start_at
	progress["_placement_band"] = band
	progress["_placement_mistakes"] = total
	_save_progress()
	show_placement_result(start_at, band, total)
	placement_mistakes.clear()

func show_placement_result(start_at: int, band: String, total: int) -> void:
	var s = preload("res://scripts/PlacementScreen.gd").new()
	s.setup(start_at, band, total, PLACEMENT_SIZE, _vp())
	s.start_requested.connect(func(): show_prep(start_at, "practice"))
	s.from_start_requested.connect(func(): show_prep(0, "practice"))
	_swap(s)

func show_prep(idx: int, mode: String) -> void:
	current_index = idx
	current_mode = mode
	var s := PrepScreen.new()
	s.setup(idx, mode, data[idx], _vp())
	s.begin_requested.connect(func(): show_game(idx, mode))
	s.back_requested.connect(show_menu)
	_swap(s)

func show_game(idx: int, mode: String) -> void:
	current_index = idx
	current_mode = mode
	var s := GameScreen.new()
	s.setup(_context(), idx, mode, data[idx], _vp())
	s.finished.connect(_on_game_finished)
	s.retry_requested.connect(func(): show_game(idx, mode))
	s.exit_requested.connect(show_menu)
	_swap(s)

func apply_result(result: Dictionary) -> bool:
	if not bool(result.get("won", false)):
		return false
	var key := str(result.get("level_index", 0))
	var prev: Dictionary = progress.get(key, {})
	var stars := int(result.get("stars", 0))
	var score := int(result.get("score", 0))
	if stars <= int(prev.get("stars", 0)) and score <= int(prev.get("score", 0)):
		return false
	progress[key] = {
		"stars": maxi(stars, int(prev.get("stars", 0))),
		"score": maxi(score, int(prev.get("score", 0))),
	}
	return true

func _on_game_finished(result: Dictionary) -> void:
	# 分级测试期间不落进度、不进语法树，只累计失误后直接进下一题
	if placement_active:
		placement_mistakes.append(int(result.get("mistakes", 0)))
		_next_placement()
		return
	last_result = result
	if apply_result(result):
		_save_progress()
	show_tree(result)

func show_tree(result: Dictionary) -> void:
	result["total"] = data.size()
	var idx: int = int(result.get("level_index", 0))
	var s := TreeScreen.new()
	s.setup(result, data[idx], _vp())
	s.next_requested.connect(func(): _on_tree_next(idx, result))
	s.retry_requested.connect(func(): show_prep(idx, str(result.get("mode", "practice"))))
	s.drill_requested.connect(func(): show_drill(idx, result))
	s.menu_requested.connect(show_menu)
	_swap(s)

func show_drill(idx: int, source: Dictionary) -> void:
	var ids: Array = source.get("wrong_chunks", [])
	var picked: Array = []
	var seen := {}
	for id in ids:
		var i := int(id)
		if i >= 0 and i < data[idx].chunks.size() and not seen.has(i):
			seen[i] = true
			picked.append(i)
	picked.sort()
	if picked.is_empty():
		show_tree(source)
		return
	var parts: Array = []
	var en_parts: Array[String] = []
	var zh_parts: Array[String] = []
	for i in picked:
		var c: Dictionary = data[idx].chunks[i].duplicate(true)
		parts.append(c)
		en_parts.append(str(c.en))
		zh_parts.append(str(c.zh))
	drill_level = {
		"ls": " ".join(en_parts),
		"zh": " ".join(zh_parts),
		"tag": "错块重练",
		"backbone": str(data[idx].get("backbone", "")),
		"chunks": parts,
	}
	drill_source = source
	drill_idx = idx
	_open_drill()

func _open_drill(snap: Dictionary = {}) -> void:
	var s := GameScreen.new()
	s.setup(_context(), drill_idx, "drill", drill_level, _vp())
	s.tree_requested.connect(func(): show_tree(drill_source))
	s.retry_requested.connect(func(): _open_drill())
	s.exit_requested.connect(show_menu)
	_swap(s)
	if not snap.is_empty():
		s.restore(snap)

func _on_tree_next(idx: int, result: Dictionary) -> void:
	if idx + 1 < data.size():
		show_prep(idx + 1, str(result.get("mode", "practice")))
	else:
		show_menu()

func _save_shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := "d:/code/snake/en_snake/game_shots"
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(file_name))
	print("SHOT ", file_name, " ", img.get_size())

func _apply_stretch_base() -> void:
	# canvas_items 需要一个基准分辨率。桌面用 1440×900，窄屏用 390×844——
	# 若窄屏仍用桌面基准，窄屏布局会在 1440 宽的画布上铺开，行宽/换行全部失真。
	var win := get_window()
	if win == null or DisplayServer.get_name() == "headless":
		return
	var w := DisplayServer.window_get_size()
	if w.x <= 0 or w.y <= 0:
		return
	var want_narrow := UI.is_narrow(Vector2(w))
	var base := Vector2i(390, 844) if want_narrow else Vector2i(1440, 900)
	if win.content_scale_size != base:
		win.content_scale_size = base

func narrow_width(vs: Vector2) -> bool:
	# 与页面布局共用 UI.is_narrow：headless 时 window_probe 自动回落到 vs
	return UI.is_narrow(vs)
