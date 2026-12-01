extends Control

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
var test_failures := 0
var test_checks := 0
var shot_dir := ""
var test_log: Array[String] = []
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
	test_mode = OS.get_cmdline_user_args().has("--test")
	if test_mode:
		progress_path = "user://test_progress.json"
	GameSettings.load_from("user://test_settings.json" if test_mode else GameSettings.DEFAULT_PATH, test_mode)
	_apply_cli_size()
	_apply_stretch_base()
	# 布局按 1440×900 硬编码，窗口过小会让 stretch 缩得比基准更小；锁住下限保证字号不被压缩
	if not test_mode and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_min_size(Vector2i(1280, 800))
	_load_data()
	_load_progress()
	if test_mode:
		progress.clear()
	backdrop = Backdrop.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根 Viewport 即 Window：canvas_items 下逻辑尺寸不变，但 size_changed 仍是物理窗口信号，
	# 配合 _screen_matches_viewport 里的窄屏比对即可触发切换，无需二次连接。
	get_viewport().size_changed.connect(_on_viewport_resized)
	if test_mode:
		await get_tree().process_frame
		await get_tree().process_frame
		show_menu()
		await get_tree().process_frame
		_ensure_screen_size()
		resize_pending = false
		_run_tests()
	else:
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
	data.sort_custom(_sentence_before)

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
		var probe := UI.window_probe(vs)
		var expect_narrow: bool = probe.x < 980.0 or probe.x < probe.y
		return bool(have_narrow) == expect_narrow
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
	s.setup(self, data, progress, _vp())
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
	s.setup(self, start_at, band, total, PLACEMENT_SIZE, _vp())
	s.start_requested.connect(func(): show_prep(start_at, "practice"))
	s.from_start_requested.connect(func(): show_prep(0, "practice"))
	_swap(s)

func show_prep(idx: int, mode: String) -> void:
	current_index = idx
	current_mode = mode
	var s := PrepScreen.new()
	s.setup(self, idx, mode, data[idx], _vp())
	s.begin_requested.connect(func(): show_game(idx, mode))
	s.back_requested.connect(show_menu)
	_swap(s)

func show_game(idx: int, mode: String) -> void:
	current_index = idx
	current_mode = mode
	var s := GameScreen.new()
	s.setup(self, idx, mode, data[idx], _vp())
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
	s.setup(self, result, data[idx], _vp())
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
	s.setup(self, drill_idx, "drill", drill_level, _vp())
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

# ------------------------------------------------------------------ tests
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file_name: String) -> void:
	await _frames(2)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shot_dir)
	img.save_png(shot_dir.path_join(file_name))
	test_log.append("SHOT %s %s" % [file_name, str(img.get_size())])

func _check(ok: bool, msg: String) -> void:
	test_checks += 1
	if ok:
		test_log.append("PASS " + msg)
	else:
		test_failures += 1
		test_log.append("FAIL " + msg)

func _inside(r: Rect2, vp: Vector2, slack := 2.0) -> bool:
	return r.position.x >= -slack and r.position.y >= -slack and r.end.x <= vp.x + slack and r.end.y <= vp.y + slack

func _no_overlap(rects: Array) -> bool:
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			var a: Rect2 = rects[i]
			var b: Rect2 = rects[j]
			if a.intersects(b):
				return false
	return true

func _token_rects_ok(game) -> bool:
	var board: BoardView = game.board
	var boxes: Array = board.token_boxes()
	var stickers: Array = []
	for b in boxes:
		var st: Rect2 = b.sticker
		stickers.append(Rect2(board.position + st.position, st.size))
	return _no_overlap(stickers)

func _stickers_clear_cakes(game) -> bool:
	var boxes: Array = game.board.token_boxes()
	for i in boxes.size():
		var st: Rect2 = boxes[i].sticker
		for j in boxes.size():
			if i == j:
				continue
			var cake: Rect2 = boxes[j].cake
			if st.intersects(cake):
				return false
	return true

func _tree_text_ok(tree) -> bool:
	for ref in tree.card_refs:
		var card: Control = ref.card
		var r: Rect2 = card.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			return false
		for key in ["en", "zh"]:
			var lab: Label = ref[key]
			var lr: Rect2 = lab.get_global_rect()
			if lr.position.x < r.position.x - 1.0 or lr.end.x > r.end.x + 1.0:
				return false
			if lr.position.y < r.position.y - 1.0 or lr.end.y > r.end.y + 1.0:
				return false
	return true

func _card_rects(tree) -> Array:
	var out: Array = []
	for ref in tree.card_refs:
		out.append(ref.card.get_global_rect())
	return out

func _mobile_tree_width_ok(tree, vs: Vector2) -> bool:
	for ref in tree.card_refs:
		var r: Rect2 = ref.card.get_global_rect()
		if r.position.x < 8.0 or r.end.x > vs.x - 8.0 + 1.0:
			return false
	return true

func _apply_stretch_base() -> void:
	# canvas_items 需要一个基准分辨率。桌面用 1440×900，窄屏用 390×844——
	# 若窄屏仍用桌面基准，窄屏布局会在 1440 宽的画布上铺开，行宽/换行全部失真。
	var win := get_window()
	if win == null or DisplayServer.get_name() == "headless":
		return
	var w := DisplayServer.window_get_size()
	if w.x <= 0 or w.y <= 0:
		return
	var want_narrow: bool = float(w.x) < 980.0 or float(w.x) < float(w.y)
	var base := Vector2i(390, 844) if want_narrow else Vector2i(1440, 900)
	if win.content_scale_size != base:
		win.content_scale_size = base

func narrow_width(vs: Vector2) -> bool:
	# 必须与 GameScreen 的判定同源：canvas_items 下逻辑视口恒为基准尺寸，
	# 只有物理窗口能反映真实窄屏（headless 时 window_probe 自动回落到 vs）
	vs = UI.window_probe(vs)
	return vs.x < 980.0 or vs.x < vs.y

func _run_tests() -> void:
	var vs := _vp()
	var tag := "%dx%d" % [int(vs.x), int(vs.y)]
	shot_dir = "d:/code/snake/en_snake/game_shots/" + tag
	DirAccess.make_dir_recursive_absolute(shot_dir)
	await _frames(2)

	_check(data.size() >= 50, "data: %d sentences (50+)" % data.size())
	_check(screen is MenuScreen, "screen: menu shown")
	var menu = screen
	_check(menu.onboarding_layer != null, "onboard: first launch guide shown")
	if menu.onboarding_layer != null and menu.onboarding_panel != null:
		_check(_inside(menu.onboarding_panel.get_global_rect(), vs), "onboard: panel inside viewport")
	await _shot("0_onboarding.png")
	menu._dismiss_onboarding()
	await _frames(1)
	_check(menu.onboarding_layer == null, "onboard: guide dismissed")
	_check(bool(progress.get("_onboarded", false)), "onboard: dismissed state saved")
	_check(menu.cards.size() == data.size(), "menu: %d sentence cards" % data.size())
	_check(menu.mode == "practice", "menu: default mode is practice")
	_check(_inside(menu.start_btn.get_global_rect(), vs), "menu: start button inside viewport")
	_check(menu.start_btn.get_global_rect().size.x > 120, "menu: start button width")
	await _shot("1_menu.png")

	var first_count: int = (data[0].chunks as Array).size()
	menu._select(0)
	menu._start_pressed()
	await _frames(2)
	_check(screen is PrepScreen, "screen: prep after start")
	var prep = screen
	_check(prep.chunk_rows.size() == first_count, "prep: %d chunk rows" % first_count)
	_check(prep.primary_btn != null and _inside(prep.primary_btn.get_global_rect(), vs), "prep: primary button inside viewport")
	var prep_rows_ok := true
	for row in prep.chunk_rows:
		var r: Rect2 = row.get_global_rect()
		if r.size.x < 120.0:
			prep_rows_ok = false
		if not narrow_width(vs):
			if not _inside(r, vs):
				prep_rows_ok = false
		elif r.position.x < -2 or r.end.x > vs.x + 2:
			prep_rows_ok = false
	_check(prep_rows_ok, "prep: chunk rows within width")
	await _shot("2_prep.png")

	prep.begin_requested.emit()
	await _frames(2)
	_check(screen is GameScreen, "screen: game after prep")
	var game = screen
	_check(game.state == "countdown", "game: starts with countdown")
	_check(game.tokens.size() == first_count, "game: %d food tokens" % first_count)
	game.debug_skip_countdown()
	await _frames(2)
	_check(game.state == "playing", "game: countdown can finish")
	_check(_token_rects_ok(game), "game: food stickers/cakes do not overlap")
	var boxes: Array = game.board.token_boxes()
	var boxes_inside := true
	for b in boxes:
		var st: Rect2 = b.sticker
		if st.position.x < 0 or st.end.x > game.board.size.x + 0.5 or st.end.y > game.board.size.y + 0.5:
			boxes_inside = false
	_check(boxes_inside, "game: stickers stay inside board")
	await _shot("3_game.png")

	game.debug_wrong()
	_check(game.mistakes == 1, "practice: wrong eat counts a mistake")
	_check(game.lives == 3, "practice: wrong eat does not cost a life")
	_check(game.eaten == 0, "practice: wrong eat does not advance")
	game.debug_eat_next()
	game.debug_eat_next()
	game.debug_eat_next()
	await _frames(2)
	_check(game.eaten == 3, "game: 3 correct chunks eaten")
	_check(game.score > 0, "game: score increases")
	_check(game.body.size() == 6, "game: one segment per chunk")
	await _shot("4_game_mid.png")

	game.debug_pause()
	_check(game.state == "paused", "game: pause works")
	await _shot("5_pause.png")
	game.debug_pause()
	_check(game.state == "playing", "game: resume works")

	for i in first_count - 3:
		game.debug_eat_next()
	await get_tree().create_timer(0.45).timeout
	_check(screen is TreeScreen, "screen: tree after finishing")
	var tree = screen
	_check(tree.node_rects.size() == first_count + 1, "tree: root + %d chunk nodes" % first_count)
	if not narrow_width(vs):
		_check(_no_overlap(tree.node_rects), "tree: cards do not overlap")
		var tree_ok := true
		for r in tree.node_rects:
			var rr: Rect2 = r
			if rr.position.x < -1 or rr.end.x > tree.tree_size.x + 1 or rr.position.y < -1 or rr.end.y > tree.tree_size.y + 1:
				tree_ok = false
		_check(tree_ok, "tree: cards stay inside tree area")
	await _shot("6_tree.png")

	show_menu()
	await _frames(2)
	menu = screen
	menu._select(2)
	menu._mode_pressed("challenge")
	menu._start_pressed()
	await _frames(2)
	prep = screen
	prep.begin_requested.emit()
	await _frames(2)
	game = screen
	game.debug_skip_countdown()
	await _frames(1)
	game.debug_wrong()
	game.debug_wrong()
	game.debug_wrong()
	_check(game.lives == 0, "challenge: 3 wrong eats empty lives")
	_check(game.state == "dead", "challenge: game over after lives gone")
	await _shot("7_challenge_dead.png")

	show_menu()
	await _frames(2)
	menu = screen
	menu._select(1)
	menu._start_pressed()
	await _frames(2)
	prep = screen
	prep.begin_requested.emit()
	await _frames(2)
	game = screen
	game.debug_skip_countdown()
	await _frames(1)
	game.debug_wall()
	_check(game.state == "dead", "game: wall collision ends the run")
	await _shot("8_wall_dead.png")

	show_menu()
	await _frames(2)
	await _shot("9_menu_after.png")

	await _test_data(vs)
	await _test_all_levels(vs)
	await _test_rules(vs)
	await _test_settings(vs)
	await _test_hints(vs)
	await _test_difficulty(vs)
	await _test_progress(vs)
	await _test_drill(vs)
	await _test_audio(vs)
	await _test_tree_select(vs)
	await _test_long_chunks(vs)
	await _test_placement(vs)
	await _test_resize(vs)

	GameSettings.volume = "high"
	GameSettings.speed = "normal"
	GameSettings.reduce_motion = false
	if FileAccess.file_exists("user://test_settings.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_settings.json"))
	if FileAccess.file_exists(progress_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(progress_path))

	test_log.append("RESULT checks=%d failures=%d size=%s" % [test_checks, test_failures, tag])
	var f := FileAccess.open(shot_dir.path_join("test_log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(test_log) + "\n")
	for line in test_log:
		print(line)
	print("TEST %s %s" % ["PASS" if test_failures == 0 else "FAIL", tag])
	get_tree().quit(1 if test_failures > 0 else 0)

# ------------------------------------------------------------------ extended tests
func _test_all_levels(vs: Vector2) -> void:
	for idx in data.size():
		show_game(idx, "practice")
		await _frames(2)
		var g = screen as GameScreen
		_check(g is GameScreen, "layout %d: game opens" % (idx + 1))
		if not (g is GameScreen):
			continue
		g.debug_skip_countdown()
		await _frames(1)
		var boxes: Array = g.board.token_boxes()
		_check(boxes.size() == g.tokens.size(), "layout %d: %d token boxes" % [idx + 1, g.tokens.size()])
		var sizes_ok := true
		var board_ok := true
		for b in boxes:
			var st: Rect2 = b.sticker
			var cake: Rect2 = b.cake
			if st.size.x <= 4.0 or st.size.y <= 4.0 or cake.size.x <= 4.0 or cake.size.y <= 4.0:
				sizes_ok = false
			if st.position.x < 8.0 or st.end.x > g.board.size.x - 8.0 or st.position.y < -1.0 or st.end.y > g.board.size.y + 1.0:
				board_ok = false
			if cake.position.x < -1.0 or cake.end.x > g.board.size.x + 1.0 or cake.position.y < -1.0 or cake.end.y > g.board.size.y + 1.0:
				board_ok = false
		_check(sizes_ok, "layout %d: sticker/cake sizes" % (idx + 1))
		_check(board_ok, "layout %d: tokens inside board" % (idx + 1))
		_check(_token_rects_ok(g), "layout %d: stickers do not overlap" % (idx + 1))
		_check(_stickers_clear_cakes(g), "layout %d: stickers clear other cakes" % (idx + 1))

		var res := {
			"won": true,
			"level_index": idx,
			"mode": "practice",
			"stars": 3,
			"score": 1234,
			"time": 12.0,
			"mistakes": 0,
			"best_combo": 3,
		}
		show_tree(res)
		await _frames(2)
		var tree = screen as TreeScreen
		_check(tree.card_refs.size() == data[idx].chunks.size() + 1, "layout %d: tree %d cards" % [idx + 1, data[idx].chunks.size() + 1])
		_check(_tree_text_ok(tree), "layout %d: tree text inside cards" % (idx + 1))
		if narrow_width(vs):
			_check(_no_overlap(_card_rects(tree)), "layout %d: mobile tree cards do not overlap" % (idx + 1))
			_check(_mobile_tree_width_ok(tree, vs), "layout %d: mobile tree fits width" % (idx + 1))
		else:
			_check(_no_overlap(tree.node_rects), "layout %d: tree cards do not overlap" % (idx + 1))
		if idx == data.size() - 1:
			await _shot("14_tree_last.png")

func _test_rules(vs: Vector2) -> void:
	var six := 0
	for i in data.size():
		if (data[i].chunks as Array).size() == 6:
			six = i
			break
	show_game(0, "practice")
	await _frames(2)
	var g = screen as GameScreen
	g.debug_skip_countdown()
	await _frames(1)

	g.set_dir(Vector2i.LEFT)
	_check(g.queue.is_empty(), "input: reverse direction ignored")
	g.set_dir(Vector2i.RIGHT)
	_check(g.queue.is_empty(), "input: same direction ignored")
	g.set_dir(Vector2i.UP)
	_check(g.queue.size() == 1 and g.queue[-1] == Vector2i.UP, "input: perpendicular direction queued")
	g.set_dir(Vector2i.DOWN)
	_check(g.queue.size() == 1, "input: reverse of queued direction ignored")
	g.set_dir(Vector2i.LEFT)
	_check(g.queue.size() == 2, "input: second turn queued")
	g.set_dir(Vector2i.DOWN)
	_check(g.queue.size() == 3, "input: third turn queued (buffer depth 3)")
	# 用 LEFT 测上限：它既不是 DOWN 的反向也不等于 last，唯一可能被拒的原因就是队列已满
	g.set_dir(Vector2i.LEFT)
	_check(g.queue.size() == 3, "input: turn queue capped at 3")

	show_game(0, "practice")
	await _frames(2)
	g = screen
	g.debug_skip_countdown()
	await _frames(1)
	g.debug_eat_next()
	g.debug_eat_next()
	g.debug_eat_next()
	_check(g.combo == 3 and g.best_combo == 3, "combo: 3 consecutive eats")
	_check(g.score == 360, "score: combo bonus stacking")
	_check(g.step_interval < GameScreen.BASE_STEP, "speed: interval decreases after eating")
	_check(g.body.size() == 6, "snake: body grows one segment per chunk")

	g.debug_pause()
	var t0: float = g.elapsed
	await get_tree().create_timer(0.2).timeout
	_check(absf(g.elapsed - t0) < 0.001, "pause: timer frozen while paused")
	g.debug_pause()
	_check(g.state == "playing", "pause: resume returns to playing")

	g.debug_self_hit()
	_check(g.state == "dead" and g.dead_reason == "撞到自己了", "rules: self collision ends the run")

	show_game(0, "challenge")
	await _frames(2)
	g = screen
	g.debug_skip_countdown()
	await _frames(1)
	g.debug_wrong()
	_check(g.lives == 2 and g.state == "playing", "challenge: one mistake costs exactly 1 life")
	g.debug_eat_next()
	_check(g.lives == 2 and g.eaten == 1, "challenge: correct eat keeps lives")
	g.debug_wrong()
	g.debug_wrong()
	_check(g.lives == 0 and g.state == "dead", "challenge: lives empty ends the run")

	GameSettings.hint = "recall"
	var r0: Dictionary = await _win_run(six, "practice", 0)
	_check(int(r0.get("stars", 0)) == 3, "stars: 0 mistakes gives 3 in recall")
	_check(int(r0.get("score", 0)) == 900 and int(r0.get("best_combo", 0)) == 6, "stars: full run score/combo")
	await _win_run(six, "practice", 1)
	_check(int(last_result.get("stars", 0)) == 2, "stars: 1 mistake gives 2")
	await _win_run(six, "practice", 2)
	_check(int(last_result.get("stars", 0)) == 1, "stars: 2 mistakes gives 1")
	await _win_run(six, "practice", 3)
	_check(int(last_result.get("stars", 0)) == 1, "stars: 3 mistakes floors at 1")
	GameSettings.hint = "guided"
	await _win_run(six, "practice", 0)
	_check(int(last_result.get("stars", 0)) == 2, "stars: guided caps at 2")

func _win_run(level_idx: int, mode: String, mistakes: int) -> Dictionary:
	show_game(level_idx, mode)
	await _frames(2)
	var g = screen as GameScreen
	g.debug_skip_countdown()
	await _frames(1)
	for i in mistakes:
		g.debug_wrong()
	for i in g.count:
		g.debug_eat_next()
	await get_tree().create_timer(0.32).timeout
	return last_result.duplicate(true)

func _test_progress(vs: Vector2) -> void:
	progress.clear()
	var base := {"won": true, "level_index": 3, "mode": "practice", "stars": 2, "score": 500}
	_check(apply_result(base), "progress: first result stored")
	_check(not apply_result({"won": true, "level_index": 3, "mode": "practice", "stars": 1, "score": 400}), "progress: worse result ignored")
	_check(apply_result({"won": true, "level_index": 3, "mode": "practice", "stars": 3, "score": 450}), "progress: better stars stored")
	_check(int(progress["3"]["stars"]) == 3 and int(progress["3"]["score"]) == 500, "progress: best stars and score merged")
	_check(not apply_result({"won": false, "level_index": 4, "mode": "practice", "stars": 3, "score": 900}), "progress: lost run not stored")
	_save_progress()
	progress = {}
	_load_progress()
	_check(int(progress.get("3", {}).get("stars", 0)) == 3, "progress: stars survive reload")
	_check(int(progress.get("3", {}).get("score", 0)) == 500, "progress: score survives reload")
	progress["_onboarded"] = true
	_save_progress()
	show_menu()
	await _frames(2)
	var menu = screen
	var lit := 0
	for l in menu.cards[3]["star_labels"]:
		if l.get_theme_color("font_color") == UI.LEMON:
			lit += 1
	_check(lit == 3, "progress: menu shows stored stars")
	await _shot("9_menu_progress.png")

func _test_data(vs: Vector2) -> void:
	var meta_ok := true
	var order_ok := true
	var attach_ok := true
	var sorted_ok := true
	var themes := {}
	var prev_level := 0
	for i in data.size():
		var s: Dictionary = data[i]
		var lv := int(s.get("level", 0))
		if lv < 1 or lv > 3 or str(s.get("theme", "")) == "" or str(s.get("backbone", "")) == "":
			meta_ok = false
		themes[str(s.get("theme", ""))] = true
		if lv < prev_level:
			sorted_ok = false
		prev_level = maxi(prev_level, lv)
		var cs: Array = s.get("chunks", [])
		if cs.size() < 3 or cs.size() > 6:
			meta_ok = false
		var cursor := 0
		var mains := 0
		for j in cs.size():
			var c: Dictionary = cs[j]
			var pos := str(s.ls).find(str(c.get("en", "")), cursor)
			if pos < 0:
				order_ok = false
			else:
				cursor = pos + str(c.en).length()
			if not UI.ROLE_COLORS.has(str(c.get("role", ""))):
				meta_ok = false
			var a := int(c.get("attach", -1))
			if a < -1 or a >= cs.size() or a >= j:
				attach_ok = false
			if a == -1:
				mains += 1
		if mains == 0:
			attach_ok = false
	_check(meta_ok, "data: metadata and role fields")
	_check(order_ok, "data: chunks follow sentence order")
	_check(attach_ok, "data: attachments point to earlier chunks")
	_check(sorted_ok, "data: levels sorted for difficulty curve")
	_check(themes.size() >= 4, "data: %d themes" % themes.size())
	show_prep(data.size() - 1, "practice")
	await _frames(2)
	await _shot("13_prep_hard.png")
	show_menu()
	await _frames(2)

func _base_step_for(idx: int, mode: String) -> float:
	show_game(idx, mode)
	await _frames(2)
	var g = screen as GameScreen
	if g == null:
		return 0.0
	return g.base_step()

func _test_settings(vs: Vector2) -> void:
	_check(GameSettings.volume == "high" and GameSettings.speed == "normal" and GameSettings.hint == "guided" and not GameSettings.reduce_motion, "settings: test defaults")
	show_menu()
	await _frames(2)
	var menu = screen
	_check(menu.settings_btn != null, "settings: menu entry exists")
	menu._show_settings()
	await _frames(1)
	_check(menu.settings_layer != null and menu.settings_panel != null, "settings: panel opens")
	if menu.settings_panel != null:
		_check(_inside(menu.settings_panel.get_global_rect(), vs), "settings: panel inside viewport")
	_check(menu.settings_buttons.size() == 11, "settings: 11 option buttons")
	await _shot("10_settings.png")
	menu._settings_pick("volume", "off")
	_check(GameSettings.volume == "off", "settings: volume off stored")
	menu._settings_pick("hint", "recall")
	_check(GameSettings.hint == "recall", "settings: hint mode stored")
	_check(menu.settings_buttons["hint:recall"].get_theme_color("font_color") == UI.INK, "settings: active option highlighted")
	menu._close_settings()
	await _frames(1)
	_check(menu.settings_layer == null, "settings: panel closes")

	show_game(0, "practice")
	await _frames(1)
	var g = screen as GameScreen
	_check(g.audio_ok.volume_db <= -60.0 and g.audio_bad.volume_db <= -60.0 and g.audio_tick.volume_db <= -60.0, "settings: mute applied to game audio")
	_check(GameSettings.volume_db() <= -60.0, "settings: mute maps to silent db")

	show_menu()
	await _frames(2)
	menu = screen
	menu._show_settings()
	menu._settings_pick("speed", "fast")
	menu._close_settings()
	var fast := await _base_step_for(0, "practice")
	show_menu()
	await _frames(2)
	menu = screen
	menu._show_settings()
	menu._settings_pick("speed", "slow")
	menu._close_settings()
	var slow := await _base_step_for(0, "practice")
	_check(fast < GameScreen.BASE_STEP, "settings: fast speed shortens step")
	_check(slow > GameScreen.BASE_STEP, "settings: slow speed lengthens step")

	show_menu()
	await _frames(2)
	menu = screen
	menu._show_settings()
	menu._settings_pick("speed", "normal")
	menu._settings_pick("motion", "low")
	_check(GameSettings.reduce_motion, "settings: reduce motion stored")
	menu._settings_pick("volume", "low")
	menu._settings_pick("hint", "blind")
	menu._close_settings()
	GameSettings.volume = "high"
	GameSettings.speed = "normal"
	GameSettings.hint = "guided"
	GameSettings.reduce_motion = false
	GameSettings.load_from("user://test_settings.json")
	_check(GameSettings.volume == "low" and GameSettings.speed == "normal" and GameSettings.hint == "blind" and GameSettings.reduce_motion, "settings: values survive reload")

	show_game(0, "practice")
	await _frames(1)
	g = screen as GameScreen
	g.shake_amt = 0.8
	await _frames(2)
	_check(g.shake_amt == 0.0 and g.board.position == g.board_home, "settings: reduce motion removes shake")
	_check(GameSettings.volume_db() < -10.0, "settings: low volume is quieter")

	GameSettings.set_volume("high")
	GameSettings.set_speed("normal")
	GameSettings.set_hint("guided")
	GameSettings.set_reduce_motion(false)
	show_menu()
	await _frames(2)
	menu = screen
	menu._show_help()
	await _frames(1)
	await _shot("18_help.png")
	if menu.help_layer and is_instance_valid(menu.help_layer):
		menu.help_layer.queue_free()
	await _frames(1)

func _test_hints(vs: Vector2) -> void:
	var idx := 0
	for i in data.size():
		if (data[i].chunks as Array).size() >= 5:
			idx = i
			break
	GameSettings.hint = "guided"
	show_game(idx, "practice")
	await _frames(1)
	var g = screen as GameScreen
	_check(g.hint_mode == "guided" and g.hint_btn == null, "hints: guided has no hint button")
	_check(g.next_visible(), "hints: guided shows next")
	if narrow_width(vs):
		_check(g.next_en.text == data[idx].chunks[0].en, "hints: guided next text visible")
	else:
		_check(g.order_rows.size() > 0 and g.order_rows[0].en.text == data[idx].chunks[0].en, "hints: guided order visible")

	GameSettings.hint = "recall"
	show_game(idx, "practice")
	await _frames(1)
	g = screen as GameScreen
	_check(g.hint_mode == "recall" and g.hint_btn != null, "hints: recall exposes hint button")
	_check(not g.next_visible(), "hints: recall hides next by default")
	_check(g.next_en.text.begins_with("？"), "hints: recall masks next text")
	await _shot("16_hint_recall.png")
	if not narrow_width(vs):
		_check(g.order_rows.size() > 0 and g.order_rows[0].en.text == "•••", "hints: recall masks order rows")
	g.debug_skip_countdown()
	await _frames(1)
	g._use_hint()
	_check(g.hints == 1 and g.hint_timer > 0.0 and g.next_visible(), "hints: hint reveals next")
	await _shot("19_hint_reveal.png")
	g.hint_timer = 0.01
	await get_tree().create_timer(0.08).timeout
	_check(not g.next_visible(), "hints: hint expires")
	for i in g.count:
		g.debug_eat_next()
	await get_tree().create_timer(0.4).timeout
	_check(int(last_result.get("hints", 0)) == 1 and int(last_result.get("stars", 0)) == 2, "hints: using hint costs a star")

	GameSettings.hint = "blind"
	show_game(idx, "practice")
	await _frames(1)
	g = screen as GameScreen
	_check(g.hint_mode == "blind" and g.hint_btn != null, "hints: blind exposes hint button")
	_check(g.zh_title.text.contains("隐藏"), "hints: blind hides Chinese")
	await _shot("17_hint_blind.png")
	if not narrow_width(vs):
		_check(g.order_rows.size() > 0 and g.order_rows[0].en.text == "•••", "hints: blind masks order rows")
	show_menu()
	await _frames(2)
	GameSettings.hint = "guided"

func _test_difficulty(vs: Vector2) -> void:
	var first := await _base_step_for(0, "practice")
	var last := await _base_step_for(data.size() - 1, "practice")
	_check(last < first, "difficulty: last level is faster than first")
	var last_challenge := await _base_step_for(data.size() - 1, "challenge")
	_check(last_challenge < last, "difficulty: challenge adds extra speed")
	var g = screen as GameScreen
	_check(absf(g.step_interval - g.base_step()) < 0.0001, "difficulty: round starts at base speed")
	_check(last < GameScreen.BASE_STEP, "difficulty: later levels beat base step")

func _test_drill(vs: Vector2) -> void:
	var idx := 0
	for i in data.size():
		if (data[i].chunks as Array).size() >= 5:
			idx = i
			break
	var res: Dictionary = await _win_run(idx, "practice", 2)
	var wrong: Array = res.get("wrong_chunks", [])
	_check(wrong.size() == 2, "drill: wrong chunks recorded")
	var tree = screen as TreeScreen
	_check(tree is TreeScreen and tree.drill_btn != null, "drill: tree shows replay button")
	if tree is TreeScreen and tree.drill_btn != null:
		tree.drill_requested.emit()
		await _frames(2)
		var g = screen as GameScreen
		_check(g is GameScreen and g.mode == "drill", "drill: mini round starts")
		if g is GameScreen:
			_check(g.count == wrong.size() and g.tokens.size() == wrong.size(), "drill: only wrong chunks appear")
			var drill_count: int = g.count
			_reflow(Vector2(1440, 900) if narrow_width(vs) else Vector2(390, 844))
			await _frames(2)
			var ref = screen as GameScreen
			_check(ref != null and ref.mode == "drill" and ref.count == drill_count, "drill: survives layout reflow")
			_reflow(vs)
			await _frames(2)
			g = screen as GameScreen
			g.debug_skip_countdown()
			await _frames(1)
			g.debug_wrong()
			_check(g.lives == GameScreen.LIVES_MAX and g.state == "playing", "drill: mistakes cost no life")
			for i in g.count:
				g.debug_eat_next()
			await get_tree().create_timer(0.45).timeout
			_check(g.state == "won" and g.drill_complete and g.drill_tree_btn != null, "drill: completion overlay")
			await _shot("11_drill_done.png")
			if g.drill_tree_btn != null:
				g.drill_tree_btn.pressed.emit()
			await _frames(2)
			_check(screen is TreeScreen, "drill: returns to syntax tree")
			await _shot("12_tree_drill.png")
	await _win_run(idx, "practice", 0)
	tree = screen as TreeScreen
	_check(tree is TreeScreen and tree.drill_btn == null, "drill: hidden when no mistakes")

func _test_placement(vs: Vector2) -> void:
	# 新用户入口：未分级时点「开始」必须进分级，而不是直接进准备页
	var saved_test := test_mode
	test_mode = false
	progress.erase("_placement_done")
	_on_menu_start(0, "practice")
	test_mode = saved_test
	_check(placement_active, "placement: new user routed into placement")
	_check(placement_queue.size() == PLACEMENT_SIZE - 1, "placement: first question auto-started")
	show_menu()
	await _frames(3)
	_check(not placement_active, "placement: leaving aborts the flow")
	_check(placement_queue.is_empty(), "placement: queue cleared on abort")

	# 完整流程：三题依次结算，中途不落进度、不进语法树，第三题后自动出结果页
	progress.erase("_placement_done")
	start_placement()
	await _frames(3)
	_check(placement_queue.size() == PLACEMENT_SIZE - 1, "placement: flow starts on question 1")
	_on_game_finished({"won": true, "mistakes": 0, "level_index": 0})
	await _frames(2)
	_check(placement_queue.size() == PLACEMENT_SIZE - 2, "placement: advances after question 1")
	_on_game_finished({"won": true, "mistakes": 1, "level_index": 0})
	await _frames(2)
	_on_game_finished({"won": true, "mistakes": 0, "level_index": 0})
	await _frames(3)
	_check(bool(progress.get("_placement_done", false)), "placement: three answers finish the flow")
	_check(not placement_active, "placement: flow inactive after third answer")
	_check(screen != null and screen.has_method("_band_line"), "placement: result screen shown after third")
	show_menu()
	await _frames(2)

	var picks := placement_sentences()
	_check(picks.size() == PLACEMENT_SIZE, "placement: picks three questions")
	_check(picks[0] != picks[1] and picks[1] != picks[2] and picks[0] != picks[2], "placement: no duplicate questions")
	_check(str(data[picks[0]].tag).contains("介词定语"), "placement: q1 tests postpositive modifier")
	_check(str(data[picks[1]].tag).contains("定语从句"), "placement: q2 tests relative clause")
	_check(str(data[picks[2]].tag).contains("宾语从句"), "placement: q3 tests object clause")

	# 几乎无失误 → 从句阶段，起点落在 level 2 首句
	placement_active = true
	placement_mistakes = [0, 0, 1]
	_finish_placement()
	await _frames(3)
	_check(bool(progress.get("_placement_done", false)), "placement: completion persisted")
	_check(str(progress.get("_placement_band", "")) == "从句阶段", "placement: clean run lands in clause band")
	_check(int(progress.get("_placement_start", -1)) == _first_index_of_level(2), "placement: clean run starts at level 2")
	var shown: bool = screen != null and screen.has_method("_band_line")
	_check(shown, "placement: result screen shown")
	if shown:
		await _shot("23_placement_result.png")
		screen.start_requested.emit()
		await _frames(2)
		_check(screen is PrepScreen, "placement: start button opens prep")

	# 中等失误 → 基础阶段（level 1 后半段）
	placement_active = true
	placement_mistakes = [2, 1, 1]
	_finish_placement()
	await _frames(3)
	_check(str(progress.get("_placement_band", "")) == "基础阶段", "placement: mid run lands in basic band")
	_check(int(progress.get("_placement_start", 0)) == _first_index_of_level(1) + 10, "placement: mid run skips first ten levels")

	# 大量失误 → 入门阶段，从第 1 关开始
	placement_active = true
	placement_mistakes = [3, 3, 2]
	_finish_placement()
	await _frames(3)
	_check(str(progress.get("_placement_band", "")) == "入门阶段", "placement: rough run lands in intro band")
	_check(int(progress.get("_placement_start", -1)) == 0, "placement: rough run starts at level 1")

	# 分档边界必须闭合：0–1 / 2–4 / 5+，不允许某一档落空
	_check(not placement_active, "placement: flow cleared after finish")
	progress.erase("_placement_done")
	progress.erase("_placement_start")
	progress.erase("_placement_band")
	progress.erase("_placement_mistakes")
	placement_mistakes.clear()
	show_menu()
	await _frames(2)

func _test_resize(vs: Vector2) -> void:
	var original := DisplayServer.window_get_size()
	var target := Vector2i(1440, 900) if narrow_width(vs) else Vector2i(390, 844)
	show_game(0, "practice")
	await _frames(2)
	var g = screen as GameScreen
	g.debug_skip_countdown()
	g.debug_eat_next()
	g.debug_eat_next()
	await _frames(1)
	var eaten_before: int = g.eaten
	var score_before: int = g.score
	var interval_before: float = g.step_interval
	DisplayServer.window_set_size(target)
	await get_tree().create_timer(0.65).timeout
	var vs2 := _vp()
	# 基准分辨率随窗口切换：桌面 1440×900、窄屏 390×844，再整体等比缩放
	var ws := DisplayServer.window_get_size()
	_check(absf(float(ws.x) - float(target.x)) <= 2.0 and absf(float(ws.y) - float(target.y)) <= 2.0, "resize: window size applied")
	var want_narrow: bool = target.x < 980 or target.x < target.y
	var base := Vector2(390, 844) if want_narrow else Vector2(1440, 900)
	_check(absf(vs2.x - base.x) <= 2.0 and absf(vs2.y - base.y) <= 2.0, "resize: base resolution follows window")
	_check(screen is GameScreen, "resize: game screen rebuilt")
	if screen is GameScreen:
		g = screen
		_check(g.eaten == eaten_before and g.score == score_before, "resize: game progress preserved")
		_check(absf(g.step_interval - interval_before) < 0.0001, "resize: speed preserved")
		_check(g.narrow == (target.x < 980 or target.x < target.y), "resize: layout mode matches window")
		_check(g.state == "playing", "resize: playing state restored")
		_check(_token_rects_ok(g), "resize: stickers clean after reflow")
		_check(_stickers_clear_cakes(g), "resize: stickers clear cakes after reflow")
		var boxes: Array = g.board.token_boxes()
		var inside := true
		for b in boxes:
			var st: Rect2 = b.sticker
			if st.position.x < 8.0 or st.end.x > g.board.size.x - 8.0:
				inside = false
		_check(inside, "resize: tokens inside new board")
		_check(_inside(Rect2(g.board.position, g.board.size), vs2), "resize: board inside viewport")
		_check(g.body.size() >= 3, "resize: snake body valid")
	DisplayServer.window_set_size(original)
	await get_tree().create_timer(0.65).timeout
	_check(screen is GameScreen and screen.eaten == eaten_before, "resize: progress kept after restore")
	show_menu()
	await _frames(2)
	_check(_inside(screen.start_btn.get_global_rect(), _vp()), "resize: menu fits after restore")

func _test_audio(vs: Vector2) -> void:
	var bus = get_node_or_null("/root/AudioBus")
	_check(bus != null, "audio: AudioBus autoload present")
	if bus == null:
		return
	_check(bus.player_count() == 2, "audio: one bgm + one click player")
	_check(bus.bgm != null and bus.bgm.stream is AudioStreamWAV, "audio: bgm stream generated")
	if bus.bgm != null and bus.bgm.stream is AudioStreamWAV:
		_check(bus.bgm.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "audio: bgm stream loops")
		_check(bus.bgm.stream.loop_end > 0, "audio: bgm loop length set")
	_check(bus.bgm_playing(), "audio: bgm playing")
	bus.play_click()
	await _frames(1)

	GameSettings.volume = "off"
	await _frames(3)
	_check(bus.bgm_volume_db() <= -60.0 and bus.click_volume_db() <= -60.0, "audio: mute follows settings")
	GameSettings.volume = "low"
	await _frames(3)
	_check(bus.bgm_volume_db() < -5.0 and bus.bgm_volume_db() > -60.0, "audio: low volume is quieter")
	GameSettings.volume = "high"
	await _frames(3)
	_check(bus.bgm_volume_db() > -12.0, "audio: high volume restored")

	show_menu()
	await _frames(1)
	show_prep(0, "practice")
	await _frames(1)
	show_game(0, "practice")
	await _frames(1)
	_check(get_node_or_null("/root/AudioBus") == bus and bus.player_count() == 2, "audio: no stacking across scenes")
	var g = screen as GameScreen
	_check(g != null and g.audio_win != null and g.audio_win.stream is AudioStreamWAV, "audio: level-up sound ready")
	if g != null:
		g.audio_win.play()
		bus.play_click()
		await _frames(1)
		_check(g.audio_win.volume_db > -60.0, "audio: game effects follow volume")
	show_menu()
	await _frames(1)

func _test_tree_select(vs: Vector2) -> void:
	var idx := -1
	var att_total := 0
	for i in data.size():
		var cs: Array = data[i].chunks
		var att := 0
		for c in cs:
			if int(c.attach) >= 0:
				att += 1
		if cs.size() >= 5 and att >= 2:
			idx = i
			att_total = att
			break
	_check(idx >= 0, "tree select: sample level with attachments")
	if idx < 0:
		return
	var res := {
		"won": true,
		"level_index": idx,
		"mode": "practice",
		"stars": 3,
		"score": 1200,
		"time": 20.0,
		"mistakes": 0,
		"best_combo": 5,
		"total": data.size(),
	}
	show_tree(res)
	await _frames(2)
	var tree = screen as TreeScreen
	_check(tree is TreeScreen and tree.selected_chunk == -1, "tree select: no initial selection")
	if not (tree is TreeScreen):
		return
	var n: int = data[idx].chunks.size()
	_check(tree.node_cards.size() == n and tree.node_buttons.size() == n, "tree select: every chunk has a click target")
	var root_ref = null
	for ref in tree.card_refs:
		if int(ref["idx"]) == -1:
			root_ref = ref
	_check(root_ref != null and bool(root_ref["is_root"]), "tree select: root node not mapped to chunk")

	tree.node_buttons[1].pressed.emit()
	await _frames(1)
	_check(tree.selected_chunk == 1, "tree select: click selects chunk node")
	var sb1: StyleBoxFlat = tree.node_cards[1].get_theme_stylebox("panel")
	var sb2: StyleBoxFlat = tree.node_cards[2].get_theme_stylebox("panel")
	_check(sb1.border_width_left >= 2 and sb1.border_color.is_equal_approx(UI.role_color(str(data[idx].chunks[1].role))), "tree select: selected card highlighted")
	_check(sb2.border_width_left <= 1, "tree select: other cards keep normal style")
	_check(tree.strip_rich != null and tree.strip_rich.text.contains("bgcolor"), "tree select: sentence strip mirrors selection")

	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_RIGHT
	tree._input(ev)
	_check(tree.selected_chunk == 2, "tree select: right arrow moves forward")
	var ev2 := InputEventKey.new()
	ev2.pressed = true
	ev2.keycode = KEY_LEFT
	tree._input(ev2)
	_check(tree.selected_chunk == 1, "tree select: left arrow moves back")
	tree._select_chunk(n - 1)
	var ev3 := InputEventKey.new()
	ev3.pressed = true
	ev3.keycode = KEY_RIGHT
	tree._input(ev3)
	_check(tree.selected_chunk == n - 1, "tree select: selection clamps at last node")
	tree._select_chunk(999)
	_check(tree.selected_chunk == n - 1, "tree select: out-of-range ignored")
	if narrow_width(vs):
		var bar: VScrollBar = tree.tree_scroll.get_v_scroll_bar()
		_check(bar.max_value > bar.page, "tree select: mobile tree is scrollable")
		tree.tree_scroll.scroll_vertical = 100
		await _frames(2)
		tree._select_chunk(0)
		await _frames(3)
		var sr: Rect2 = tree.tree_scroll.get_global_rect()
		var cr: Rect2 = tree.node_cards[0].get_global_rect()
		_check(cr.position.y >= sr.position.y - 1.0 and cr.end.y <= sr.end.y + 1.0, "tree select: mobile keeps selected node in view")
		tree._select_chunk(n - 1)
		await _frames(3)
		var cr2: Rect2 = tree.node_cards[n - 1].get_global_rect()
		_check(cr2.position.y >= sr.position.y - 1.0 and cr2.end.y <= sr.end.y + 1.0, "tree select: mobile keeps last node in view")
	await _shot("20_tree_selected.png")

func _test_long_chunks(vs: Vector2) -> void:
	var pick_i := -1
	var pick_j := -1
	var longest := 0
	for i in data.size():
		var cs: Array = data[i].chunks
		for j in cs.size():
			var ln := str(cs[j].en).length()
			if j < cs.size() - 1 and ln > longest:
				longest = ln
				pick_i = i
				pick_j = j
	_check(pick_i >= 0 and longest >= 30, "long: corpus has very long chunk (%d chars)" % longest)
	if pick_i < 0:
		return
	var long_en: String = str(data[pick_i].chunks[pick_j].en)
	show_game(pick_i, "practice")
	await _frames(2)
	var g = screen as GameScreen
	g.debug_skip_countdown()
	await _frames(1)
	var token: Dictionary = {}
	for t in g.tokens:
		if int(t.idx) == pick_j:
			token = t
	_check(not token.is_empty(), "long: chunk token present")
	if not narrow_width(vs):
		# 桌面：长块必须两行完整显示。旧实现桌面永不换行，这 3 块被省略号截断
		var dlines: Array = token.get("lines", [])
		_check(bool(token.get("long", false)), "long: desktop token wraps")
		_check(int(token.get("fs", 0)) >= 15, "long: desktop font not below floor")
		_check(dlines.size() == 2, "long: desktop uses two lines")
		var flat := " ".join(dlines)
		_check(flat.replace(" ", "") == long_en.replace(" ", ""), "long: desktop full text kept (no ellipsis)")
		_check(float(token.get("sticker_h", 0.0)) >= 40.0, "long: desktop sticker taller")
		_check(_token_rects_ok(g), "long: desktop stickers do not overlap")
		await _shot("21_long_token.png")
	if narrow_width(vs):
		_check(bool(token.get("long", false)), "long: token marked adaptive")
		_check(int(token.get("fs", 99)) <= 16 and int(token.get("fs", 0)) >= 15, "long: mobile token font in range")
		var lines: Array = token.get("lines", [])
		_check(lines.size() >= 1 and lines.size() <= 2, "long: token uses at most two lines")
		var fs: int = int(token.get("fs", 10))
		var widest := 0.0
		for line in lines:
			widest = maxf(widest, UI.display_font().get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		_check(widest <= float(token.w) - 18.0 - 11.0 + 1.0, "long: wrapped lines fit sticker width")
		_check(" ".join(lines) == long_en, "long: full text kept without truncation")
		_check(float(token.get("sticker_h", 0.0)) >= 30.0, "long: sticker taller for wrapped text")
		_check(_token_rects_ok(g), "long: long stickers do not overlap")
		var inside := true
		for b in g.board.token_boxes():
			if int(b.idx) == pick_j:
				var st: Rect2 = b.sticker
				if st.position.x < 8.0 or st.end.x > g.board.size.x - 8.0 + 1.0 or st.position.y < -1.0 or st.end.y > g.board.size.y + 1.0:
					inside = false
		_check(inside, "long: long sticker stays inside board")

		g.eaten = pick_j
		g._refresh_side()
		await _frames(2)
		_check(g.next_en.text == long_en, "long: hint shows full next chunk")
		if narrow_width(vs):
			_check(g.next_en.autowrap_mode != TextServer.AUTOWRAP_OFF and not g.next_en.clip_text, "long: hint text wraps")
			_check(g.next_en.get_theme_font_size("font_size") <= 10, "long: hint font shrinks")
			_check(g.next_en.size.y >= 30.0, "long: hint label has room for two lines")
		g.banner_text = "顺序不对 · 先吃「%s」" % long_en
		g.banner_t = 2.0
		g.board.queue_redraw()
		await _frames(1)
		_check(g.board.banner_font_size() >= 7 and g.board.banner_font_size() <= 10, "long: banner font shrinks to fit")
		_check(g.board.banner_text_width() <= g.board.size.x - 32.0 + 1.0, "long: banner text fits board")
		await _shot("21_long_token.png")

	# --- 滑行插值：逻辑仍整格推进，渲染补上 prev_body 插值，消除跳格感
	show_game(0, "practice")
	await _frames(2)
	g = screen
	g.debug_skip_countdown()
	await _frames(1)
	var before: Array = g.body.duplicate()
	var head_before: Vector2i = before[0]
	g._tick()
	_check(g.prev_body.size() == before.size(), "motion: prev_body snapshotted at tick")
	_check(g.prev_body[0] == head_before, "motion: prev_body holds pre-move head")
	_check(g.body[0] != head_before, "motion: body head advanced one cell")
	g.interp_probe = 0.5
	g.board.queue_redraw()
	await _frames(1)
	var c_old: Vector2 = g.board.cell_center(head_before)
	var c_new: Vector2 = g.board.cell_center(g.body[0])
	var c_mid: Vector2 = g.board._seg_center(0)
	_check(c_mid.distance_to(c_old.lerp(c_new, 0.5)) < 1.0, "motion: mid-frame interpolated between cells")
	_check(c_mid.distance_to(c_old) > 1.0 and c_mid.distance_to(c_new) > 1.0, "motion: mid-frame not snapped to a cell")
	await _shot("22_slide_mid.png")
	g.interp_probe = -1.0
	g.board.queue_redraw()
	await _frames(1)
	_check(g.board._seg_center(0).distance_to(c_new) < 1.0, "motion: probe off snaps back to cell center")

	if narrow_width(vs):
		show_prep(pick_i, "practice")
		await _frames(3)
		var prep = screen as PrepScreen
		_check(prep is PrepScreen and prep.chunk_refs.size() == data[pick_i].chunks.size(), "long: prep rows expose labels")
		if prep is PrepScreen and pick_j < prep.chunk_refs.size():
			var ref: Dictionary = prep.chunk_refs[pick_j]
			var en: Label = ref["en"]
			var row: Control = ref["row"]
			_check(en.autowrap_mode != TextServer.AUTOWRAP_OFF, "long: prep en wraps")
			_check(en.get_theme_font_size("font_size") <= 11, "long: prep en font shrinks")
			_check(row.custom_minimum_size.y >= 68.0, "long: prep row grows for two lines")
			var rr: Rect2 = row.get_global_rect()
			var er: Rect2 = en.get_global_rect()
			_check(er.position.x >= rr.position.x - 1.0 and er.end.x <= rr.end.x + 1.0, "long: prep text inside row width")
			_check(en.get_line_count() == 2, "long: prep en wraps to two lines")
			await _shot("22_prep_long.png")
		show_menu()
		await _frames(1)
	GameSettings.hint = "guided"
