extends RefCounted
class_name UI

# ---------------------------------------------------------------- palette
const BG := Color("#141726")
const PANEL := Color("#232842")
const CREAM := Color("#f8efdf")
const INK := Color("#171a2b")
const TEXT := Color("#f7f2e8")
const MUTED := Color("#a9b0c7")
const MUTED_DIM := Color("#8b93aa")
const PINK := Color("#ff7aa8")
const MINT := Color("#6fe3b6")
const LEMON := Color("#ffd166")
const BLUE := Color("#61c9f5")
const ORANGE := Color("#ff9f45")
const BORDER := Color(1, 1, 1, 0.10)

const ROLE_COLORS := {
	"主": Color("#61c9f5"),
	"谓": Color("#ff7aa8"),
	"宾": Color("#ffd166"),
	"定": Color("#6fe3b6"),
	"状": Color("#a78bfa"),
	"从句": Color("#ff9f45"),
}
const ROLE_KEYS := {
	"主": "SUBJECT",
	"谓": "PREDICATE",
	"宾": "OBJECT",
	"定": "MODIFIER",
	"状": "ADVERBIAL",
	"从句": "CLAUSE",
}

static var _f_display: Font
static var _f_body: Font
static var _f_zh: Font
static var _f_zh_bold: Font
static var _f_tracked: Dictionary = {}

# ---------------------------------------------------------------- fonts
static func _mk_font(names: Array, weight: int, embolden: float, spacing: int = 0) -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(names)
	sf.font_weight = weight
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	sf.allow_system_fallback = true
	var fv := FontVariation.new()
	fv.base_font = sf
	fv.variation_embolden = embolden
	fv.spacing_glyph = spacing
	return fv

## 布局断点判定的尺寸来源。
## stretch=canvas_items 时逻辑视口恒为基准 1440×900，无法反映真实窗口大小，
## 因此窄屏判定必须回落到物理窗口尺寸，否则手机布局分支永远不会触发。
static func window_probe(fallback: Vector2) -> Vector2:
	if DisplayServer.get_name() == "headless":
		return fallback
	var w := DisplayServer.window_get_size()
	if w.x <= 0 or w.y <= 0:
		return fallback
	return Vector2(w)

## 全项目唯一的窄屏断点：物理窗口宽 < 980 或竖屏即走手机布局。
static func is_narrow(fallback: Vector2) -> bool:
	var probe := window_probe(fallback)
	return probe.x < 980.0 or probe.x < probe.y

static func display_font() -> Font:
	if _f_display == null:
		_f_display = _mk_font(["Segoe UI", "Arial", "Microsoft YaHei", "Noto Sans SC"], 800, 0.32)
	return _f_display

static func body_font() -> Font:
	if _f_body == null:
		_f_body = _mk_font(["Segoe UI", "Arial", "Microsoft YaHei", "Noto Sans SC"], 600, 0.0)
	return _f_body

static func zh_font() -> Font:
	if _f_zh == null:
		_f_zh = _mk_font(["Noto Sans SC", "Microsoft YaHei", "PingFang SC"], 500, 0.0)
	return _f_zh

static func zh_bold_font() -> Font:
	if _f_zh_bold == null:
		_f_zh_bold = _mk_font(["Noto Sans SC", "Microsoft YaHei", "PingFang SC"], 800, 0.12)
	return _f_zh_bold

static func font_of(kind: String) -> Font:
	match kind:
		"display":
			return display_font()
		"zh":
			return zh_font()
		"zh_bold":
			return zh_bold_font()
		_:
			return body_font()

static func tracked(spacing: int) -> Font:
	if not _f_tracked.has(spacing):
		_f_tracked[spacing] = _mk_font(["Segoe UI", "Arial", "Microsoft YaHei", "Noto Sans SC"], 700, 0.10, spacing)
	return _f_tracked[spacing]

static func apply_font(l: Control, kind: String) -> void:
	l.add_theme_font_override("font", font_of(kind))

# ---------------------------------------------------------------- text
static func text(txt: String, size: int, color := TEXT, kind := "body", spacing := 0) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", tracked(spacing) if spacing > 0 else font_of(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_constant_override("line_spacing", -1)
	return l

static func rich(size: int, kind := "body", color := TEXT) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := font_of(kind)
	r.add_theme_font_override("normal_font", f)
	r.add_theme_font_override("bold_font", display_font())
	r.add_theme_font_override("italics_font", f)
	r.add_theme_font_override("bold_italics_font", display_font())
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_font_size_override("italics_font_size", size)
	r.add_theme_font_size_override("bold_italics_font_size", size)
	r.add_theme_color_override("default_color", color)
	return r

# ---------------------------------------------------------------- shapes
static func box(bg: Color, radius := 20, border := BORDER, border_w := 1, shadow := 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 10
	sb.anti_aliasing = true
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	if shadow > 0:
		sb.shadow_color = Color(0, 0, 0, 0.28)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, 10)
	return sb

static func pad_box(bg: Color, radius := 20, border := BORDER, border_w := 1, shadow := 18, pad := 16) -> StyleBoxFlat:
	var sb := box(bg, radius, border, border_w, shadow)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb

static func panel(bg: Color, radius := 20, border := BORDER, border_w := 1, shadow := 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, radius, border, border_w, shadow))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p

static func padded_panel(bg: Color, radius := 20, border := BORDER, border_w := 1, shadow := 18, pad := 16) -> PanelContainer:
	var p := panel(bg, radius, border, border_w, shadow)
	p.add_theme_stylebox_override("panel", pad_box(bg, radius, border, border_w, shadow, pad))
	return p

static func role_color(role: String) -> Color:
	return ROLE_COLORS.get(role, BLUE)

static func role_key(role: String) -> String:
	return ROLE_KEYS.get(role, "CHUNK")

static func chip(role: String, fs := 10, height := 20) -> PanelContainer:
	var c := PanelContainer.new()
	var sb := box(role_color(role), 6, Color(0, 0, 0, 0), 0, 0)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	c.add_theme_stylebox_override("panel", sb)
	c.custom_minimum_size = Vector2(0, height)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := text(role, fs, INK, "zh_bold")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	c.add_child(l)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func tag_pill(txt: String, fg: Color, bg: Color, fs := 11, pad_x := 9, pad_y := 4) -> PanelContainer:
	var c := PanelContainer.new()
	var sb := box(bg, 8, Color(0, 0, 0, 0), 0, 0)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	c.add_theme_stylebox_override("panel", sb)
	var l := text(txt, fs, fg, "display")
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	c.add_child(l)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

# ---------------------------------------------------------------- buttons
static func _button_base(txt: String, w: float, h: float, fs: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", display_font())
	b.add_theme_font_size_override("font_size", fs)
	b.pressed.connect(func(): click_sfx())
	return b

static func _audio_bus() -> Node:
	var loop = Engine.get_main_loop()
	if loop is SceneTree:
		var root: Node = loop.root
		if root != null:
			return root.get_node_or_null("AudioBus")
	return null

static func click_sfx() -> void:
	var bus := _audio_bus()
	if bus != null and bus.has_method("play_click"):
		bus.play_click()

static func primary_button(txt: String, w := 270.0, h := 60.0, fs := 20) -> Button:
	var b := _button_base(txt, w, h, fs)
	var n := box(Color("#ffcf5c"), 18, Color(1, 1, 1, 0.42), 0, 0)
	n.border_width_top = 2
	n.shadow_color = Color(1, 0.63, 0.2, 0.30)
	n.shadow_size = 18
	n.shadow_offset = Vector2(0, 9)
	var hv := box(Color("#ffdc82"), 18, Color(1, 1, 1, 0.5), 0, 0)
	hv.border_width_top = 2
	hv.shadow_color = Color(1, 0.63, 0.2, 0.36)
	hv.shadow_size = 20
	hv.shadow_offset = Vector2(0, 10)
	var pr := box(Color("#f2ba42"), 18, Color(1, 1, 1, 0.24), 0, 0)
	pr.border_width_top = 2
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color("#241a0e"))
	b.add_theme_color_override("font_hover_color", Color("#241a0e"))
	b.add_theme_color_override("font_pressed_color", Color("#241a0e"))
	return b

static func ghost_button(txt: String, w := 160.0, h := 46.0, fs := 14) -> Button:
	var b := _button_base(txt, w, h, fs)
	var n := box(Color(1, 1, 1, 0.05), 14, Color(1, 1, 1, 0.16), 1, 0)
	var hv := box(Color(1, 1, 1, 0.10), 14, Color(1, 1, 1, 0.26), 1, 0)
	var pr := box(Color(1, 1, 1, 0.14), 14, Color(1, 1, 1, 0.3), 1, 0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", CREAM)
	return b

static func icon_button(txt: String, s := 44.0, fs := 16) -> Button:
	var b := _button_base(txt, s, s, fs)
	var n := box(Color(1, 1, 1, 0.06), 14, Color(1, 1, 1, 0.14), 1, 0)
	var hv := box(Color(1, 1, 1, 0.12), 14, Color(1, 1, 1, 0.24), 1, 0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", TEXT)
	return b

# ---------------------------------------------------------------- brand / topbar
static func brand(wide := true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14 if wide else 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img := TextureRect.new()
	img.texture = load("res://assets/snake_head.png")
	img.custom_minimum_size = Vector2(58, 58) if wide else Vector2(38, 38)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(img)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(text("SENTENCE SNAKE", 20 if wide else 14, TEXT, "display", 3 if wide else 1))
	col.add_child(text("长句组块贪吃蛇 · GODOT 4", 11 if wide else 8, MUTED, "body", 2 if wide else 1))
	row.add_child(col)
	return row

static func toggle_fullscreen() -> void:
	var win := DisplayServer.window_get_mode()
	if win == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

# ---------------------------------------------------------------- sentence text
static func sentence_bbcode(ls: String, chunks: Array, accents := true, highlight := -1) -> String:
	var out := ""
	var cursor := 0
	for j in chunks.size():
		var c: Dictionary = chunks[j]
		var en: String = c.en
		var idx := ls.find(en, cursor)
		if idx < 0:
			continue
		out += _esc(ls.substr(cursor, idx - cursor))
		var col := TEXT
		if accents:
			var role: String = c.role
			if role == "定" or role == "状":
				col = LEMON
			elif role == "从句":
				col = ORANGE
		if j == highlight:
			out += "[bgcolor=#3d4466]"
		out += "[color=#%s][b]%s[/b][/color]" % [col.to_html(false), _esc(en)]
		if j == highlight:
			out += "[/bgcolor]"
		cursor = idx + en.length()
	out += _esc(ls.substr(cursor))
	return out

static func zh_progress_bbcode(chunks: Array, eaten: int) -> String:
	var parts: Array[String] = []
	for i in chunks.size():
		var zh: String = chunks[i].zh
		if i < eaten:
			parts.append("[color=#%s]%s[/color]" % [MINT.to_html(false), zh])
		elif i == eaten:
			parts.append("[color=#%s][u]%s[/u][/color]" % [LEMON.to_html(false), zh])
		else:
			parts.append("[color=#8b93aa]%s[/color]" % zh)
	return "   ".join(parts)

static func _esc(s: String) -> String:
	return s.replace("[", "［").replace("]", "］")

static func stars_text(n: int, total := 3) -> String:
	var s := ""
	for i in total:
		s += "★" if i < n else "☆"
	return s

static func stars_row(n: int, fs := 14, total := 3) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in total:
		var l := text("★" if i < n else "☆", fs, LEMON if i < n else Color(1, 1, 1, 0.20), "zh_bold")
		row.add_child(l)
	return row

# ---------------------------------------------------------------- misc
static func thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return ("-" if n < 0 else "") + out

static func mmss(seconds: float) -> String:
	var t := int(seconds)
	return "%02d:%02d" % [t / 60, t % 60]

static func style_scroll(scroll: ScrollContainer) -> void:
	var vb := scroll.get_v_scroll_bar()
	vb.custom_minimum_size = Vector2(6, 0)
	var track := box(Color(1, 1, 1, 0.03), 3, Color(0, 0, 0, 0), 0, 0)
	var grab := box(Color(1, 1, 1, 0.16), 3, Color(0, 0, 0, 0), 0, 0)
	var grab_h := box(Color(1, 1, 1, 0.26), 3, Color(0, 0, 0, 0), 0, 0)
	vb.add_theme_stylebox_override("scroll", track)
	vb.add_theme_stylebox_override("grabber", grab)
	vb.add_theme_stylebox_override("grabber_highlight", grab_h)
	vb.add_theme_stylebox_override("grabber_pressed", grab_h)

static func dim(parent: Control, alpha := 0.58) -> ColorRect:
	var d := ColorRect.new()
	d.color = Color(0, 0, 0, alpha)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(d)
	return d

static func fade_in(node: CanvasItem, dur := 0.28) -> void:
	node.modulate.a = 0.0
	var t := node.create_tween()
	t.tween_property(node, "modulate:a", 1.0, dur)

static func dot_texture(size := 22, radius := 1.2, alpha := 0.10) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(size * 0.5, size * 0.5)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d <= radius:
				img.set_pixel(x, y, Color(1, 1, 1, alpha))
			elif d <= radius + 1.0:
				img.set_pixel(x, y, Color(1, 1, 1, alpha * 0.35))
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- audio
static func chime(freqs: Array, dur := 0.45, rate := 22050, gain := 0.7) -> AudioStreamWAV:
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		for k in freqs.size():
			var start := 0.055 * k
			if t < start:
				continue
			var tt := t - start
			var f: float = freqs[k]
			v += sin(TAU * f * tt) * exp(-tt * 7.0) * 0.30
		v = clampf(v * gain, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	return s

static func buzz(freq := 180.0, dur := 0.24, rate := 22050) -> AudioStreamWAV:
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var v := sin(TAU * freq * t) * 0.22 + sin(TAU * freq * 1.5 * t) * 0.10
		v *= exp(-t * 6.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	return s

static func click_tick() -> AudioStreamWAV:
	return chime([1174.66, 1567.98], 0.075, 22050, 0.42)

static func fanfare() -> AudioStreamWAV:
	return chime([523.25, 659.25, 783.99, 1046.5], 0.9, 22050, 0.62)

static func music_loop(rate := 22050) -> AudioStreamWAV:
	# 程序化生成的柔和琶音循环（Am - F - C - G），无外部素材。
	var step := 0.45
	var steps := 16
	var total := int(round(step * float(steps) * float(rate)))
	var roots := [220.0, 174.61, 261.63, 196.0]
	var thirds := [261.63, 220.0, 329.63, 246.94]
	var fifths := [329.63, 261.63, 392.0, 293.66]
	var data := PackedByteArray()
	data.resize(total * 2)
	for i in total:
		var t := float(i) / float(rate)
		var v := 0.0
		var cur := int(floor(t / step))
		for back in 3:
			var si := cur - back
			if si < 0:
				continue
			var lt := t - float(si) * step
			if lt < 0.0:
				continue
			var chord: int = (si / 4) % 4
			var pick: int = si % 4
			var freq: float = roots[chord]
			if pick == 1:
				freq = thirds[chord]
			elif pick >= 2:
				freq = fifths[chord]
			var env := minf(1.0, lt / 0.018) * exp(-lt * 4.6)
			var amp := 0.16 if back == 0 else 0.10
			v += sin(TAU * freq * lt) * env * amp
			if back == 0:
				v += sin(TAU * freq * 2.0 * lt) * env * 0.032
		# 低音铺底：每 4 步换一次和弦
		var bass_start := float(cur / 4 * 4) * step
		var blt := t - bass_start
		if blt >= 0.0 and blt < 1.9:
			var bass_env := minf(1.0, blt / 0.09) * exp(-blt * 1.35)
			v += sin(TAU * roots[(cur / 4) % 4] * 0.5 * blt) * bass_env * 0.085
		v = clampf(v * 0.8, -0.92, 0.92)
		data.encode_s16(i * 2, int(v * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = total
	return s
