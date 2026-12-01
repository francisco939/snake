extends Control
class_name BoardView

## 棋盘：网格、杯子蛋糕词块、蛇身与反馈特效全部在同一画布上绘制。

const RIPPLE_LIFE := 0.5

# --- 贴纸排版常量（测量与绘制必须同源，禁止各处再写死） ---
const CHIP_W_DESKTOP := 30.0
const CHIP_W_MOBILE := 28.0
const CHIP_FS_DESKTOP := 12
const CHIP_FS_MOBILE := 11
const STICKER_FS_DESKTOP := 20
const STICKER_FS_MOBILE := 16
const STICKER_FS_MIN := 15
const STICKER_PAD := 12.0

var game: Node
var cols := 9
var rows := 6
var cell_w := 95.0
var cell_h := 94.0
var mobile := false
var time := 0.0

var head_tex: Texture2D
var cakes: Array = []
var font_d: Font
var font_body: Font
var font_zh: Font

var sb_bg: StyleBoxFlat
var sb_sticker: StyleBoxFlat
var sb_next: StyleBoxFlat
var sb_combo: StyleBoxFlat
var sb_banner: StyleBoxFlat
var sb_pause: StyleBoxFlat

var drag_from := Vector2.ZERO
var dragging := false

func _init() -> void:
	head_tex = _trimmed(load("res://assets/snake_head.png"))
	cakes = [
		load("res://assets/cupcake_pink.png"),
		load("res://assets/cupcake_mint.png"),
		load("res://assets/cupcake_lemon.png"),
	]
	font_d = UI.display_font()
	font_body = UI.body_font()
	font_zh = UI.zh_bold_font()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	sb_bg = UI.box(Color("#202642"), 26, Color(1, 1, 1, 0.10), 1, 22)
	sb_sticker = UI.box(UI.CREAM, 9, Color(0, 0, 0, 0), 0, 8)
	sb_next = UI.box(UI.LEMON, 6, Color(0, 0, 0, 0), 0, 0)
	sb_combo = UI.box(Color(1, 0.48, 0.66, 0.16), 10, Color(1, 0.48, 0.66, 0.5), 1, 0)
	sb_banner = UI.box(Color(0.95, 0.31, 0.53, 0.94), 12, Color(1, 1, 1, 0.24), 1, 12)
	sb_pause = UI.box(Color(0.10, 0.12, 0.20, 0.94), 24, Color(1, 1, 1, 0.12), 1, 30)

func _trimmed(tex: Texture2D) -> Texture2D:
	var img := tex.get_image()
	if img == null:
		return tex
	var used := img.get_used_rect()
	if used.size.x <= 2 or used.size.y <= 2:
		return tex
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = used
	return at

func configure(c: int, r: int, is_mobile: bool, token_list: Array) -> void:
	cols = c
	rows = r
	mobile = is_mobile
	cell_w = size.x / float(cols)
	cell_h = size.y / float(rows)
	_measure_tokens(token_list)

func cell_center(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * cell_w, (float(c.y) + 0.5) * cell_h)

func cake_size() -> float:
	return 56.0 if mobile else 110.0

func sticker_height(t: Dictionary = {}) -> float:
	if t.has("sticker_h"):
		return float(t.sticker_h)
	var base: int = STICKER_FS_MOBILE if mobile else STICKER_FS_DESKTOP
	return float(base) + STICKER_PAD

func _text_w(text: String, fs: int) -> float:
	return font_d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

func _join_words(words: PackedStringArray, from: int, to: int) -> String:
	var out := ""
	for k in range(from, to):
		out += ("" if k == from else " ") + words[k]
	return out

func _two_line_layout(text: String, fs: int, max_w: float) -> Array:
	if _text_w(text, fs) <= max_w:
		return [text]
	var words := text.split(" ", false)
	if words.size() >= 2:
		var best: Array = []
		var best_w := 1.0e9
		for cut in range(1, words.size()):
			var l1 := _join_words(words, 0, cut)
			var l2 := _join_words(words, cut, words.size())
			var w1 := _text_w(l1, fs)
			var w2 := _text_w(l2, fs)
			if w1 <= max_w and w2 <= max_w and maxf(w1, w2) < best_w:
				best_w = maxf(w1, w2)
				best = [l1, l2]
		if not best.is_empty():
			return best
	# 没有可用空格时按字符拆分，第二行放不下就省略
	var cut := text.length()
	while cut > 0 and _text_w(text.substr(0, cut), fs) > max_w:
		cut -= 1
	if cut <= 0:
		return []
	var l1 := text.substr(0, cut).strip_edges()
	var rest := text.substr(cut).strip_edges()
	if rest == "":
		return [l1]
	return [l1, _fit_text(rest, fs, max_w)]

func _sticker_max_width() -> float:
	# 桌面同一行词块间距 285px；手机词块旁置，单侧可用约 260px
	return 260.0 if mobile else minf(size.x - 18.0, 276.0)

func _fit_text(text: String, fs: int, max_w: float) -> String:
	if max_w <= 0.0:
		return ""
	if font_d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
		return text
	var out := text
	while out.length() > 0:
		out = out.substr(0, out.length() - 1)
		if font_d.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
			break
	return out + "…"

func _chip_w() -> float:
	return CHIP_W_MOBILE if mobile else CHIP_W_DESKTOP

func _chip_fs() -> int:
	return CHIP_FS_MOBILE if mobile else CHIP_FS_DESKTOP

func _lines_complete(lines: Array, original: String) -> bool:
	# _two_line_layout 放不下时第二行会带省略号，这里确保两行拼起来就是原文，否则视为未排下
	if lines.size() != 2:
		return false
	var joined := (str(lines[0]) + str(lines[1])).replace(" ", "")
	return joined == original.replace(" ", "")

func _measure_tokens(token_list: Array) -> void:
	var chip := _chip_w()
	var max_w := _sticker_max_width()
	var text_max := max_w - chip - 11.0
	var fs_max := STICKER_FS_MOBILE if mobile else STICKER_FS_DESKTOP
	for t in token_list:
		var text: String = str(t.en)
		var fs := fs_max
		var lines: Array = []
		# 优先保字号：能单行就单行，否则拆两行，都不行才降 1px 重试（而不是一上来就缩字）
		while fs >= STICKER_FS_MIN:
			if _text_w(text, fs) <= text_max:
				lines = [text]
				break
			var two := _two_line_layout(text, fs, text_max)
			if two.size() == 2 and _lines_complete(two, text):
				lines = two
				break
			fs -= 1
		if lines.is_empty():
			# 到下限仍排不下：退化为省略号并标记，交由测试报 FAIL（不允许再降字号）
			fs = STICKER_FS_MIN
			lines = [_fit_text(text, fs, text_max)]
		lines = lines.slice(0, 2)
		t.long = lines.size() >= 2
		var widest := 0.0
		for l in lines:
			widest = maxf(widest, _text_w(str(l), fs))
		t.fs = fs
		t.lines = lines if lines.size() >= 2 else []
		t.label = str(lines[0])
		t.w = clampf(widest + chip + 11.0, 96.0, max_w)
		# 贴纸高度必须随字号与行数走：fs*行数 + 12（原为写死 22/26，22px 文字会顶出白块）
		t.sticker_h = float(fs) * float(maxi(lines.size(), 1)) + STICKER_PAD

func _process(delta: float) -> void:
	var frozen: bool = game != null and game.main != null and bool(game.main.get("test_mode"))
	if not frozen:
		time += delta
	queue_redraw()

# ------------------------------------------------------------------ draw
func _draw() -> void:
	draw_style_box(sb_bg, Rect2(Vector2.ZERO, size))
	_draw_grid()
	if game == null:
		return

	_draw_badge()
	_draw_snake()
	_draw_tokens()
	_draw_ripples()
	_draw_combo()
	_draw_banner()
	_draw_great()
	_draw_countdown()

func _draw_grid() -> void:
	var inset := 18.0
	var col := Color(1, 1, 1, 0.05)
	for i in range(1, cols):
		var x := i * cell_w
		draw_line(Vector2(x, inset), Vector2(x, size.y - inset), col, 1.0)
	for j in range(1, rows):
		var y := j * cell_h
		draw_line(Vector2(inset, y), Vector2(size.x - inset, y), col, 1.0)

func _draw_badge() -> void:
	if game == null or not ("level_index" in game):
		return
	var txt := "LEVEL %02d" % (int(game.level_index) + 1)
	if str(game.get("mode")) == "drill":
		txt = "DRILL"
	var w := 78.0 if mobile else 92.0
	var h := 20.0 if mobile else 22.0
	var r := Rect2(14.0 if mobile else 18.0, 12.0 if mobile else 16.0, w, h)
	draw_style_box(UI.box(Color(0.06, 0.08, 0.14, 0.62), 7, Color(1, 1, 1, 0.12), 1, 0), r)
	var fs := 8
	draw_string(font_body, Vector2(r.position.x, r.position.y + (h + font_body.get_ascent(fs) - font_body.get_descent(fs)) * 0.5),
		txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(0.97, 0.94, 0.87, 0.78))

func _snake_tick_t() -> float:
	# 0→1 表示「从上一格滑向当前格」的进度。测试帧、暂停、死亡后一律返回 1.0，
	# 保证截图基线与格子断言不受插值影响。
	if game == null:
		return 1.0
	# 探针：测试可注入固定进度以截取「滑行中间态」，-1 表示不干预
	var probe := float(game.get("interp_probe"))
	if probe >= 0.0:
		return clampf(probe, 0.0, 1.0)
	if game.main != null and bool(game.main.get("test_mode")):
		return 1.0
	if str(game.get("state")) != "playing":
		return 1.0
	var iv := maxf(0.0001, float(game.step_interval))
	return clampf(float(game.step_acc) / iv, 0.0, 1.0)

func _seg_center(i: int) -> Vector2:
	var cur := cell_center(game.body[i])
	var prev: Array = game.get("prev_body")
	if prev == null or i >= prev.size():
		return cur
	var t := _snake_tick_t()
	if t >= 1.0:
		return cur
	return cell_center(prev[i]).lerp(cur, t)

func _draw_snake() -> void:
	var body: Array = game.body
	if body.is_empty():
		return
	var progress: float = float(game.eaten) / maxf(1.0, float(game.chunks.size()))
	# 段尺寸贴近格距（桌面格宽 95.3 / 手机 65）：间隙从 39px 收到 20px 后，
	# 插值滑行时相邻节才连成一条，而不是三块各自平移的方块。
	var seg_w := 46.0 if mobile else 76.0
	var seg_h := 38.0 if mobile else 60.0
	var palette := [Color("#ff9dbd"), Color("#9cf3d0"), Color("#ffe39a"), Color("#9fe4ff")]
	for i in range(body.size() - 1, 0, -1):
		var c := _seg_center(i)
		var glow_a := 0.03 + progress * 0.10
		var glow := Rect2(c - Vector2(seg_w, seg_h) * 0.5 - Vector2(9, 9), Vector2(seg_w + 18, seg_h + 18))
		var gsb := UI.box(Color(1, 1, 1, glow_a), int((seg_h + 18) * 0.42), Color(0, 0, 0, 0), 0, 0)
		draw_style_box(gsb, glow)
		var col: Color = palette[(i - 1) % palette.size()]
		var r := Rect2(c - Vector2(seg_w, seg_h) * 0.5, Vector2(seg_w, seg_h))
		var shadow := Rect2(r.position + Vector2(0, 4), r.size)
		draw_style_box(UI.box(Color(0, 0, 0, 0.18), int(seg_h * 0.32), Color(0, 0, 0, 0), 0, 0), shadow)
		var sb := UI.box(col, int(seg_h * 0.32), Color(1, 1, 1, 0), 0, 0)
		draw_style_box(sb, r)
		var hi := UI.box(Color(1, 1, 1, 0.28), int(seg_h * 0.24), Color(0, 0, 0, 0), 0, 0)
		draw_style_box(hi, Rect2(r.position + Vector2(5, 4), Vector2(r.size.x - 10, r.size.y * 0.34)))
		var lo := UI.box(Color(0, 0, 0, 0.12), int(seg_h * 0.20), Color(0, 0, 0, 0), 0, 0)
		draw_style_box(lo, Rect2(r.position + Vector2(5, r.size.y * 0.66), Vector2(r.size.x - 10, r.size.y * 0.24)))
		if progress > 0.35:
			draw_circle(c + Vector2(seg_w * 0.22, -seg_h * 0.16), 2.2, Color(1, 1, 1, 0.6 * progress))

	var hc := _seg_center(0)
	var rot := 0.0
	match game.dir:
		Vector2i.LEFT:
			rot = -8.0
		Vector2i.RIGHT:
			rot = 8.0
		Vector2i.UP:
			rot = -16.0
		Vector2i.DOWN:
			rot = 2.0
	var bob := 0.0 if GameSettings.reduce_motion else sin(time * 3.2) * 2.0
	var hs := 66.0 if mobile else 106.0
	var hh := hs * 1.10
	var head_pos := hc + Vector2(0, bob - (4.0 if mobile else 12.0))
	draw_set_transform(head_pos + Vector2(0, hh * 0.34), 0, Vector2(1, 0.30))
	draw_circle(Vector2.ZERO, hs * 0.34, Color(0, 0, 0, 0.24))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_set_transform(head_pos, deg_to_rad(rot), Vector2.ONE)
	draw_texture_rect(head_tex, Rect2(-hs * 0.5, -hh * 0.5, hs, hh), false)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if progress > 0.15:
		draw_circle(head_pos, hs * 0.74, Color(1, 1, 1, 0.02 + 0.05 * progress))

func _draw_tokens() -> void:
	var cake_sz := cake_size()
	var reduced := GameSettings.reduce_motion
	for t in game.tokens:
		if not bool(t.alive):
			continue
		var base := cell_center(t.cell)
		var shake := 0.0
		if float(t.get("shake", 0.0)) > 0.0 and not reduced:
			shake = sin(float(t.shake) * 46.0) * 4.0
		var bob := 0.0 if reduced else sin(time * 2.1 + float(t.phase)) * (2.0 if mobile else 3.6)
		var cake_pos := base + Vector2(shake, bob - (8.0 if mobile else 10.0))

		# sparkles
		if not reduced:
			var tw := 0.45 + 0.55 * absf(sin(time * 1.7 + float(t.phase)))
			_star(base + Vector2(-cake_sz * 0.52, -cake_sz * 0.30), 3.0 if mobile else 4.0, Color(1, 1, 1, 0.55 * tw))
			_star(base + Vector2(cake_sz * 0.58, -cake_sz * 0.02), 2.4 if mobile else 3.2, Color(1, 1, 1, 0.40 * tw))

		draw_set_transform(Vector2(cake_pos.x, base.y + cake_sz * 0.32), 0, Vector2(1, 0.30))
		draw_circle(Vector2.ZERO, cake_sz * 0.34, Color(0, 0, 0, 0.22))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		var tex: Texture2D = cakes[int(t.idx) % cakes.size()]
		draw_texture_rect(tex, Rect2(cake_pos - Vector2(cake_sz, cake_sz) * 0.5, Vector2(cake_sz, cake_sz)), false)

		_draw_sticker(t, base, cake_sz)
		if int(t.idx) == int(game.expected) and game.state == "playing" and game.next_visible():
			var tag_w := 38.0 if mobile else 40.0
			var tag_h := 16.0 if mobile else 18.0
			var tag_y := base.y - cake_sz * 0.5 - tag_h - 4.0
			var tag_x := clampf(base.x - tag_w * 0.5, 10.0, size.x - 10.0 - tag_w)
			var tr := Rect2(tag_x, tag_y, tag_w, tag_h)
			draw_style_box(sb_next, tr)
			var tag_fs := 7 if mobile else 9
			draw_string(font_body, Vector2(tr.position.x, tr.position.y + (tr.size.y + font_body.get_ascent(tag_fs) - font_body.get_descent(tag_fs)) * 0.5),
				"NEXT", HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, tag_fs, UI.INK)
		if int(t.get("wrong", 0)) > 0:
			var bc := Vector2(base.x + cake_sz * 0.34, base.y - cake_sz * 0.34)
			draw_circle(bc, 10.0 if mobile else 11.0, Color(0.95, 0.31, 0.53, 0.94))
			draw_line(bc - Vector2(3, 3), bc + Vector2(3, 3), Color.WHITE, 1.6)
			draw_line(bc + Vector2(-3, 3), bc + Vector2(3, -3), Color.WHITE, 1.6)

func _sticker_origin(t: Dictionary, base: Vector2, cake_sz: float) -> Vector2:
	var w: float = t.w
	var h := sticker_height(t)
	if mobile:
		# 手机：蛋糕与贴纸左右错位排列，避免遮挡相邻行
		var y := base.y - h * 0.5
		var x := 0.0
		if int(t.cell.x) <= 0:
			x = base.x + cake_sz * 0.5 + 5.0
		else:
			x = base.x - cake_sz * 0.5 - 5.0 - w
		return Vector2(clampf(x, 9.0, size.x - 9.0 - w), y)
	var x2 := clampf(base.x - w * 0.5, 9.0, size.x - 9.0 - w)
	return Vector2(x2, base.y + cake_sz * 0.5 + 3.0)

func _draw_sticker(t: Dictionary, base: Vector2, cake_sz: float) -> void:
	var fs: int = t.get("fs", STICKER_FS_MOBILE if mobile else STICKER_FS_DESKTOP)
	var h := sticker_height(t)
	var w: float = t.w
	var pos := _sticker_origin(t, base, cake_sz)
	var view := Rect2(pos, Vector2(w, h))
	var sb := sb_sticker.duplicate()
	sb.shadow_size = 6
	draw_style_box(sb, view)
	# chip 几何：宽度与字号全部走常量，与 _measure_tokens 同源
	var chip_w := _chip_w()
	var chip_h := minf(26.0, h - 8.0)
	var lines: Array = t.get("lines", [])
	var nlines: int = 2 if lines.size() >= 2 else 1
	var line_h := float(fs) + 2.0
	var total_h := line_h * float(nlines) - 2.0
	var text_top := pos.y + (h - total_h) * 0.5
	# chip 与首行文字垂直居中对齐（原为固定 pos.y+3，两行贴纸上会悬空错位）
	var chip_y := clampf(text_top + line_h * 0.5 - chip_h * 0.5, pos.y + 3.0, pos.y + h - chip_h - 3.0)
	var chip := Rect2(pos.x + 3.0, chip_y, chip_w, chip_h)
	var rolesb := UI.box(UI.role_color(t.role), 4, Color(0, 0, 0, 0), 0, 0)
	draw_style_box(rolesb, chip)
	var cfs := _chip_fs()
	var c_asc := font_zh.get_ascent(cfs)
	var c_desc := font_zh.get_descent(cfs)
	draw_string(font_zh, Vector2(chip.position.x, chip.position.y + (chip.size.y + c_asc - c_desc) * 0.5),
		t.role, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, cfs, UI.INK)
	var asc := font_d.get_ascent(fs)
	var desc := font_d.get_descent(fs)
	# 文字起始 x 恒定（chip 槽常驻），保证两种信息态宽度一致、不产生重排
	var text_x := chip.position.x + chip_w + 5.0
	var text_w := w - chip_w - 11.0
	if nlines >= 2:
		var first_y := text_top + asc
		for li in 2:
			draw_string(font_d, Vector2(text_x, first_y + line_h * li),
				str(lines[li]), HORIZONTAL_ALIGNMENT_LEFT, text_w, fs, UI.INK)
	else:
		var base_y := pos.y + (h + asc - desc) * 0.5
		var label: String = t.get("label", t.en)
		draw_string(font_d, Vector2(text_x, base_y), label, HORIZONTAL_ALIGNMENT_LEFT, text_w, fs, UI.INK)

func _star(c: Vector2, r: float, col: Color) -> void:
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), col, 1.4)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), col, 1.4)
	draw_line(c - Vector2(r * 0.55, r * 0.55), c + Vector2(r * 0.55, r * 0.55), Color(col, col.a * 0.6), 1.0)
	draw_line(c - Vector2(r * 0.55, -r * 0.55), c + Vector2(r * 0.55, -r * 0.55), Color(col, col.a * 0.6), 1.0)

func _draw_ripples() -> void:
	if GameSettings.reduce_motion:
		return
	for r in game.ripples:
		var p: float = float(r.t) / RIPPLE_LIFE
		if p < 0.0 or p > 1.0:
			continue
		var c: Vector2 = r.pos
		var radius := 18.0 + p * (64.0 if mobile else 96.0)
		var a := (1.0 - p) * 0.55
		draw_arc(c, radius, 0, TAU, 56, Color(0.435, 0.890, 0.714, a * 0.8), 1.4, true)
		if p > 0.12:
			var p2 := p - 0.12
			draw_arc(c, 18.0 + p2 * (64.0 if mobile else 96.0), 0, TAU, 56, Color(0.380, 0.788, 0.960, (1.0 - p2) * 0.28), 1.0, true)

func _draw_combo() -> void:
	if int(game.combo) < 2 or float(game.banner_t) > 0.0:
		return
	var txt := "COMBO × %d" % int(game.combo)
	var w := 100.0 if not mobile else 86.0
	var h := 28.0 if not mobile else 24.0
	var r := Rect2(size.x - w - 20.0, 18.0, w, h)
	draw_style_box(sb_combo, r)
	draw_string(font_d, Vector2(r.position.x, r.position.y + (h + font_d.get_ascent(10) - font_d.get_descent(10)) * 0.5),
		txt, HORIZONTAL_ALIGNMENT_CENTER, w, 10 if mobile else 11, UI.PINK)

func _banner_metrics() -> Dictionary:
	var txt: String = str(game.banner_text) if game != null else ""
	var fs := 10 if mobile else 12
	var max_w := size.x - 64.0
	while fs > 7 and font_body.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	var tw := font_body.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := minf(tw + 32.0, size.x - 32.0)
	var h := 30.0 if mobile else 34.0
	return {"fs": fs, "w": w, "h": h, "tw": tw}

func banner_font_size() -> int:
	return int(_banner_metrics().get("fs", 10))

func banner_text_width() -> float:
	return float(_banner_metrics().get("tw", 0.0))

func _draw_banner() -> void:
	if float(game.banner_t) <= 0.0:
		return
	var txt: String = game.banner_text
	var m := _banner_metrics()
	var fs: int = m.fs
	var w: float = m.w
	var h: float = m.h
	var r := Rect2((size.x - w) * 0.5, 18.0 if mobile else 24.0, w, h)
	draw_style_box(sb_banner, r)
	draw_string(font_body, Vector2(r.position.x, r.position.y + (h + font_body.get_ascent(fs) - font_body.get_descent(fs)) * 0.5),
		txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color.WHITE)

func _draw_great() -> void:
	if float(game.great_t) <= 0.0:
		return
	var reduced := GameSettings.reduce_motion
	var p := 1.0 - clampf(float(game.great_t) / 0.95, 0.0, 1.0)
	var s := 1.0
	if not reduced:
		s = 0.78 + 0.22 * clampf(p / 0.22, 0.0, 1.0)
		if p > 0.82:
			s = 1.0 - 0.06 * ((p - 0.82) / 0.18)
	var alpha := clampf(float(game.great_t) * 3.0, 0.0, 1.0)
	var fs := 34 if mobile else 50
	var center := Vector2(size.x * 0.5, size.y * 0.27)
	# 柔和光晕替代深色底板，避免遮住棋盘
	if not reduced:
		for k in 3:
			draw_circle(center, fs * (0.95 + 0.26 * k), Color(1, 0.86, 0.55, 0.030 * alpha))
	draw_set_transform(center, deg_to_rad(-3.0), Vector2(s, s))
	var tw := font_d.get_string_size("Great!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font_d, Vector2(-tw * 0.5 + 2, 5), "Great!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.71, 0.42, 0.0, alpha * 0.85))
	draw_string(font_d, Vector2(-tw * 0.5, 0), "Great!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.82, 0.4, alpha))
	var sub: String = game.great_sub
	var sfs := 11 if mobile else 15
	var sw := font_body.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
	draw_string(font_body, Vector2(-sw * 0.5, fs * 0.76), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, Color(0.97, 0.94, 0.87, alpha))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _draw_countdown() -> void:
	if game.state != "countdown":
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.08, 0.14, 0.48))
	var n := int(ceil(float(game.countdown)))
	if n < 1:
		n = 1
	var pop: float = 1.0 - (float(game.countdown) - floorf(float(game.countdown)))
	var pop_mul := 1.0 if GameSettings.reduce_motion else (1.0 + 0.10 * (1.0 - pop))
	var fs := int((92 if not mobile else 64) * pop_mul)
	var center := Vector2(size.x * 0.5, size.y * 0.46)
	var txt := str(n)
	var tw := font_d.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font_d, Vector2(center.x - tw * 0.5, center.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.LEMON)
	var fs2 := 16 if not mobile else 12
	var title := "准备好了吗？"
	var tw2 := font_zh.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	draw_string(font_zh, Vector2(center.x - tw2 * 0.5, center.y - fs * 0.9), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, UI.CREAM)
	var fs3 := 11 if not mobile else 10
	var sub := "按顺序吃掉下一个词块"
	var tw3 := font_zh.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
	draw_string(font_zh, Vector2(center.x - tw3 * 0.5, center.y + fs * 0.75), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, UI.MUTED)

func token_boxes() -> Array:
	var out: Array = []
	if game == null:
		return out
	var cake_sz := cake_size()
	for t in game.tokens:
		if not bool(t.alive):
			continue
		var base := cell_center(t.cell)
		var pos := _sticker_origin(t, base, cake_sz)
		out.append({
			"idx": int(t.idx),
			"sticker": Rect2(pos, Vector2(t.w, sticker_height(t))),
			"cake": Rect2(base.x - cake_sz * 0.5, base.y - cake_sz * 0.5 - 4.0, cake_sz, cake_sz + 4.0),
		})
	return out

# ------------------------------------------------------------------ input
func _gui_input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				drag_from = event.position
				dragging = true
			else:
				dragging = false
	elif event is InputEventScreenTouch:
		if event.pressed:
			drag_from = event.position
			dragging = true
		else:
			dragging = false
	elif event is InputEventScreenDrag:
		if dragging:
			_try_swipe(event.position)
	elif event is InputEventMouseMotion and dragging:
		_try_swipe(event.position)

func _try_swipe(pos: Vector2) -> void:
	var d := pos - drag_from
	if d.length() < (24.0 if mobile else 30.0):
		return
	if absf(d.x) > absf(d.y):
		game.set_dir(Vector2i.RIGHT if d.x > 0 else Vector2i.LEFT)
	else:
		game.set_dir(Vector2i.DOWN if d.y > 0 else Vector2i.UP)
	drag_from = pos
