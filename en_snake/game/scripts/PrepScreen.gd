extends Control
class_name PrepScreen

signal begin_requested
signal back_requested

var main: Node
var level_index := 0
var mode := "practice"
var level: Dictionary = {}
var vw := 1440.0
var vh := 900.0
var narrow := false
var zh_layer: Control
var chunk_rows: Array = []
var chunk_refs: Array = []
var primary_btn: Button

func setup(main_ref: Node, idx: int, m: String, lv: Dictionary, viewport_size: Vector2) -> void:
	main = main_ref
	level_index = idx
	mode = m
	level = lv
	vw = viewport_size.x
	vh = viewport_size.y
	narrow = vw < 980.0 or vw < vh
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _build() -> void:
	chunk_refs.clear()
	if narrow:
		_build_narrow()
	else:
		_build_wide()

# ------------------------------------------------------------------ shared
func _topbar(wide: bool) -> void:
	var h := 92.0 if wide else 64.0
	var pad := 56.0 if wide else 16.0
	var brand := UI.brand(wide)
	brand.position = Vector2(pad, (h - (58.0 if wide else 38.0)) * 0.5)
	add_child(brand)
	brand.reset_size()

	var right_w := 240.0 if wide else 40.0
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.alignment = BoxContainer.ALIGNMENT_END
	right.position = Vector2(vw - pad - right_w, (h - 44.0) * 0.5)
	right.size = Vector2(right_w, 44.0)
	if wide:
		var back := UI.ghost_button("← 返回语句", 128, 44, 13)
		back.pressed.connect(func(): back_requested.emit())
		right.add_child(back)
		var fs := UI.icon_button("⛶", 44, 15)
		fs.pressed.connect(UI.toggle_fullscreen)
		right.add_child(fs)
	else:
		var back := UI.icon_button("←", 36, 16)
		back.pressed.connect(func(): back_requested.emit())
		right.add_child(back)
	add_child(right)

	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.05)
	line.position = Vector2(0, h)
	line.size = Vector2(vw, 1)
	add_child(line)

func _countdown_badge(pos: Vector2, size: float) -> void:
	var circle := Panel.new()
	circle.add_theme_stylebox_override("panel", UI.box(UI.LEMON, int(size * 0.5), Color(0, 0, 0, 0), 0, 0))
	circle.position = pos
	circle.size = Vector2(size, size)
	add_child(circle)
	var num := UI.text("3", int(size * 0.44), UI.INK, "display")
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.position = Vector2.ZERO
	num.size = Vector2(size, size)
	circle.add_child(num)
	var glow := Panel.new()
	glow.add_theme_stylebox_override("panel", UI.box(Color(1, 0.82, 0.4, 0.10), int(size * 0.5), Color(0, 0, 0, 0), 0, 0))
	glow.position = pos - Vector2(size * 0.14, size * 0.14)
	glow.size = Vector2(size * 1.28, size * 1.28)
	add_child(glow)
	move_child(glow, circle.get_index())
	if not GameSettings.reduce_motion:
		var t := create_tween().set_loops()
		t.tween_property(circle, "modulate", Color(1, 1, 1, 0.86), 0.9)
		t.tween_property(circle, "modulate", Color(1, 1, 1, 1.0), 0.9)

func _quote_card(w: float, h: float, en_size: int, zh_size: int) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := UI.pad_box(Color(0.12, 0.14, 0.22, 0.72), 24, Color(1, 1, 1, 0.10), 1, 20, 24)
	card.add_theme_stylebox_override("panel", sb)
	card.position = Vector2.ZERO
	card.size = Vector2(w, h)
	card.custom_minimum_size = Vector2(w, h)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	var en := UI.rich(en_size, "display", UI.CREAM)
	en.text = UI.sentence_bbcode(level.ls, level.chunks, true)
	en.add_theme_constant_override("line_separation", 4)
	col.add_child(en)
	var zh := UI.text(level.zh, zh_size, UI.MUTED, "zh")
	zh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zh.add_theme_constant_override("line_spacing", 6)
	col.add_child(zh)
	var focus := HFlowContainer.new()
	focus.add_theme_constant_override("h_separation", 8)
	focus.add_theme_constant_override("v_separation", 6)
	col.add_child(focus)
	var f1 := UI.tag_pill("语法焦点：" + _focus_text(), UI.BLUE, Color(0.38, 0.79, 0.96, 0.14), 10, 8, 4)
	f1.reset_size()
	focus.add_child(f1)
	var f2 := UI.tag_pill("主干：" + level.backbone, UI.LEMON, Color(1, 0.82, 0.4, 0.10), 10, 8, 4)
	f2.reset_size()
	focus.add_child(f2)
	var cnt := UI.tag_pill("%d 个词块" % level.chunks.size(), UI.MUTED, Color(1, 1, 1, 0.06), 10, 8, 4)
	cnt.reset_size()
	focus.add_child(cnt)
	return card

func _focus_text() -> String:
	var seen := []
	for c in level.chunks:
		if c.attach < 0:
			continue
		var r: String = c.role
		if not seen.has(r):
			seen.append(r)
	return " ".join(seen)

func _tip_card(w: float) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := UI.pad_box(Color(0.435, 0.890, 0.714, 0.07), 18, Color(0.435, 0.890, 0.714, 0.34), 1, 0, 18)
	card.add_theme_stylebox_override("panel", sb)
	card.position = Vector2.ZERO
	card.size = Vector2(w, 96)
	card.custom_minimum_size = Vector2(w, 96)
	var t := UI.text("先看英文，再看中文，最后按顺序读一遍词块。\n游戏里只吃「下一个正确词块」，吃错会弹开；练习模式不扣命。", 12, UI.MINT, "zh")
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_constant_override("line_spacing", 5)
	card.add_child(t)
	return card

func _backbone_card(w: float, h: float) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := UI.pad_box(Color(1, 0.82, 0.4, 0.07), 18, Color(1, 0.82, 0.4, 0.24), 1, 0, 16)
	card.add_theme_stylebox_override("panel", sb)
	card.position = Vector2.ZERO
	card.size = Vector2(w, h)
	card.custom_minimum_size = Vector2(w, h)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	col.add_child(UI.text("句子骨架 · BACKBONE", 9, UI.LEMON, "body", 2))
	col.add_child(UI.text(level.backbone, 16, UI.TEXT, "display"))
	var rel := UI.text(_relations_text(), 10, UI.MUTED, "zh")
	rel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(rel)
	return card

func _relations_text() -> String:
	var lines: Array[String] = []
	for i in level.chunks.size():
		var c: Dictionary = level.chunks[i]
		if c.attach >= 0 and c.attach < level.chunks.size():
			lines.append("%s → %s" % [c.en, level.chunks[c.attach].en])
		if lines.size() >= 2:
			break
	return "\n".join(lines)

func _row_height(idx: int, narrow_row: bool) -> float:
	var base := 54.0 if narrow_row else 61.0
	if narrow_row and str(level.chunks[idx].en).length() >= 18:
		return 68.0
	return base

func _chunk_row(idx: int, w: float, h: float, narrow_row: bool) -> PanelContainer:
	var c: Dictionary = level.chunks[idx]
	var row := PanelContainer.new()
	var sb := UI.pad_box(Color(1, 1, 1, 0.045), 14, Color(1, 1, 1, 0), 0, 0, 12)
	row.add_theme_stylebox_override("panel", sb)
	row.custom_minimum_size = Vector2(w, h)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10 if narrow_row else 12)
	row.add_child(box)
	var num := UI.text("%02d" % (idx + 1), 9, UI.MUTED, "display")
	num.custom_minimum_size = Vector2(18, 0)
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(num)
	box.add_child(UI.chip(c.role, 9, 20))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(col)
	var long_row: bool = narrow_row and str(c.en).length() >= 18
	var en := UI.text(c.en, 11 if long_row else (12 if narrow_row else 16), UI.TEXT, "display")
	en.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	en.clip_text = true
	if long_row:
		en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		en.max_lines_visible = 2
		en.clip_text = false
		en.add_theme_constant_override("line_spacing", 0)
	col.add_child(en)
	var zh := UI.text(c.zh, 9 if narrow_row else 11, UI.MUTED, "zh")
	zh.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	zh.clip_text = true
	col.add_child(zh)
	var tag := UI.text("修饰 %02d" % (c.attach + 1) if c.attach >= 0 else UI.role_key(c.role), 9, Color(1, 1, 1, 0.42), "body", 1)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(tag)
	chunk_refs.append({"idx": idx, "row": row, "en": en, "zh": zh})
	return row

func _order_strip(w: float, h: float) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(w, h)
	holder.size = Vector2(w, h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := UI.text("词块顺序 · EAT IN ORDER", 9, UI.MUTED, "body", 2)
	label.position = Vector2(0, 0)
	holder.add_child(label)
	var n: int = level.chunks.size()
	var y := 34.0
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.10)
	line.position = Vector2(14, y + 12)
	line.size = Vector2(w - 28, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(line)
	for i in n:
		var x := 0.0 if n <= 1 else (w - 26.0) * float(i) / float(n - 1)
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", UI.box(UI.LEMON if i == 0 else Color("#2a3050"), 13, Color(1, 1, 1, 0.13), 1, 0))
		dot.position = Vector2(x, y)
		dot.size = Vector2(26, 26)
		holder.add_child(dot)
		var num := UI.text("%02d" % (i + 1), 8, UI.INK if i == 0 else UI.MUTED, "display")
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.size = Vector2(26, 26)
		dot.add_child(num)
	return holder

# ------------------------------------------------------------------ wide
func _build_wide() -> void:
	_topbar(true)
	var pad_x := 84.0
	var top := 124.0
	var w := vw - pad_x * 2.0
	var content_h := vh - top - 22.0
	var content := Control.new()
	content.position = Vector2(pad_x, top)
	content.size = Vector2(w, content_h)
	add_child(content)

	content.add_child(UI.text("准备 · 记顺序", 34, UI.TEXT, "display"))
	var sub := UI.text("PREPARE · READ THE CHUNKS", 11, UI.MUTED, "body", 3)
	sub.position = Vector2(1, 46)
	content.add_child(sub)
	var cd_label := UI.text("开局倒数 3 秒", 11, UI.MUTED, "zh")
	cd_label.position = Vector2(w - 210, 26)
	cd_label.size = Vector2(110, 20)
	cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	content.add_child(cd_label)
	_countdown_badge_child(content, Vector2(w - 54, 10), 54)

	var left_w := 500.0
	var gap := 28.0
	var right_w := w - left_w - gap
	var grid_y := 92.0
	var grid_h := content_h - grid_y - 82.0

	var quote := _quote_card(left_w, 300, 23, 15)
	quote.position = Vector2(0, grid_y)
	content.add_child(quote)

	var tip := _tip_card(left_w)
	tip.position = Vector2(0, grid_y + 316)
	content.add_child(tip)

	var back := _backbone_card(left_w, 120)
	back.position = Vector2(0, grid_y + 428)
	content.add_child(back)

	var rows := VBoxContainer.new()
	rows.position = Vector2(left_w + gap, grid_y)
	rows.size = Vector2(right_w, 424)
	rows.add_theme_constant_override("separation", 7)
	content.add_child(rows)
	chunk_rows.clear()
	for i in level.chunks.size():
		var row := _chunk_row(i, right_w - 6, 61, false)
		rows.add_child(row)
		chunk_rows.append(row)

	var strip := _order_strip(right_w, 64)
	strip.position = Vector2(left_w + gap, grid_y + 448)
	content.add_child(strip)

	var bottom_y := content_h - 58.0
	var primary := UI.primary_button("我记住了，开始   →", 300, 54, 18)
	primary.position = Vector2((w - 300 - 12 - 170) * 0.5, bottom_y)
	primary.pressed.connect(func(): begin_requested.emit())
	content.add_child(primary)
	primary_btn = primary
	var zhbtn := UI.ghost_button("先看中文句意", 170, 54, 14)
	zhbtn.position = primary.position + Vector2(312, 0)
	zhbtn.pressed.connect(_show_zh)
	content.add_child(zhbtn)

func _countdown_badge_child(parent: Control, pos: Vector2, size: float) -> void:
	var circle := Panel.new()
	circle.add_theme_stylebox_override("panel", UI.box(UI.LEMON, int(size * 0.5), Color(0, 0, 0, 0), 0, 0))
	circle.position = pos
	circle.size = Vector2(size, size)
	parent.add_child(circle)
	var num := UI.text("3", int(size * 0.44), UI.INK, "display")
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.size = Vector2(size, size)
	circle.add_child(num)

# ------------------------------------------------------------------ narrow
func _build_narrow() -> void:
	_topbar(false)
	var pad_x := 18.0
	var top := 76.0
	var content := Control.new()
	content.position = Vector2(pad_x, top)
	content.size = Vector2(vw - pad_x * 2.0, vh - top)
	add_child(content)
	var w := content.size.x

	content.add_child(UI.text("准备 · 记顺序", 23, UI.TEXT, "display"))
	var sub := UI.text("PREPARE · READ THE CHUNKS", 8, UI.MUTED, "body", 2)
	sub.position = Vector2(1, 30)
	content.add_child(sub)
	_countdown_badge_child(content, Vector2(w - 36, 2), 36)
	var cd_label := UI.text("开局倒数 3 秒", 8, UI.MUTED, "zh")
	cd_label.position = Vector2(w - 170, 10)
	cd_label.size = Vector2(126, 16)
	cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	content.add_child(cd_label)

	var scroll_y := 56.0
	var bottom_h := 70.0
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, scroll_y)
	scroll.size = Vector2(w, content.size.y - scroll_y - bottom_h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	content.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 9)
	col.custom_minimum_size = Vector2(w - 10, 0)
	scroll.add_child(col)

	var quote := _quote_card(w - 12, 236, 15, 11)
	col.add_child(quote)
	chunk_rows.clear()
	for i in level.chunks.size():
		var row := _chunk_row(i, w - 12, _row_height(i, true), true)
		col.add_child(row)
		chunk_rows.append(row)
	var tip := _tip_card(w - 12)
	tip.custom_minimum_size = Vector2(w - 12, 78)
	col.add_child(tip)
	var back := _backbone_card(w - 12, 96)
	col.add_child(back)
	col.add_child(_order_strip(w - 12, 60))
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 72)
	col.add_child(tail)

	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.078, 0.090, 0.140, 0.96)
	bar_bg.position = Vector2(-pad_x, content.size.y - bottom_h)
	bar_bg.size = Vector2(vw, bottom_h)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(bar_bg)
	var bar_line := ColorRect.new()
	bar_line.color = Color(1, 1, 1, 0.06)
	bar_line.position = Vector2(-pad_x, content.size.y - bottom_h)
	bar_line.size = Vector2(vw, 1)
	bar_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(bar_line)

	var bar := HBoxContainer.new()
	bar.position = Vector2(0, content.size.y - bottom_h + 10)
	bar.size = Vector2(w, 52)
	bar.add_theme_constant_override("separation", 10)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(bar)
	var primary := UI.primary_button("记住了，开始 →", 230, 50, 15)
	primary.pressed.connect(func(): begin_requested.emit())
	bar.add_child(primary)
	primary_btn = primary
	var zhbtn := UI.ghost_button("看中文", 110, 50, 12)
	zhbtn.pressed.connect(_show_zh)
	bar.add_child(zhbtn)

# ------------------------------------------------------------------ zh modal
func _show_zh() -> void:
	if zh_layer and is_instance_valid(zh_layer):
		zh_layer.queue_free()
	zh_layer = Control.new()
	zh_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(zh_layer)
	UI.dim(zh_layer, 0.62)
	var pw := minf(520.0, vw - 28.0)
	var ph := minf(600.0, vh - 60.0)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 22, Color(1, 1, 1, 0.12), 1, 28))
	panel.position = Vector2((vw - pw) * 0.5, (vh - ph) * 0.5)
	panel.size = Vector2(pw, ph)
	zh_layer.add_child(panel)
	var col := VBoxContainer.new()
	col.position = Vector2(24, 22)
	col.size = Vector2(pw - 48, ph - 44)
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	col.add_child(UI.text("中文句意 · 词块对照", 18, UI.CREAM, "zh_bold"))
	var body := UI.text(level.zh, 15, UI.TEXT, "zh")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_constant_override("line_spacing", 6)
	col.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.custom_minimum_size = Vector2(pw - 70, 0)
	scroll.add_child(list)
	for i in level.chunks.size():
		var c: Dictionary = level.chunks[i]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UI.pad_box(Color(1, 1, 1, 0.04), 10, Color(1, 1, 1, 0), 0, 0, 9))
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		row.add_child(hbox)
		hbox.add_child(UI.chip(c.role, 8, 18))
		var txt := UI.text("%s  ·  %s" % [c.zh, c.en], 11, UI.TEXT, "zh")
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(txt)
		list.add_child(row)
	var close := UI.primary_button("知道了", 130, 44, 13)
	close.pressed.connect(func(): zh_layer.queue_free())
	col.add_child(close)
