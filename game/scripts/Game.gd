extends Node2D
## 《字游·诗意》最小可玩骨架 v0.1
## 一块棋盘、一句诗、三个组块、三个干扰字。
## 验证：顺序 + 锚点判定、越位不惩罚、误食有代价、回锋、收笔。

const CELL := 60
const COLS := 9
const ROWS := 9
const ORIGIN := Vector2(80, 90)

const C_PAPER := Color(0.945, 0.925, 0.870)
const C_INK := Color(0.08, 0.07, 0.06)
const C_RED := Color(0.72, 0.16, 0.12)
const C_GRID := Color(0.08, 0.07, 0.06, 0.10)
const C_TOKEN := Color(0.995, 0.985, 0.955)
const C_TOKEN_EDGE := Color(0.15, 0.13, 0.11, 0.30)

enum State { PLAYING, FINISHED, DEAD }

var title := "使至塞上"
var author := "唐 · 王维"
var line := "大漠孤烟直"
var chunks: Array = []          # [{text, cell:Vector2i}]
var tokens: Array = []          # [{text, cell, idx, kind, alive}]
var body: Array = []            # Array[Vector2i], body[0] = head
var dir := Vector2i.RIGHT
var queue: Array = []
var expected := 0
var ink := 100.0
var combo := 0
var grow := 0
var stun := 0.0
var acc := 0.0
var state := State.PLAYING
var rewinds := 1
var checkpoint: Dictionary = {}
var pulses: Array = []
var msg := "吃：大漠 → 孤烟 → 直"
var msg_timer := 3.0
var font: Font

func _ready() -> void:
	font = _make_font()
	_setup()

func _make_font() -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"LXGW WenKai", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Arial Unicode MS"
	])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return sf

func _setup() -> void:
	chunks.clear()
	tokens.clear()
	pulses.clear()
	expected = 0
	ink = 100.0
	combo = 0
	grow = 0
	stun = 0.0
	acc = 0.0
	rewinds = 1
	state = State.PLAYING
	msg = "吃：大漠 → 孤烟 → 直"
	msg_timer = 3.0
	dir = Vector2i.RIGHT
	queue.clear()
	body = [Vector2i(3, 4), Vector2i(2, 4), Vector2i(1, 4)]
	load_poem()
	for i in chunks.size():
		tokens.append({"text": chunks[i]["text"], "cell": chunks[i]["cell"], "idx": i, "kind": "chunk", "alive": true})
	for d in _distractors:
		tokens.append({"text": d["text"], "cell": d["cell"], "idx": -1, "kind": "distractor", "alive": true})
	checkpoint = _snapshot()

var _distractors: Array = []

func load_poem() -> void:
	var f := FileAccess.open("res://data/poems.json", FileAccess.READ)
	if f == null:
		_fallback()
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY or not data.has("levels"):
		_fallback()
		return
	var lv: Dictionary = data["levels"][0]
	title = lv.get("title", title)
	author = "唐 · " + lv.get("author", "王维")
	line = lv.get("line", line)
	chunks.clear()
	for c in lv["chunks"]:
		chunks.append({"text": c["text"], "cell": Vector2i(int(c["cell"][0]), int(c["cell"][1]))})
	_distractors = lv.get("distractors", [])

func _fallback() -> void:
	chunks = [
		{"text": "大漠", "cell": Vector2i(2, 6)},
		{"text": "孤烟", "cell": Vector2i(5, 3)},
		{"text": "直", "cell": Vector2i(7, 5)},
	]
	_distractors = [
		{"text": "值", "cell": [4, 7]},
		{"text": "真", "cell": [6, 2]},
		{"text": "植", "cell": [3, 3]},
	]

# ---------- 输入 ----------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_UP, KEY_W: _push(Vector2i.UP)
		KEY_DOWN, KEY_S: _push(Vector2i.DOWN)
		KEY_LEFT, KEY_A: _push(Vector2i.LEFT)
		KEY_RIGHT, KEY_D: _push(Vector2i.RIGHT)
		KEY_Z: _rewind()
		KEY_R: _setup()

func _push(d: Vector2i) -> void:
	if state != State.PLAYING or queue.size() >= 2:
		return
	var last: Vector2i = dir if queue.is_empty() else queue[-1]
	if d != -last:
		queue.append(d)

# ---------- 循环 ----------

func _process(delta: float) -> void:
	if msg_timer > 0.0:
		msg_timer -= delta
	for p in pulses:
		p["t"] += delta
	pulses = pulses.filter(func(p): return p["t"] < 0.7)

	if state == State.PLAYING:
		if stun > 0.0:
			stun -= delta
		else:
			acc += delta
			var interval: float = maxf(0.18, 0.26 - expected * 0.004)
			while acc >= interval and state == State.PLAYING and stun <= 0.0:
				acc -= interval
				_tick()
	queue_redraw()

func _tick() -> void:
	if not queue.is_empty():
		dir = queue.pop_front()
	var head: Vector2i = body[0] + dir
	if not _in_bounds(head):
		_bump()
		return
	for i in range(body.size() - 1):
		if body[i] == head:
			_bump()
			return
	body.push_front(head)
	var t = _token_at(head)
	if t != null:
		_resolve(t)
	if grow > 0:
		grow -= 1
	elif body.size() > 1:
		body.pop_back()

func _resolve(t: Dictionary) -> void:
	if t["kind"] == "distractor":
		t["alive"] = false
		_lose(2.5)
		stun = 0.5
		pulses.append({"pos": _center(t["cell"]), "t": 0.0, "red": true})
		_say("「%s」是干扰字：和「直」像，但不是这句的字。" % t["text"])
		return
	if t["idx"] > expected:
		_lose(1.0)
		stun = 0.28
		_say("笔顺未到：先吃「%s」。" % chunks[expected]["text"])
		return
	if t["idx"] < expected:
		return
	# 正解
	t["alive"] = false
	expected += 1
	combo += 1
	ink = minf(100.0, ink + 2.0 + combo * 0.5)
	grow += 1
	pulses.append({"pos": _center(t["cell"]), "t": 0.0, "red": false})
	if expected % 3 == 0:
		checkpoint = _snapshot()
	if expected >= chunks.size():
		state = State.FINISHED
		_say("收笔。")
	else:
		_say("得字「%s」  连击 %d" % [t["text"], combo])

func _bump() -> void:
	_lose(1.0)
	stun = 0.4
	_say("顿笔。")

func _lose(v: float) -> void:
	ink -= v
	combo = 0
	if ink <= 0.0:
		ink = 0.0
		state = State.DEAD

func _rewind() -> void:
	if state != State.PLAYING or rewinds <= 0 or checkpoint.is_empty():
		_say("回锋已用完。")
		return
	rewinds -= 1
	body = (checkpoint["body"] as Array).duplicate()
	expected = checkpoint["expected"]
	ink = maxf(1.0, checkpoint["ink"] - 5.0)
	dir = checkpoint["dir"]
	queue.clear()
	stun = 0.3
	for t in tokens:
		if t["kind"] == "chunk":
			t["alive"] = t["idx"] >= expected
		else:
			t["alive"] = true
	_say("回锋：退回三字之前。")

func _snapshot() -> Dictionary:
	return {"body": body.duplicate(), "expected": expected, "ink": ink, "dir": dir}

# ---------- 工具 ----------

func _in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS

func _center(c: Vector2i) -> Vector2:
	return ORIGIN + Vector2(c.x * CELL + CELL * 0.5, c.y * CELL + CELL * 0.5)

func _cell_rect(c: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(c.x * CELL, c.y * CELL), Vector2(CELL, CELL))

func _token_at(c: Vector2i):
	for t in tokens:
		if t["alive"] and t["cell"] == c:
			return t
	return null

func _say(s: String) -> void:
	msg = s
	msg_timer = 2.2

# ---------- 绘制 ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), C_PAPER)
	_draw_board()
	_draw_scenery()
	_draw_tokens()
	_draw_snake()
	_draw_hud()

func _draw_board() -> void:
	var size := Vector2(COLS * CELL, ROWS * CELL)
	draw_rect(Rect2(ORIGIN - Vector2(10, 10), size + Vector2(20, 20)), Color(1, 1, 1, 0.22))
	for x in range(COLS + 1):
		draw_line(ORIGIN + Vector2(x * CELL, 0), ORIGIN + Vector2(x * CELL, size.y), C_GRID, 1.0)
	for y in range(ROWS + 1):
		draw_line(ORIGIN + Vector2(0, y * CELL), ORIGIN + Vector2(size.x, y * CELL), C_GRID, 1.0)

func _draw_scenery() -> void:
	# 沙丘：右下角几道淡墨弧
	var dune := Color(0.08, 0.07, 0.06, 0.10)
	draw_arc(ORIGIN + Vector2(420, 520), 150, PI, TAU, 40, dune, 2.0, true)
	draw_arc(ORIGIN + Vector2(520, 560), 190, PI * 1.05, TAU, 40, dune, 2.0, true)
	# 孤烟：从「孤烟」格向上的一缕
	var sx: float = _center(Vector2i(5, 3)).x
	var base_y: float = _center(Vector2i(5, 3)).y - 20
	for i in 8:
		var y: float = base_y - i * 22
		var off: float = sin(i * 0.9) * 6.0
		draw_line(Vector2(sx + off, y), Vector2(sx + off * 1.4, y - 18), Color(0.08, 0.07, 0.06, 0.18), 2.0, true)
	# 落日：右上淡朱砂圆
	draw_circle(ORIGIN + Vector2(500, 110), 46, Color(0.72, 0.16, 0.12, 0.10))

func _draw_tokens() -> void:
	for t in tokens:
		if not t["alive"]:
			continue
		var r := _cell_rect(t["cell"]).grow(-6)
		draw_rect(r, C_TOKEN)
		var edge := C_TOKEN_EDGE
		if t["kind"] == "chunk" and t["idx"] == expected:
			edge = Color(0.72, 0.16, 0.12, 0.55)
		draw_rect(r, edge, false, 2.0)
		if font != null:
			var size := 30
			var tw: float = font.get_string_size(t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			draw_string(font, Vector2(r.position.x + (r.size.x - tw) * 0.5, r.position.y + r.size.y * 0.68),
				t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, C_INK)
	# 墨滴涟漪
	for p in pulses:
		var k: float = p["t"] / 0.7
		var col: Color = Color(0.72, 0.16, 0.12, (1.0 - k) * 0.5) if p["red"] else Color(0.08, 0.07, 0.06, (1.0 - k) * 0.4)
		draw_arc(p["pos"], 8 + k * 34, 0, TAU, 32, col, 2.5, true)

func _draw_snake() -> void:
	for i in range(body.size() - 1):
		var a: Vector2 = _center(body[i])
		var b: Vector2 = _center(body[i + 1])
		var k: float = float(i) / maxf(1.0, float(body.size() - 1))
		draw_line(a, b, Color(0.08, 0.07, 0.06, 1.0 - k * 0.45), lerpf(26.0, 10.0, k), true)
	var head: Vector2 = _center(body[0])
	draw_circle(head, 15.0, C_INK)
	draw_circle(head + Vector2(4, -4), 3.0, C_PAPER)

func _draw_hud() -> void:
	if font == null:
		return
	var x := 700.0
	draw_string(font, Vector2(x, 130), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, C_INK)
	draw_string(font, Vector2(x, 166), author, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.08, 0.07, 0.06, 0.6))
	draw_line(Vector2(x, 186), Vector2(x + 480, 186), Color(0.08, 0.07, 0.06, 0.15), 1.0)

	draw_string(font, Vector2(x, 228), "本句", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.08, 0.07, 0.06, 0.55))
	var sx := x
	for i in chunks.size():
		var s: String = chunks[i]["text"] if i < expected else "＿＿"
		var col: Color = C_INK if i < expected else Color(0.08, 0.07, 0.06, 0.25)
		draw_string(font, Vector2(sx, 286), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, col)
		var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		sx += maxf(w + 18.0, 72.0)

	draw_string(font, Vector2(x, 366), "墨韵", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.08, 0.07, 0.06, 0.55))
	draw_rect(Rect2(x, 380, 420, 12), Color(0.08, 0.07, 0.06, 0.12))
	var fc: Color = C_RED if ink < 30.0 else C_INK
	draw_rect(Rect2(x, 380, 420 * (ink / 100.0), 12), fc)
	draw_string(font, Vector2(x, 424), "连击 %d   回锋 %d" % [combo, rewinds], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.08, 0.07, 0.06, 0.65))

	if msg_timer > 0.0:
		draw_string(font, Vector2(x, 492), msg, HORIZONTAL_ALIGNMENT_LEFT, 500, 20, Color(0.08, 0.07, 0.06, 0.85))

	draw_string(font, Vector2(x, 660), "方向键 / WASD 移动    Z 回锋    R 重开", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.08, 0.07, 0.06, 0.45))

	if state == State.FINISHED:
		draw_rect(Rect2(ORIGIN, Vector2(COLS * CELL, ROWS * CELL)), Color(0.945, 0.925, 0.870, 0.86))
		var t2 := "收笔"
		var w2: float = font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
		draw_string(font, Vector2(ORIGIN.x + (COLS * CELL - w2) * 0.5, ORIGIN.y + 250), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, C_INK)
		var t3 := line
		var w3: float = font.get_string_size(t3, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string(font, Vector2(ORIGIN.x + (COLS * CELL - w3) * 0.5, ORIGIN.y + 330), t3, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, C_RED)
		var t4 := "按 R 再来一局"
		var w4: float = font.get_string_size(t4, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font, Vector2(ORIGIN.x + (COLS * CELL - w4) * 0.5, ORIGIN.y + 400), t4, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.08, 0.07, 0.06, 0.6))
	elif state == State.DEAD:
		draw_rect(Rect2(ORIGIN, Vector2(COLS * CELL, ROWS * CELL)), Color(0.945, 0.925, 0.870, 0.86))
		var t5 := "墨尽"
		var w5: float = font.get_string_size(t5, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
		draw_string(font, Vector2(ORIGIN.x + (COLS * CELL - w5) * 0.5, ORIGIN.y + 260), t5, HORIZONTAL_ALIGNMENT_LEFT, -1, 60, C_RED)
		var t6 := "按 R 再来一局"
		var w6: float = font.get_string_size(t6, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font, Vector2(ORIGIN.x + (COLS * CELL - w6) * 0.5, ORIGIN.y + 330), t6, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.08, 0.07, 0.06, 0.6))
