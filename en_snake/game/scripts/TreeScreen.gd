extends Control
class_name TreeScreen

signal next_requested
signal retry_requested
signal menu_requested
signal drill_requested

var main: Node
var result: Dictionary = {}
var level: Dictionary = {}
var chunks: Array = []
var vw := 1440.0
var vh := 900.0
var narrow := false
var node_rects: Array = []
var card_refs: Array = []
var tree_size := Vector2.ZERO
var drill_btn: Button
var selected_chunk := -1
var node_cards: Array = []
var node_buttons: Array = []
var strip_rich: RichTextLabel
var tree_scroll: ScrollContainer

func _wrong_count() -> int:
	var ids = result.get("wrong_chunks", [])
	return ids.size() if ids is Array else 0

func _can_drill() -> bool:
	return _wrong_count() > 0 and str(result.get("mode", "practice")) != "drill"

class TreeLines extends Control:
	var edges: Array = []

	func _draw() -> void:
		for e in edges:
			var a: Vector2 = e["from"]
			var b: Vector2 = e["to"]
			var c := Vector2(b.x, a.y + 18.0)
			_dash(a, c)
			_dash(c, b)

	func _dash(a: Vector2, b: Vector2) -> void:
		var d := b - a
		var length := d.length()
		if length < 1.0:
			return
		var dir := d / length
		var t := 0.0
		while t < length:
			var t2 := minf(t + 4.0, length)
			draw_line(a + dir * t, a + dir * t2, Color(1, 1, 1, 0.22), 1.4, true)
			t += 8.0

func setup(main_ref: Node, res: Dictionary, lv: Dictionary, viewport_size: Vector2) -> void:
	main = main_ref
	result = res
	level = lv
	chunks = lv.chunks
	vw = viewport_size.x
	vh = viewport_size.y
	narrow = vw < 980.0 or vw < vh
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _stars() -> int:
	return int(result.get("stars", 3))

func _build() -> void:
	card_refs.clear()
	node_cards.clear()
	node_buttons.clear()
	selected_chunk = -1
	node_cards.resize(chunks.size())
	node_buttons.resize(chunks.size())
	if narrow:
		_build_narrow()
	else:
		_build_wide()

func _topbar(wide: bool) -> void:
	var h := 92.0 if wide else 64.0
	var pad := 56.0 if wide else 16.0
	var brand := UI.brand(wide)
	brand.position = Vector2(pad, (h - (58.0 if wide else 38.0)) * 0.5)
	add_child(brand)
	brand.reset_size()
	var rw := 240.0 if wide else 40.0
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.alignment = BoxContainer.ALIGNMENT_END
	right.position = Vector2(vw - pad - rw, (h - 44.0) * 0.5)
	right.size = Vector2(rw, 44)
	if wide:
		var back := UI.ghost_button("← 返回语句", 128, 44, 13)
		back.pressed.connect(func(): menu_requested.emit())
		right.add_child(back)
		var fs := UI.icon_button("⛶", 44, 15)
		fs.pressed.connect(UI.toggle_fullscreen)
		right.add_child(fs)
	else:
		var back := UI.icon_button("←", 36, 16)
		back.pressed.connect(func(): menu_requested.emit())
		right.add_child(back)
	add_child(right)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.05)
	line.position = Vector2(0, h)
	line.size = Vector2(vw, 1)
	add_child(line)

# ------------------------------------------------------------------ wide
func _build_wide() -> void:
	_topbar(true)
	var margin := 56.0
	var content := Control.new()
	content.position = Vector2(margin, 112)
	content.size = Vector2(vw - margin * 2.0, vh - 112 - 20)
	add_child(content)
	var w := content.size.x

	content.add_child(UI.text("结构 · 语法树", 34, UI.TEXT, "display"))
	var sub := UI.text("STRUCTURE · SYNTAX TREE", 11, UI.MUTED, "body", 3)
	sub.position = Vector2(1, 46)
	content.add_child(sub)

	var has_drill := _can_drill()
	var meta_text := "本句 %d 个词块" % chunks.size()
	var hint_count := int(result.get("hints", 0))
	if hint_count > 0:
		meta_text = "%d 块 · 提示 %d 次" % [chunks.size(), hint_count]
	elif str(result.get("hint_mode", "")) == "guided":
		meta_text = "%d 块 · 引导上限 2★" % chunks.size()
	elif str(result.get("hint_mode", "")) == "blind":
		meta_text = "%d 块 · 闭卷模式" % chunks.size()
	var meta := UI.text(meta_text, 10, UI.MUTED, "zh")
	meta.position = Vector2(w - (710.0 if has_drill else 560.0), 16)
	meta.size = Vector2(140, 20)
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	content.add_child(meta)
	var stars := UI.stars_row(_stars(), 17)
	stars.position = Vector2(w - (566.0 if has_drill else 430.0), 10)
	content.add_child(stars)
	if has_drill:
		drill_btn = UI.ghost_button("重练错块 · %d" % _wrong_count(), 168, 46, 13)
		drill_btn.position = Vector2(w - 486, 2)
		drill_btn.pressed.connect(func(): drill_requested.emit())
		content.add_child(drill_btn)
	var again := UI.ghost_button("再玩一次", 112, 46, 13)
	again.position = Vector2(w - 306, 2)
	again.pressed.connect(func(): retry_requested.emit())
	content.add_child(again)
	var next := UI.primary_button("下一句   →" if int(result.get("level_index", 0)) + 1 < int(result.get("total", 10)) else "回到菜单   →", 178, 46, 14)
	next.position = Vector2(w - 178, 2)
	next.pressed.connect(func(): next_requested.emit())
	content.add_child(next)

	var tree_h := 460.0
	var tree_y := 86.0
	var tree := Control.new()
	tree.position = Vector2(0, tree_y)
	tree.size = Vector2(w, tree_h)
	tree.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(tree)
	_build_tree_wide(tree, Vector2(w, tree_h))

	var strip_y := tree_y + tree_h + 8.0
	var strip := Panel.new()
	strip.add_theme_stylebox_override("panel", UI.box(Color(0.12, 0.14, 0.22, 0.55), 20, Color(1, 1, 1, 0.08), 1, 0))
	strip.position = Vector2(0, strip_y)
	strip.size = Vector2(w, 96)
	content.add_child(strip)
	var sl := UI.text("整句回填 · FULL SENTENCE", 9, UI.MUTED, "body", 2)
	sl.position = Vector2(22, 14)
	strip.add_child(sl)
	var full := UI.rich(15, "display", UI.TEXT)
	full.position = Vector2(22, 34)
	full.size = Vector2(w - 340, 50)
	full.text = _strip_text()
	strip_rich = full
	strip.add_child(full)
	var zhl := UI.text(level.zh, 10, UI.MUTED, "zh")
	zhl.position = Vector2(22, 68)
	strip.add_child(zhl)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 5)
	legend.position = Vector2(w - 300, 14)
	strip.add_child(legend)
	var seen := []
	for c in chunks:
		if not seen.has(c.role):
			seen.append(c.role)
			legend.add_child(UI.chip(c.role, 9, 20))

	var sum_y := strip_y + 108.0
	_build_summary(content, Vector2(0, sum_y), Vector2(w, content.size.y - sum_y - 4))

func _depth_of(idx: int) -> int:
	var best := 1
	for j in chunks.size():
		if int(chunks[j].attach) == idx:
			best = maxi(best, 1 + _depth_of(j))
	return best

func _build_tree_wide(tree: Control, sz: Vector2) -> void:
	tree_size = sz
	node_rects.clear()
	var lines := TreeLines.new()
	lines.position = Vector2.ZERO
	lines.size = sz
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree.add_child(lines)

	var root_w := 240.0
	var root_h := 80.0
	var node_h := 92.0
	var first_y := 112.0
	var row_step := 116.0
	var roots: Array = []
	for i in chunks.size():
		if int(chunks[i].attach) < 0:
			roots.append(i)
	var children: Array = []
	for i in chunks.size():
		var parent := int(chunks[i].attach)
		if parent >= 0:
			children.append({"parent": parent, "child": i})

	# 按实际层数把整棵树垂直居中，避免底部空带
	var depth := 1
	for i in chunks.size():
		depth = maxi(depth, _depth_of(i))
	var content_bottom := root_h
	if depth >= 1:
		content_bottom = first_y + float(depth - 1) * row_step + node_h
	var offset := maxf(0.0, (sz.y - content_bottom) * 0.5)

	var root_card := _make_node("ROOT", "Sentence", _formula(), "", Vector2.ZERO, true)
	root_card.size = Vector2(root_w, root_h)

	# subtree widths
	var widths := {}
	for i in range(chunks.size() - 1, -1, -1):
		var mine := _node_width(i)
		var kids: Array = []
		for e in children:
			if e.parent == i:
				kids.append(e.child)
		if kids.is_empty():
			widths[i] = mine
		else:
			var total := 0.0
			for k in kids:
				total += float(widths.get(k, _node_width(k)))
			total += 26.0 * (kids.size() - 1)
			widths[i] = maxf(mine, total)

	var root_row_w := 0.0
	for r in roots:
		root_row_w += float(widths[r])
	if roots.size() > 1:
		root_row_w += 34.0 * (roots.size() - 1)
	var root_x := (sz.x - root_w) * 0.5
	root_card.position = Vector2(root_x, offset)
	tree.add_child(root_card)
	node_rects.append(Rect2(root_card.position, root_card.size))

	var start_x := (sz.x - root_row_w) * 0.5
	var root_center := Vector2(root_x + root_w * 0.5, offset + root_h)
	var cursor := start_x
	var first_row_y := offset + first_y
	for r in roots:
		var sw: float = widths[r]
		var cx := cursor + sw * 0.5
		_place_node(tree, lines, r, cx, first_row_y, widths, children, row_step, root_center)
		cursor += sw + 34.0

func _place_node(tree: Control, lines: TreeLines, idx: int, center_x: float, y: float, widths: Dictionary, edges: Array, step: float, parent_center: Vector2) -> void:
	var nw := _node_width(idx)
	var card := _make_node(UI.role_key(chunks[idx].role), chunks[idx].en, chunks[idx].zh, chunks[idx].role, Vector2(center_x - nw * 0.5, y), false, _attach_note(idx), idx)
	card.size = Vector2(nw, 92)
	tree.add_child(card)
	node_rects.append(Rect2(card.position, card.size))
	lines.edges.append({"from": parent_center, "to": Vector2(center_x, y)})

	var kids: Array = []
	for e in edges:
		if int(e.parent) == idx:
			kids.append(int(e.child))
	if kids.is_empty():
		return
	var total := 0.0
	for k in kids:
		total += float(widths.get(k, _node_width(k)))
	total += 26.0 * (kids.size() - 1)
	var cur := center_x - total * 0.5
	var child_y := y + step
	for k in kids:
		var kw: float = widths.get(k, _node_width(k))
		var kx := cur + kw * 0.5
		_place_node(tree, lines, k, kx, child_y, widths, edges, step, Vector2(center_x, y + 92.0))
		cur += kw + 26.0

func _node_width(i: int) -> float:
	var en: String = chunks[i].en
	var est := UI.display_font().get_string_size(en, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	return clampf(est + 36.0, 200.0, 340.0)

func _formula() -> String:
	var parts: Array[String] = []
	var mapping := {"主": "S", "谓": "V", "宾": "O", "定": "Mod", "状": "A", "从句": "Clause"}
	for c in chunks:
		if int(c.attach) < 0:
			var s: String = mapping.get(c.role, "X")
			if not parts.has(s):
				parts.append(s)
	return " + ".join(parts)

func _attach_note(i: int) -> String:
	var a := int(chunks[i].attach)
	if a >= 0 and a < chunks.size():
		return "修饰 %02d" % (a + 1)
	return "主干"

func _make_node(key: String, en: String, zh: String, role: String, pos: Vector2, is_root: bool, note := "", chunk_idx := -1) -> Panel:
	var card := Panel.new()
	_style_card(card, role, is_root, false)
	card.position = pos
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var en_label: Label
	var zh_label: Label
	if is_root:
		var k := UI.text("ROOT", 9, UI.LEMON, "body", 2)
		k.position = Vector2(14, 10)
		card.add_child(k)
		en_label = UI.text(en, 17, UI.TEXT, "display")
		en_label.position = Vector2(14, 24)
		card.add_child(en_label)
		zh_label = UI.text(zh, 9, UI.MUTED, "zh")
		zh_label.position = Vector2(14, 52)
		card.add_child(zh_label)
	else:
		var chip := UI.chip(role, 8, 18)
		chip.position = Vector2(11, 9)
		card.add_child(chip)
		chip.reset_size()
		var k := UI.text(key, 8, UI.MUTED, "body", 1)
		k.position = Vector2(11 + chip.size.x + 7, 11)
		card.add_child(k)
		en_label = UI.text(en, 15, UI.TEXT, "display")
		en_label.anchor_right = 1.0
		en_label.offset_left = 12
		en_label.offset_right = -12
		en_label.offset_top = 32
		en_label.offset_bottom = 70
		en_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		en_label.max_lines_visible = 2
		en_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		en_label.clip_text = true
		card.add_child(en_label)
		zh_label = UI.text(zh, 10, UI.MUTED, "zh")
		zh_label.anchor_right = 1.0
		zh_label.offset_left = 12
		zh_label.offset_right = -12
		zh_label.offset_top = 70
		zh_label.offset_bottom = 86
		zh_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		zh_label.clip_text = true
		card.add_child(zh_label)
		if note != "":
			var nl := UI.text(note, 8, UI.MUTED, "zh")
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			nl.anchor_right = 1.0
			nl.offset_left = -110
			nl.offset_right = -12
			nl.offset_top = 9
			nl.offset_bottom = 23
			card.add_child(nl)
	if not is_root and chunk_idx >= 0 and chunk_idx < chunks.size():
		var hit := Button.new()
		hit.flat = true
		hit.text = ""
		hit.focus_mode = Control.FOCUS_ALL
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus"]:
			hit.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hit.pressed.connect(func():
			UI.click_sfx()
			_select_chunk(chunk_idx))
		hit.focus_entered.connect(func(): _select_chunk(chunk_idx))
		card.add_child(hit)
		node_cards[chunk_idx] = card
		node_buttons[chunk_idx] = hit
	card_refs.append({"card": card, "en": en_label, "zh": zh_label, "idx": chunk_idx, "is_root": is_root})
	return card

func _style_card(card: Panel, role: String, is_root: bool, selected: bool) -> void:
	var bg := Color(0.14, 0.16, 0.25, 0.92)
	var border := Color(1, 1, 1, 0.14)
	var bw := 1
	if is_root:
		bg = Color("#4a3a14")
		border = Color(1, 0.82, 0.4, 0.50)
	else:
		var rc := UI.role_color(role)
		if selected:
			bg = Color(bg.lerp(rc, 0.18), 0.96)
			border = rc
			bw = 2
	var sb := UI.box(bg, 16, border, bw, 24 if selected else 14)
	if is_root:
		sb.border_width_top = 2
		sb.shadow_color = Color(1, 0.82, 0.4, 0.12)
	elif selected:
		sb.shadow_color = Color(UI.role_color(role), 0.30)
		sb.shadow_size = 22
	card.add_theme_stylebox_override("panel", sb)

func _strip_text() -> String:
	return UI.sentence_bbcode(level.ls, chunks, true, selected_chunk)

func _select_chunk(idx: int, focus := false) -> void:
	if idx < 0 or idx >= chunks.size():
		return
	selected_chunk = idx
	for i in node_cards.size():
		var card: Panel = node_cards[i]
		if card != null and is_instance_valid(card) and i < chunks.size():
			_style_card(card, str(chunks[i].role), false, i == idx)
	if strip_rich != null and is_instance_valid(strip_rich):
		strip_rich.text = _strip_text()
	if narrow and tree_scroll != null and is_instance_valid(tree_scroll):
		var target: Control = node_cards[idx]
		if target != null and is_instance_valid(target):
			tree_scroll.ensure_control_visible(target)
	if focus and idx < node_buttons.size() and node_buttons[idx] != null and is_instance_valid(node_buttons[idx]):
		node_buttons[idx].grab_focus()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var n := chunks.size()
	if n <= 0:
		return
	var k: int = event.keycode
	if k == KEY_RIGHT or k == KEY_DOWN:
		_select_chunk(maxi(selected_chunk + 1, 0), true)
		get_viewport().set_input_as_handled()
	elif k == KEY_LEFT or k == KEY_UP:
		_select_chunk(maxi(selected_chunk - 1, 0), true)
		get_viewport().set_input_as_handled()
	elif k == KEY_HOME:
		_select_chunk(0, true)
		get_viewport().set_input_as_handled()
	elif k == KEY_END:
		_select_chunk(n - 1, true)
		get_viewport().set_input_as_handled()

func _build_summary(parent: Control, pos: Vector2, sz: Vector2) -> void:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 20, Color(1, 1, 1, 0.10), 1, 20))
	panel.position = pos
	panel.size = sz
	parent.add_child(panel)
	var pad := 24.0
	var col_w := (sz.x - pad * 2 - 52) / 3.0
	for i in 3:
		var x := pad + i * (col_w + 26)
		if i > 0:
			var div := ColorRect.new()
			div.color = Color(1, 1, 1, 0.08)
			div.position = Vector2(pad + i * (col_w + 26) - 26, 18)
			div.size = Vector2(1, sz.y - 36)
			panel.add_child(div)
		var captions := ["主干 · BACKBONE", "修饰关系 · ATTACH", "本句评价 · RATING"]
		var label_text: String = captions[i]
		var lb := UI.text(label_text, 9, UI.MUTED, "body", 2)
		lb.position = Vector2(x, 16)
		panel.add_child(lb)
		if i == 0:
			var t := UI.text(level.backbone, 16, UI.LEMON, "display")
			t.position = Vector2(x, 38)
			t.size = Vector2(col_w, 24)
			panel.add_child(t)
		elif i == 1:
			var t := UI.text(_relations_text(), 11, UI.TEXT, "body")
			t.position = Vector2(x, 38)
			t.size = Vector2(col_w, 60)
			t.add_theme_constant_override("line_spacing", 6)
			panel.add_child(t)
		else:
			var stars := UI.stars_row(_stars(), 24)
			stars.position = Vector2(x, 32)
			panel.add_child(stars)
			var t := UI.text("%d 星 · 吃错 %d 次 · %s" % [_stars(), int(result.get("mistakes", 0)), UI.mmss(float(result.get("time", 0.0)))], 10, UI.MUTED, "zh")
			t.position = Vector2(x, 70)
			panel.add_child(t)

func _relations_text() -> String:
	var lines: Array[String] = []
	for i in chunks.size():
		var c: Dictionary = chunks[i]
		if int(c.attach) >= 0:
			lines.append("%s → %s" % [c.en, chunks[int(c.attach)].en])
	return "\n".join(lines)

# ------------------------------------------------------------------ narrow
func _build_narrow() -> void:
	_topbar(false)
	var pad := 18.0
	var top := 74.0
	var content := Control.new()
	content.position = Vector2(pad, top)
	content.size = Vector2(vw - pad * 2.0, vh - top)
	add_child(content)
	var w := content.size.x

	content.add_child(UI.text("结构 · 语法树", 23, UI.TEXT, "display"))
	var sub := UI.text("STRUCTURE · SYNTAX TREE", 8, UI.MUTED, "body", 2)
	sub.position = Vector2(1, 30)
	content.add_child(sub)
	var stars := UI.stars_row(_stars(), 14)
	stars.position = Vector2(w - 58, 2)
	content.add_child(stars)

	var again := UI.ghost_button("再玩一次", 100, 34, 10)
	again.position = Vector2(0, 44)
	again.pressed.connect(func(): retry_requested.emit())
	content.add_child(again)
	var next := UI.primary_button("下一句 →", 120, 34, 10)
	next.position = Vector2(w - 120, 44)
	next.pressed.connect(func(): next_requested.emit())
	content.add_child(next)
	if _can_drill():
		drill_btn = UI.ghost_button("重练错块 · %d" % _wrong_count(), 118, 34, 9)
		drill_btn.position = Vector2(108, 44)
		drill_btn.pressed.connect(func(): drill_requested.emit())
		content.add_child(drill_btn)
	else:
		var meta := UI.text("%d 个词块 · 吃错 %d 次" % [chunks.size(), int(result.get("mistakes", 0))], 9, UI.MUTED, "zh")
		meta.position = Vector2(112, 54)
		content.add_child(meta)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 88)
	scroll.size = Vector2(w, content.size.y - 88)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	content.add_child(scroll)
	UI.style_scroll(scroll)
	tree_scroll = scroll
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.custom_minimum_size = Vector2(w - 9, 0)
	scroll.add_child(col)

	node_rects.clear()
	# 手机：主干与评价提到顶部，避免必须滚到底才能看到
	col.add_child(_mobile_summary(w - 9))

	var root := _make_node("ROOT", "Sentence", _formula(), "", Vector2.ZERO, true)
	root.custom_minimum_size = Vector2(w - 9, 78)
	col.add_child(root)
	node_rects.append(Rect2(Vector2.ZERO, root.custom_minimum_size))

	var roots: Array = []
	for i in chunks.size():
		if int(chunks[i].attach) < 0:
			roots.append(i)
	var placed := {}
	for r in roots:
		_place_mobile(col, r, 0, placed)
	for i in chunks.size():
		if not placed.has(i):
			_place_mobile(col, i, 0, placed)

	var strip := Panel.new()
	strip.custom_minimum_size = Vector2(w - 9, 100)
	strip.add_theme_stylebox_override("panel", UI.box(Color(0.12, 0.14, 0.22, 0.55), 16, Color(1, 1, 1, 0.08), 1, 0))
	col.add_child(strip)
	var sl := UI.text("整句回填 · FULL SENTENCE", 8, UI.MUTED, "body", 2)
	sl.position = Vector2(14, 10)
	strip.add_child(sl)
	var full := UI.rich(11, "display", UI.TEXT)
	full.position = Vector2(14, 26)
	full.size = Vector2(w - 40, 52)
	full.text = _strip_text()
	strip_rich = full
	strip.add_child(full)
	var zhl := UI.text(level.zh, 8, UI.MUTED, "zh")
	zhl.position = Vector2(14, 78)
	strip.add_child(zhl)

func _mobile_summary(w: float) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(w, 104)
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 16, Color(1, 1, 1, 0.10), 1, 14))
	var cap := UI.text("主干与评价 · SUMMARY", 8, UI.MUTED, "body", 2)
	cap.position = Vector2(14, 10)
	panel.add_child(cap)
	var bb := UI.text(level.backbone, 13, UI.LEMON, "display")
	bb.position = Vector2(14, 26)
	bb.size = Vector2(w - 28, 22)
	bb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bb.clip_text = true
	panel.add_child(bb)
	var stars := UI.stars_row(_stars(), 16)
	stars.position = Vector2(14, 52)
	panel.add_child(stars)
	var rt := UI.text("吃错 %d 次 · %s" % [int(result.get("mistakes", 0)), UI.mmss(float(result.get("time", 0.0)))], 9, UI.MUTED, "zh")
	rt.position = Vector2(86, 54)
	panel.add_child(rt)
	var hint := UI.text("修饰 %d 处 · 下滑查看语法树" % _relation_count(), 8, UI.MUTED, "zh")
	hint.position = Vector2(14, 80)
	panel.add_child(hint)
	return panel

func _relation_count() -> int:
	var n := 0
	for c in chunks:
		if int(c.attach) >= 0:
			n += 1
	return n

func _place_mobile(col: VBoxContainer, idx: int, depth: int, placed: Dictionary) -> void:
	if placed.has(idx):
		return
	placed[idx] = true
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	col.add_child(wrap)
	var indent := Control.new()
	indent.custom_minimum_size = Vector2(14.0 * depth, 0)
	wrap.add_child(indent)
	if depth > 0:
		var conn := ColorRect.new()
		conn.color = Color(1, 1, 1, 0.14)
		conn.position = Vector2(14.0 * depth - 8.0, 4)
		conn.size = Vector2(1, 84)
		conn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indent.add_child(conn)
	var card := _make_node(UI.role_key(chunks[idx].role), chunks[idx].en, chunks[idx].zh, chunks[idx].role, Vector2.ZERO, false, _attach_note(idx), idx)
	card.custom_minimum_size = Vector2(col.custom_minimum_size.x - 14.0 * depth, 92)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_child(card)
	node_rects.append(Rect2(Vector2(14.0 * depth, 0), card.custom_minimum_size))
	for i in chunks.size():
		if int(chunks[i].attach) == idx:
			_place_mobile(col, i, depth + 1, placed)
