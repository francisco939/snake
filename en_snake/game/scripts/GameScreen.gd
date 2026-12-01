extends Control
class_name GameScreen

signal finished(result: Dictionary)
signal retry_requested
signal exit_requested
signal tree_requested

const BASE_STEP := 0.34
const SPEED_MULT := 0.87
const STEP_FLOOR := 0.12
const LIVES_MAX := 3

var main: Node
var level_index := 0
var level_total := 1
var mode := "practice"
var level: Dictionary = {}
var narrow := false
var vw := 1440.0
var vh := 900.0

var chunks: Array = []
var count := 0
var board: BoardView
var hud: Panel
var order_panel: Panel
var zh_panel: Panel
var side_panel: Panel
var overlay: Control

var hint_mode := "guided"
var hints := 0
var hint_timer := 0.0
var hint_btn: Button
var state := "countdown"
var dead_reason := ""
var countdown := 3.0
var last_count := 4
var elapsed := 0.0
var eaten := 0
var expected := 0
var mistakes := 0
var lives := LIVES_MAX
var score := 0
var combo := 0
var best_combo := 0
var step_interval := BASE_STEP
var step_acc := 0.0
var dir := Vector2i.RIGHT
var queue: Array[Vector2i] = []
var body: Array[Vector2i] = []
var tokens: Array = []
var grow := 0
var stun := 0.0
var invuln := 0.0
var ripples: Array = []
var great_t := 0.0
var great_sub := ""
var banner_text := ""
var banner_t := 0.0
var shake_amt := 0.0
var time := 0.0
var board_home := Vector2.ZERO

var score_label: Label
var timer_label: Label
var progress_label: Label
var mode_pill: PanelContainer
var mode_label: Label
var dots: Array = []
var order_rows: Array = []
var hearts: Array = []
var lives_sub: Label
var next_en: Label
var next_zh: Label
var zh_title: Label
var zh_rich: RichTextLabel
var audio_ok: AudioStreamPlayer
var audio_bad: AudioStreamPlayer
var audio_tick: AudioStreamPlayer
var audio_win: AudioStreamPlayer
var _audio_vol := 999.0
var drill_complete := false
var drill_tree_btn: Button

func setup(main_ref: Node, idx: int, m: String, lv: Dictionary, viewport_size: Vector2) -> void:
	main = main_ref
	level_index = idx
	mode = m
	level = lv
	chunks = lv.chunks
	count = chunks.size()
	hint_mode = "guided" if m == "drill" else GameSettings.hint
	level_total = 1
	if main != null:
		var all = main.get("data")
		if all is Array:
			level_total = maxi(1, all.size())
	vw = viewport_size.x
	vh = viewport_size.y
	narrow = vw < 980.0 or vw < vh
	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_audio()
	_build_ui()
	_place_tokens()
	_reset_round()
	_refresh_all()

func is_challenge() -> bool:
	return mode == "challenge"

func mode_title() -> String:
	match mode:
		"challenge":
			return "挑战模式"
		"drill":
			return "错块重练"
		_:
			return "练习模式"

func base_step() -> float:
	var t := 0.0
	if mode != "drill" and level_total > 1:
		t = clampf(float(level_index) / float(level_total - 1), 0.0, 1.0)
	var s := BASE_STEP * lerpf(1.0, 0.78, t)
	if is_challenge():
		s *= 0.90
	return s * GameSettings.speed_mult()

func next_visible() -> bool:
	return hint_mode == "guided" or hint_timer > 0.0

func _use_hint() -> void:
	if hint_mode == "guided" or eaten >= count:
		return
	if state != "playing" and state != "countdown":
		return
	hints += 1
	hint_timer = 3.0
	audio_tick.play()
	var short := str(chunks[eaten].en)
	banner_text = "提示 · 下一块「%s」" % (short if short.length() <= 24 else short.substr(0, 22) + "…")
	banner_t = 1.6
	_refresh_order()
	_refresh_side()
	board.queue_redraw()

func _init_audio() -> void:
	audio_ok = AudioStreamPlayer.new()
	audio_ok.stream = UI.chime([659.25, 783.99, 1046.5], 0.42, 22050, 0.6)
	add_child(audio_ok)
	audio_bad = AudioStreamPlayer.new()
	audio_bad.stream = UI.buzz(170.0)
	add_child(audio_bad)
	audio_tick = AudioStreamPlayer.new()
	audio_tick.stream = UI.chime([880.0], 0.09, 22050, 0.45)
	add_child(audio_tick)
	audio_win = AudioStreamPlayer.new()
	audio_win.stream = UI.fanfare()
	add_child(audio_win)
	_apply_audio_volume()

func _apply_audio_volume() -> void:
	_audio_vol = GameSettings.volume_db()
	for p in [audio_ok, audio_bad, audio_tick, audio_win]:
		if p != null:
			p.volume_db = _audio_vol

func _build_ui() -> void:
	_build_hud()
	_build_board()
	if narrow:
		_build_zh_panel(Vector2(14, 650), Vector2(vw - 28, 92))
		_build_side_panel(Vector2(14, 750), Vector2(vw - 28, 80))
	else:
		_build_order_panel()
		_build_zh_panel(Vector2(56, 726), Vector2(760, 140))
		_build_side_panel(Vector2(vw - 56 - 508, 726), Vector2(508, 140))

# ------------------------------------------------------------------ HUD
func _build_hud() -> void:
	hud = Panel.new()
	hud.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 22 if not narrow else 18, Color(1, 1, 1, 0.10), 1, 22))
	if narrow:
		hud.position = Vector2(14, 14)
		hud.size = Vector2(vw - 28, 62)
	else:
		hud.position = Vector2(56, 26)
		hud.size = Vector2(vw - 112, 82)
	add_child(hud)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18 if not narrow else 8)
	row.position = Vector2(18 if not narrow else 10, 0)
	row.size = Vector2(hud.size.x - (36 if not narrow else 20), hud.size.y)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	hud.add_child(row)

	mode_pill = PanelContainer.new()
	var pill_col := UI.LEMON if mode == "drill" else (UI.MINT if mode == "practice" else UI.PINK)
	var msb := UI.box(pill_col, 10, Color(0, 0, 0, 0), 0, 0)
	msb.content_margin_left = 10
	msb.content_margin_right = 10
	msb.content_margin_top = 5
	msb.content_margin_bottom = 5
	mode_pill.add_theme_stylebox_override("panel", msb)
	mode_pill.custom_minimum_size = Vector2(0, 26 if not narrow else 24)
	mode_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mode_pill)
	mode_label = UI.text(mode_title(), 11 if not narrow else 10, UI.INK, "zh_bold")
	mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mode_pill.add_child(mode_label)

	progress_label = UI.text("第 1 / %d 块" % count, 12 if not narrow else 10, UI.MUTED, "zh")
	progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(progress_label)

	if not narrow:
		var dots_row := HBoxContainer.new()
		dots_row.add_theme_constant_override("separation", 6)
		dots_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dots_row)
		dots.clear()
		for i in count:
			var d := Panel.new()
			d.custom_minimum_size = Vector2(26, 8)
			d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			d.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dots_row.add_child(d)
			dots.append(d)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	var score_col := VBoxContainer.new()
	score_col.add_theme_constant_override("separation", 0)
	score_col.alignment = BoxContainer.ALIGNMENT_CENTER
	score_col.custom_minimum_size = Vector2(76 if not narrow else 48, 0)
	row.add_child(score_col)
	score_label = UI.text("0", 20 if not narrow else 14, UI.TEXT, "display")
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_col.add_child(score_label)
	var score_cap := UI.text("SCORE", 8, UI.MUTED, "body", 2)
	score_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_col.add_child(score_cap)

	timer_label = UI.text("00:00", 16 if not narrow else 12, UI.LEMON, "display")
	timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(timer_label)

	if hint_mode != "guided":
		hint_btn = UI.icon_button("?", 40 if not narrow else 30, 13 if not narrow else 11)
		hint_btn.pressed.connect(_use_hint)
		hint_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(hint_btn)

	var pause := UI.icon_button("II", 40 if not narrow else 30, 12 if not narrow else 10)
	pause.pressed.connect(_toggle_pause)
	pause.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pause)

# ------------------------------------------------------------------ board
func _build_board() -> void:
	board = BoardView.new()
	if narrow:
		board.position = Vector2(14, 88)
		board.size = Vector2(vw - 28, 552)
	else:
		board.position = Vector2(56, 132)
		board.size = Vector2(858, 568)
	board_home = board.position
	add_child(board)
	board.game = self

func _place_tokens() -> void:
	tokens.clear()
	var slots: Array[Vector2i] = []
	if narrow:
		# 手机：左右两列错位，给贴纸让出整行空间
		for r in 6:
			slots.append(Vector2i(0 if r % 2 == 0 else 5, r + 1))
	else:
		slots = [
			Vector2i(1, 1), Vector2i(4, 1), Vector2i(7, 1),
			Vector2i(1, 3), Vector2i(4, 3), Vector2i(7, 3),
		]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130 + level_index * 977 + (7 if mode == "challenge" else 0)
	# deterministic shuffle
	var order: Array[int] = []
	for i in slots.size():
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	for i in count:
		var cell: Vector2i = slots[order[i % order.size()]]
		var c: Dictionary = chunks[i]
		tokens.append({
			"idx": i,
			"cell": cell,
			"alive": true,
			"en": c.en,
			"zh": c.zh,
			"role": c.role,
			"wrong": 0,
			"shake": 0.0,
			"phase": float(i) * 1.7,
			"w": 60.0,
			"fs": 9 if narrow else 12,
		})
	var cols := 6 if narrow else 9
	var rows := 8 if narrow else 6
	board.configure(cols, rows, narrow, tokens)

func _reset_round() -> void:
	state = "countdown"
	dead_reason = ""
	countdown = 3.0
	last_count = 4
	elapsed = 0.0
	eaten = 0
	mistakes = 0
	lives = LIVES_MAX
	score = 0
	combo = 0
	best_combo = 0
	hints = 0
	hint_timer = 0.0
	step_interval = base_step()
	step_acc = 0.0
	dir = Vector2i.RIGHT
	queue.clear()
	body.clear()
	var sy: int = 7 if narrow else 5
	body = [Vector2i(2, sy), Vector2i(1, sy), Vector2i(0, sy)]
	grow = 0
	stun = 0.0
	invuln = 0.0
	ripples.clear()
	great_t = 0.0
	great_sub = ""
	banner_t = 0.0
	shake_amt = 0.0
	board.position = board_home

# ------------------------------------------------------------------ order / panels
func _build_order_panel() -> void:
	order_panel = Panel.new()
	order_panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 22, Color(1, 1, 1, 0.10), 1, 22))
	order_panel.position = Vector2(vw - 56 - 450, 132)
	order_panel.size = Vector2(450, 586)
	add_child(order_panel)

	var title := UI.text("本句词块", 14, UI.TEXT, "zh_bold")
	title.position = Vector2(20, 18)
	order_panel.add_child(title)
	var sub := UI.text("%d CHUNKS · 按顺序吃" % count, 9, UI.MUTED, "body", 2)
	sub.position = Vector2(450 - 20 - 160, 22)
	sub.size = Vector2(160, 16)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	order_panel.add_child(sub)

	order_rows.clear()
	var y := 54.0
	for i in count:
		var row := _make_order_row(i)
		row.position = Vector2(16, y)
		row.size = Vector2(418, 60)
		order_panel.add_child(row)
		y += 67.0

	var foot_line := ColorRect.new()
	foot_line.color = Color(1, 1, 1, 0.08)
	foot_line.position = Vector2(20, 500)
	foot_line.size = Vector2(410, 1)
	order_panel.add_child(foot_line)
	var foot_text := "吃块顺序 = 句子顺序\n吃错会弹开 · 练习模式不扣命"
	if is_challenge():
		foot_text = "吃块顺序 = 句子顺序\n吃错会扣 1 条命 · 撞墙结束"
	elif mode == "drill":
		foot_text = "错块重练 · 按原句顺序吃\n吃错不扣命 · 练到顺口"
	var foot := UI.text(foot_text, 9, UI.MUTED, "zh")
	foot.position = Vector2(20, 516)
	foot.add_theme_constant_override("line_spacing", 5)
	order_panel.add_child(foot)

func _make_order_row(i: int) -> PanelContainer:
	var c: Dictionary = chunks[i]
	var row := PanelContainer.new()
	var sb := UI.pad_box(Color(1, 1, 1, 0.04), 12, Color(1, 1, 1, 0), 0, 0, 10)
	row.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 9)
	row.add_child(hb)
	var num := UI.text("%02d" % (i + 1), 10, UI.MUTED, "display")
	num.custom_minimum_size = Vector2(22, 0)
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(num)
	hb.add_child(UI.chip(c.role, 9, 20))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(col)
	var en := UI.text(c.en, 14, UI.TEXT, "display")
	en.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	en.clip_text = true
	col.add_child(en)
	var zh := UI.text(c.zh, 10, UI.MUTED, "zh")
	col.add_child(zh)
	var st := UI.text("—", 9, Color(1, 1, 1, 0.22), "display")
	st.custom_minimum_size = Vector2(30, 0)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	st.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(st)
	order_rows.append({"row": row, "state": st, "num": num, "en": en, "zh": zh})
	return row

func _build_zh_panel(pos: Vector2, sz: Vector2) -> void:
	zh_panel = Panel.new()
	zh_panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 22 if not narrow else 18, Color(1, 1, 1, 0.10), 1, 20))
	zh_panel.position = pos
	zh_panel.size = sz
	add_child(zh_panel)
	zh_title = UI.text("中文句意 · 已吃掉 0 / %d" % count, 9 if not narrow else 8, UI.MUTED, "body", 2)
	zh_title.position = Vector2(22 if not narrow else 14, 16 if not narrow else 10)
	zh_panel.add_child(zh_title)
	zh_rich = UI.rich(22 if not narrow else 15, "zh_bold", UI.TEXT)
	zh_rich.fit_content = false
	zh_rich.scroll_active = false
	zh_rich.clip_contents = true
	zh_rich.position = Vector2(22 if not narrow else 14, 38 if not narrow else 27)
	zh_rich.size = Vector2(sz.x - (44 if not narrow else 28), sz.y - (54 if not narrow else 37))
	zh_panel.add_child(zh_rich)

func _build_side_panel(pos: Vector2, sz: Vector2) -> void:
	side_panel = Panel.new()
	side_panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 22 if not narrow else 18, Color(1, 1, 1, 0.10), 1, 20))
	side_panel.position = pos
	side_panel.size = sz
	add_child(side_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16 if not narrow else 10)
	hb.position = Vector2(22 if not narrow else 14, 14 if not narrow else 8)
	hb.size = Vector2(sz.x - (44 if not narrow else 28), sz.y - (28 if not narrow else 16))
	side_panel.add_child(hb)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4 if not narrow else 1)
	left.custom_minimum_size = Vector2(210 if not narrow else 118, 0)
	hb.add_child(left)
	left.add_child(UI.text("LIVES", 9 if not narrow else 8, UI.MUTED, "body", 2))
	var hearts_row := HBoxContainer.new()
	hearts_row.add_theme_constant_override("separation", 5 if not narrow else 2)
	left.add_child(hearts_row)
	hearts.clear()
	for i in LIVES_MAX:
		var h := UI.text("♥", 32 if not narrow else 22, UI.PINK, "zh_bold")
		hearts_row.add_child(h)
		hearts.append(h)
	var lives_text := "吃错弹开 · 不扣命"
	if is_challenge():
		lives_text = "吃错或撞墙 · 扣命"
	elif mode == "drill":
		lives_text = "错块重练 · 不扣命"
	lives_sub = UI.text(lives_text, 9 if not narrow else 8, UI.MUTED, "zh")
	left.add_child(lives_sub)

	var div := ColorRect.new()
	div.color = Color(1, 1, 1, 0.08)
	div.custom_minimum_size = Vector2(1, 0)
	hb.add_child(div)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2 if narrow else 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(right)
	right.add_child(UI.text("NEXT CHUNK", 9 if not narrow else 8, UI.MUTED, "body", 2))
	next_en = UI.text("", 20 if not narrow else 13, UI.TEXT, "display")
	next_en.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	next_en.clip_text = true
	right.add_child(next_en)
	next_zh = UI.text("", 9, UI.MUTED, "zh")
	next_zh.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	next_zh.clip_text = true
	right.add_child(next_zh)

# ------------------------------------------------------------------ refresh
func _refresh_all() -> void:
	expected = eaten
	_refresh_hud()
	_refresh_order()
	_refresh_zh()
	_refresh_side()

func _refresh_hud() -> void:
	if score_label == null:
		return
	score_label.text = UI.thousands(score)
	progress_label.text = "第 %d / %d 块" % [mini(eaten + 1, count), count]
	mode_label.text = mode_title()
	for i in dots.size():
		var on := i < eaten
		var cur := i == eaten and state != "won"
		var col := UI.LEMON if on else (Color(1, 0.82, 0.4, 0.55) if cur else Color(1, 1, 1, 0.14))
		dots[i].add_theme_stylebox_override("panel", UI.box(col, 4, Color(0, 0, 0, 0), 0, 0))

func _refresh_order() -> void:
	for i in order_rows.size():
		var ref: Dictionary = order_rows[i]
		var row: PanelContainer = ref.row
		var st: Label = ref.state
		var num: Label = ref.num
		var en: Label = ref.en
		var zh: Label = ref.zh
		var reveal := hint_mode == "guided" or i < eaten or (i == eaten and hint_timer > 0.0)
		en.text = chunks[i].en if reveal else "•••"
		en.add_theme_color_override("font_color", UI.TEXT if reveal else UI.MUTED)
		zh.text = chunks[i].zh if reveal else "先回忆这句话"
		if i < eaten:
			row.add_theme_stylebox_override("panel", UI.pad_box(Color(1, 1, 1, 0.035), 12, Color(1, 1, 1, 0), 0, 0, 10))
			row.modulate.a = 0.55
			st.text = "✓"
			st.add_theme_color_override("font_color", UI.MINT)
			num.add_theme_color_override("font_color", UI.MINT)
		elif i == eaten:
			row.add_theme_stylebox_override("panel", UI.pad_box(Color(1, 0.82, 0.4, 0.12), 12, Color(1, 0.82, 0.4, 0.45), 1, 0, 10))
			row.modulate.a = 1.0
			st.text = "NOW"
			st.add_theme_color_override("font_color", UI.LEMON)
			num.add_theme_color_override("font_color", UI.LEMON)
		else:
			row.add_theme_stylebox_override("panel", UI.pad_box(Color(1, 1, 1, 0.04), 12, Color(1, 1, 1, 0), 0, 0, 10))
			row.modulate.a = 0.52
			st.text = "—"
			st.add_theme_color_override("font_color", Color(1, 1, 1, 0.38))
			num.add_theme_color_override("font_color", UI.MUTED)

func _refresh_zh() -> void:
	if zh_rich == null:
		return
	if hint_mode == "blind":
		zh_title.text = "中文句意 · 闭卷模式已隐藏"
		zh_rich.text = "先按英文词块的顺序拼句，结算后再看中文。"
		return
	zh_title.text = "中文句意 · 已吃掉 %d / %d" % [eaten, count]
	zh_rich.text = UI.zh_progress_bbcode(chunks, eaten)

func _refresh_side() -> void:
	if next_en == null:
		return
	var long_next := false
	if eaten < count:
		if next_visible():
			next_en.text = chunks[eaten].en
			next_zh.text = "译：" + chunks[eaten].zh
			next_en.add_theme_color_override("font_color", UI.TEXT)
			long_next = str(chunks[eaten].en).length() >= 18
		else:
			next_en.text = "？ · 先判断顺序"
			next_zh.text = "点右上角「?」看提示"
			next_en.add_theme_color_override("font_color", UI.MUTED)
	else:
		next_en.text = "全部吃完"
		next_zh.text = "整句完成"
		next_en.add_theme_color_override("font_color", UI.TEXT)
	if narrow and long_next:
		next_en.add_theme_font_size_override("font_size", 10)
		next_en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		next_en.max_lines_visible = 2
		next_en.clip_text = false
		next_en.custom_minimum_size = Vector2(0, 36)
	else:
		next_en.add_theme_font_size_override("font_size", 20 if not narrow else 13)
		next_en.autowrap_mode = TextServer.AUTOWRAP_OFF
		next_en.max_lines_visible = -1
		next_en.clip_text = true
		next_en.custom_minimum_size = Vector2(0, 0)
	for i in hearts.size():
		if not is_challenge():
			hearts[i].text = "♥"
			hearts[i].add_theme_color_override("font_color", UI.PINK)
		else:
			hearts[i].text = "♥" if i < lives else "♡"
			hearts[i].add_theme_color_override("font_color", UI.PINK if i < lives else Color(1, 1, 1, 0.18))
	if lives_sub:
		if is_challenge():
			lives_sub.text = "剩余 %d 条命" % lives
		elif mode == "drill":
			lives_sub.text = "错块重练 · 不扣命"
		else:
			lives_sub.text = "吃错弹开 · 不扣命"

# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	time += delta
	var frozen: bool = main != null and bool(main.get("test_mode"))
	if absf(GameSettings.volume_db() - _audio_vol) > 0.01:
		_apply_audio_volume()
	if hint_timer > 0.0:
		hint_timer = maxf(0.0, hint_timer - delta)
		if hint_timer == 0.0:
			_refresh_order()
			_refresh_side()
			if board:
				board.queue_redraw()
	if state == "countdown":
		countdown -= delta
		var ci := int(ceil(countdown))
		if ci != last_count and ci >= 1:
			last_count = ci
			audio_tick.play()
		if countdown <= 0.0:
			state = "playing"
			step_acc = 0.0
			audio_ok.play()
			_refresh_hud()
	elif state == "playing":
		elapsed += delta
		timer_label.text = UI.mmss(elapsed)
		if invuln > 0.0:
			invuln -= delta
		if stun > 0.0:
			stun -= delta
		elif not (main and main.test_mode):
			step_acc += delta
			var guard := 0
			while step_acc >= step_interval and state == "playing" and guard < 4:
				step_acc -= step_interval
				_tick()
				guard += 1
	if banner_t > 0.0 and not frozen:
		banner_t -= delta
	if great_t > 0.0 and not frozen:
		great_t -= delta
	if not frozen:
		for r in ripples:
			r.t += delta
		ripples = ripples.filter(func(r): return r.t < BoardView.RIPPLE_LIFE)
		for t in tokens:
			if float(t.shake) > 0.0:
				t.shake = maxf(0.0, float(t.shake) - delta)
	if shake_amt > 0.0 and not GameSettings.reduce_motion and not frozen:
		shake_amt = maxf(0.0, shake_amt - delta * 2.6)
		board.position = board_home + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt * 9.0
	else:
		if GameSettings.reduce_motion or frozen:
			shake_amt = 0.0
		board.position = board_home

func _tick() -> void:
	if state != "playing":
		return
	if not queue.is_empty():
		dir = queue.pop_front()
	var head: Vector2i = body[0] + dir
	if head.x < 0 or head.y < 0 or head.x >= board.cols or head.y >= board.rows:
		_die("撞到墙了")
		return
	for i in body.size():
		if body[i] == head:
			_die("撞到自己了")
			return
	body.insert(0, head)
	var hit: Dictionary = {}
	for t in tokens:
		if bool(t.alive) and t.cell == head:
			hit = t
			break
	if not hit.is_empty():
		if int(hit.idx) == eaten:
			_eat(hit)
		else:
			_wrong(hit)
			body.pop_front()
			return
	if grow > 0:
		grow -= 1
	else:
		body.pop_back()

func _eat(t: Dictionary) -> void:
	t.alive = false
	var gained := 100 + combo * 20
	combo += 1
	best_combo = maxi(best_combo, combo)
	eaten += 1
	score += gained
	grow += 1
	step_interval = maxf(STEP_FLOOR, base_step() * pow(SPEED_MULT, float(eaten)))
	great_t = 0.95
	great_sub = "+%d · 一词一节" % gained
	ripples.append({"pos": board.cell_center(t.cell), "t": 0.0})
	audio_ok.play()
	_refresh_all()
	if eaten >= count:
		_win()

func _wrong(t: Dictionary) -> void:
	mistakes += 1
	combo = 0
	t.wrong = int(t.get("wrong", 0)) + 1
	t.shake = 0.6
	shake_amt = 0.6
	stun = 0.42
	var expected_en: String = chunks[eaten].en
	var short := expected_en if expected_en.length() <= 28 else expected_en.substr(0, 26) + "…"
	banner_text = "顺序不对 · 先吃「%s」" % short
	banner_t = 1.7
	if is_challenge():
		lives -= 1
		banner_text = "扣 1 条命 · 先吃「%s」" % short
	audio_bad.play()
	_refresh_all()
	if is_challenge() and lives <= 0:
		_die("没有生命了")

func _win() -> void:
	state = "won"
	audio_win.play()
	great_t = 1.2
	great_sub = "整句完成 · +%d 分" % score
	_refresh_hud()
	if mode == "drill":
		_finish_drill()
		return
	_finish_after(0.18 if main and main.test_mode else 1.0)

func _finish_drill() -> void:
	await get_tree().create_timer(0.18 if main and main.test_mode else 0.9).timeout
	if is_instance_valid(self) and state == "won":
		_show_drill_done()

func _show_drill_done() -> void:
	drill_complete = true
	great_t = 0.0
	banner_t = 0.0
	var col := _overlay_base("错块全部吃对！", "%d 块 · 吃错 %d 次 · 得分 %s" % [count, mistakes, UI.thousands(score)], 420, 340)
	var back := UI.primary_button("回到语法树", 240, 48, 15)
	back.pressed.connect(func(): tree_requested.emit())
	col.add_child(back)
	drill_tree_btn = back
	var again := UI.ghost_button("再练一次", 240, 44, 13)
	again.pressed.connect(func(): retry_requested.emit())
	col.add_child(again)
	var menu := UI.ghost_button("返回菜单", 240, 44, 13)
	menu.pressed.connect(func(): exit_requested.emit())
	col.add_child(menu)

func _result_dict() -> Dictionary:
	var base := 3 - mistakes - (1 if hints > 0 else 0)
	if hint_mode == "guided":
		base = mini(base, 2)
	var stars := clampi(base, 1, 3)
	var wrong: Array = []
	for t in tokens:
		if int(t.get("wrong", 0)) > 0:
			wrong.append(int(t.idx))
	wrong.sort()
	return {
		"won": true,
		"level_index": level_index,
		"mode": mode,
		"stars": stars,
		"score": score,
		"time": elapsed,
		"mistakes": mistakes,
		"best_combo": best_combo,
		"wrong_chunks": wrong,
		"hints": hints,
		"hint_mode": hint_mode,
	}

func _finish_after(delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if is_instance_valid(self) and state == "won":
		finished.emit(_result_dict())

func _die(reason: String) -> void:
	if state == "dead":
		return
	state = "dead"
	dead_reason = reason
	shake_amt = 0.8
	audio_bad.play()
	_refresh_hud()
	_show_dead(reason)

# ------------------------------------------------------------------ overlays
func _clear_overlay() -> void:
	if overlay and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null

func _overlay_base(title: String, sub: String, pw := 400.0, ph := 330.0) -> VBoxContainer:
	_clear_overlay()
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	UI.dim(overlay, 0.62)
	var panel := Panel.new()
	var w := minf(pw, vw - 32.0)
	var h := minf(ph, vh - 60.0)
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 24, Color(1, 1, 1, 0.13), 1, 34))
	panel.position = Vector2((vw - w) * 0.5, (vh - h) * 0.5)
	panel.size = Vector2(w, h)
	overlay.add_child(panel)
	var col := VBoxContainer.new()
	col.position = Vector2(28, 26)
	col.size = Vector2(w - 56, h - 52)
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	col.add_child(UI.text(title, 30, UI.CREAM, "display"))
	var s := UI.text(sub, 12, UI.MUTED, "zh")
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(s)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	return col

func _toggle_pause() -> void:
	if state == "playing":
		state = "paused"
		_open_pause_overlay()
	elif state == "paused":
		state = "playing"
		_clear_overlay()

func _open_pause_overlay() -> void:
	var col := _overlay_base("暂停", "已吃 %d / %d · 得分 %s" % [eaten, count, UI.thousands(score)])
	var cont := UI.primary_button("继续游戏", 240, 48, 15)
	cont.pressed.connect(func(): state = "playing"; _clear_overlay())
	col.add_child(cont)
	var again := UI.ghost_button("重新开始", 240, 44, 13)
	again.pressed.connect(func(): retry_requested.emit())
	col.add_child(again)
	var back := UI.ghost_button("返回菜单", 240, 44, 13)
	back.pressed.connect(func(): exit_requested.emit())
	col.add_child(back)

func _show_dead(reason: String) -> void:
	var col := _overlay_base(reason, "已吃 %d / %d 块 · 得分 %s · 吃错 %d 次" % [eaten, count, UI.thousands(score), mistakes])
	var again := UI.primary_button("再试一次", 240, 48, 15)
	again.pressed.connect(func(): retry_requested.emit())
	col.add_child(again)
	if mode == "drill":
		var tree := UI.ghost_button("回到语法树", 240, 44, 13)
		tree.pressed.connect(func(): tree_requested.emit())
		col.add_child(tree)
	var back := UI.ghost_button("返回菜单", 240, 44, 13)
	back.pressed.connect(func(): exit_requested.emit())
	col.add_child(back)

# ------------------------------------------------------------------ resize
func snapshot() -> Dictionary:
	var token_state: Array = []
	for t in tokens:
		token_state.append({"alive": bool(t.alive), "wrong": int(t.get("wrong", 0))})
	return {
		"state": state,
		"countdown": countdown,
		"last_count": last_count,
		"elapsed": elapsed,
		"eaten": eaten,
		"mistakes": mistakes,
		"lives": lives,
		"score": score,
		"combo": combo,
		"best_combo": best_combo,
		"hints": hints,
		"hint_timer": hint_timer,
		"step_interval": step_interval,
		"step_acc": step_acc,
		"dir": dir,
		"queue": queue.duplicate(),
		"body": body.duplicate(),
		"grow": grow,
		"stun": stun,
		"invuln": invuln,
		"dead_reason": dead_reason,
		"tokens": token_state,
	}

func restore(s: Dictionary) -> void:
	if s.is_empty():
		return
	state = str(s.get("state", "playing"))
	countdown = float(s.get("countdown", 0.0))
	last_count = int(s.get("last_count", 4))
	elapsed = float(s.get("elapsed", 0.0))
	eaten = int(s.get("eaten", 0))
	expected = eaten
	mistakes = int(s.get("mistakes", 0))
	lives = int(s.get("lives", LIVES_MAX))
	score = int(s.get("score", 0))
	combo = int(s.get("combo", 0))
	best_combo = int(s.get("best_combo", 0))
	hints = int(s.get("hints", 0))
	hint_timer = float(s.get("hint_timer", 0.0))
	step_interval = float(s.get("step_interval", BASE_STEP))
	step_acc = float(s.get("step_acc", 0.0))
	dir = s.get("dir", Vector2i.RIGHT)
	queue.clear()
	for d in s.get("queue", []):
		queue.append(d)
	body.clear()
	for c in s.get("body", []):
		body.append(c)
	grow = int(s.get("grow", 0))
	stun = float(s.get("stun", 0.0))
	invuln = float(s.get("invuln", 0.0))
	dead_reason = str(s.get("dead_reason", ""))
	var token_state: Array = s.get("tokens", [])
	for i in mini(tokens.size(), token_state.size()):
		tokens[i].alive = bool(token_state[i].get("alive", true))
		tokens[i].wrong = int(token_state[i].get("wrong", 0))
	# 跨断点重建时棋盘尺寸改变，越界的蛇身回到起点，但进度/得分保留
	var valid := body.size() >= 2
	for c in body:
		if c.x < 0 or c.y < 0 or c.x >= board.cols or c.y >= board.rows:
			valid = false
	if not valid:
		body.clear()
		var sy: int = 7 if narrow else 5
		body = [Vector2i(2, sy), Vector2i(1, sy), Vector2i(0, sy)]
		dir = Vector2i.RIGHT
		queue.clear()
	timer_label.text = UI.mmss(elapsed)
	_refresh_all()
	if state == "dead":
		_show_dead(dead_reason if dead_reason != "" else "游戏结束")
	elif state == "paused":
		_open_pause_overlay()
	elif state == "won":
		if mode == "drill":
			_show_drill_done()
		else:
			_finish_after(0.4 if main and main.test_mode else 1.0)

# ------------------------------------------------------------------ input
func set_dir(d: Vector2i) -> void:
	if state != "playing" and state != "countdown":
		return
	if queue.size() >= 2:
		return
	var last: Vector2i = dir if queue.is_empty() else queue[-1]
	if d == -last or d == last:
		return
	queue.append(d)

func setDir(d) -> void:
	if typeof(d) == TYPE_VECTOR2I:
		set_dir(d)
		return
	match str(d).to_lower():
		"up":
			set_dir(Vector2i.UP)
		"down":
			set_dir(Vector2i.DOWN)
		"left":
			set_dir(Vector2i.LEFT)
		"right":
			set_dir(Vector2i.RIGHT)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_UP, KEY_W:
			set_dir(Vector2i.UP)
		KEY_DOWN, KEY_S:
			set_dir(Vector2i.DOWN)
		KEY_LEFT, KEY_A:
			set_dir(Vector2i.LEFT)
		KEY_RIGHT, KEY_D:
			set_dir(Vector2i.RIGHT)
		KEY_ESCAPE, KEY_SPACE:
			_toggle_pause()
		KEY_R:
			retry_requested.emit()

# ------------------------------------------------------------------ test hooks
func start(level_index_ := 0, m := "practice") -> void:
	if main:
		main.show_game(int(level_index_), str(m))

func eatNext() -> bool:
	return debug_eat_next()

func wrong() -> void:
	debug_wrong()

func debug_skip_countdown() -> void:
	if state == "countdown":
		countdown = 0.0
		state = "playing"
		step_acc = 0.0
		_refresh_hud()

func debug_eat_next() -> bool:
	if eaten >= count or state != "playing":
		return false
	var t: Dictionary = tokens[eaten]
	if not bool(t.alive):
		return false
	# 模拟蛇真实爬到食物格：沿 BFS 路径逐格插入头部，尾节随之前移
	var path := _debug_path(body[0], t.cell)
	if path.is_empty():
		body.insert(0, t.cell)
	else:
		for k in path.size():
			var c: Vector2i = path[k]
			body.insert(0, c)
			if k < path.size() - 1:
				body.pop_back()
		var prev_cell: Vector2i = path[path.size() - 2] if path.size() > 1 else body[1]
		dir = path[path.size() - 1] - prev_cell
	_eat(t)
	if grow > 0:
		grow -= 1
	return true

func _debug_path(from: Vector2i, to: Vector2i) -> Array:
	var blocked := {}
	for t in tokens:
		if bool(t.alive) and t.cell != to:
			blocked[t.cell] = true
	# 除蛇尾外，身体占据的格子不能穿过（尾巴会随移动让位）
	for i in range(0, body.size() - 1):
		blocked[body[i]] = true
	var prev := {from: from}
	var q: Array[Vector2i] = [from]
	var steps := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		if cur == to:
			break
		for d in steps:
			var n: Vector2i = cur + d
			if n.x < 0 or n.y < 0 or n.x >= board.cols or n.y >= board.rows:
				continue
			if prev.has(n) or blocked.has(n):
				continue
			prev[n] = cur
			q.append(n)
	if not prev.has(to):
		return []
	var path: Array = []
	var cur2: Vector2i = to
	while cur2 != from:
		path.push_front(cur2)
		cur2 = prev[cur2]
	return path

func debug_wrong() -> bool:
	if state != "playing":
		return false
	var pick := -1
	for t in tokens:
		if bool(t.alive) and int(t.idx) != eaten and int(t.get("wrong", 0)) == 0:
			pick = int(t.idx)
			break
	if pick < 0:
		for t in tokens:
			if bool(t.alive) and int(t.idx) != eaten:
				pick = int(t.idx)
				break
	if pick < 0 or not bool(tokens[pick].alive):
		return false
	_wrong(tokens[pick])
	return true

func debug_pause() -> void:
	_toggle_pause()

func debug_wall() -> void:
	if state != "playing":
		return
	body[0] = Vector2i(1, 0)
	dir = Vector2i.UP
	_tick()

func debug_self_hit() -> bool:
	if state != "playing":
		return false
	# 摆成 U 形，向下一步正好撞到自己的身体
	body = [Vector2i(4, 3), Vector2i(3, 3), Vector2i(3, 4), Vector2i(4, 4)]
	dir = Vector2i.DOWN
	_tick()
	return state == "dead"

func debug_info() -> Dictionary:
	var boxes: Array = board.token_boxes() if board else []
	return {
		"state": state,
		"eaten": eaten,
		"count": count,
		"score": score,
		"lives": lives,
		"mistakes": mistakes,
		"body_len": body.size(),
		"expected": eaten,
		"boxes": boxes,
		"board_rect": Rect2(board.position, board.size) if board else Rect2(),
		"narrow": narrow,
	}
