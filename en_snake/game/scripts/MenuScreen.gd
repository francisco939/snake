extends Control
class_name MenuScreen

signal start_requested(level_index: int, mode: String)

var main: Node
var data: Array = []
var progress: Dictionary = {}
var vw := 1440.0
var vh := 900.0
var narrow := false
var mode := "practice"
var selected := 0
var cards: Array = []
var mode_buttons: Dictionary = {}
var help_layer: Control
var toast_layer: Control
var settings_layer: Control
var settings_panel: Panel
var settings_buttons: Dictionary = {}
var settings_btn: Button
var onboarding_layer: Control
var onboarding_panel: Panel
var onboarding_btn: Button
var start_btn: Button
var list_scroll: ScrollContainer
var preview_note: Label

class TitleBlock extends Control:
	var narrow := false
	var line1 := "长句组块"
	var line2 := "贪吃蛇"
	var fs := 82

	func _draw() -> void:
		var f := UI.display_font()
		var w2 := f.get_string_size(line2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y2 := fs * 1.22
		draw_set_transform(Vector2(0, y2 + fs * 0.56), deg_to_rad(-1.2), Vector2.ONE)
		var sb := UI.box(Color(0.435, 0.890, 0.714, 0.32), int(fs * 0.12), Color(0, 0, 0, 0), 0, 0)
		draw_style_box(sb, Rect2(-fs * 0.06, 0, w2 + fs * 0.12, fs * 0.36))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

class PreviewGrid extends Control:
	func _draw() -> void:
		var inset := 26.0
		var step := 58.0
		var col := Color(1, 1, 1, 0.055)
		var x := inset
		while x <= size.x - inset:
			draw_line(Vector2(x, inset), Vector2(x, size.y - inset), col, 1.0)
			x += step
		var y := inset
		while y <= size.y - inset:
			draw_line(Vector2(inset, y), Vector2(size.x - inset, y), col, 1.0)
			y += step

func setup(main_ref: Node, all_data: Array, prog: Dictionary, viewport_size: Vector2) -> void:
	main = main_ref
	data = all_data
	progress = prog
	vw = viewport_size.x
	vh = viewport_size.y
	narrow = vw < 980.0 or vw < vh
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _build() -> void:
	for c in get_children():
		c.queue_free()
	if narrow:
		_build_narrow()
	else:
		_build_wide()
	_maybe_onboard()

# ------------------------------------------------------------------ topbar
func _topbar(wide: bool) -> void:
	var h := 92.0 if wide else 64.0
	var pad := 56.0 if wide else 16.0
	var brand := UI.brand(wide)
	brand.position = Vector2(pad, (h - (58.0 if wide else 38.0)) * 0.5)
	add_child(brand)
	brand.reset_size()

	var right_w := 300.0 if wide else 84.0
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 12 if wide else 8)
	right.position = Vector2(vw - pad - right_w, (h - 44.0) * 0.5)
	right.size = Vector2(right_w, 44.0)
	right.alignment = BoxContainer.ALIGNMENT_END
	if wide:
		var help := UI.ghost_button("玩法说明", 112, 44, 13)
		help.pressed.connect(_show_help)
		right.add_child(help)
		settings_btn = UI.ghost_button("设置", 88, 44, 13)
		settings_btn.pressed.connect(_show_settings)
		right.add_child(settings_btn)
		var fs := UI.icon_button("⛶", 44, 15)
		fs.pressed.connect(UI.toggle_fullscreen)
		right.add_child(fs)
	else:
		settings_btn = UI.icon_button("设", 36, 14)
		settings_btn.pressed.connect(_show_settings)
		right.add_child(settings_btn)
		var help := UI.icon_button("?", 36, 16)
		help.pressed.connect(_show_help)
		right.add_child(help)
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
	var content_y := 120.0
	var content_h := vh - content_y - 24.0
	var preview_w := 600.0
	var gap := 32.0
	var left_w := vw - margin * 2.0 - preview_w - gap
	var content := Control.new()
	content.position = Vector2(margin, content_y)
	content.size = Vector2(vw - margin * 2.0, content_h)
	add_child(content)

	var eyebrow := UI.text("LONG-SENTENCE GRAMMAR · 长句语法", 11, UI.MINT, "body", 3)
	eyebrow.position = Vector2(2, 0)
	content.add_child(eyebrow)

	var title := TitleBlock.new()
	title.narrow = false
	title.fs = 82
	title.position = Vector2(0, 26)
	title.size = Vector2(left_w, 200)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(title)
	var t1 := UI.text("长句组块", 82, UI.CREAM, "display")
	t1.position = Vector2(0, 0)
	t1.size = Vector2(left_w, 92)
	title.add_child(t1)
	var t2 := UI.text("贪吃蛇", 82, UI.LEMON, "display")
	t2.position = Vector2(0, 82 * 1.22)
	t2.size = Vector2(left_w, 92)
	title.add_child(t2)

	var lede := UI.text("吃掉正确的词块，按语法顺序拼回一句话。\n一词一节，吃到哪，句子就长到哪。", 16, UI.MUTED, "zh")
	lede.position = Vector2(0, 226)
	lede.size = Vector2(left_w, 52)
	lede.add_theme_constant_override("line_spacing", 5)
	content.add_child(lede)

	_build_mode_row(content, Vector2(0, 290), left_w, false)

	var list_y := 342.0
	var start_y := content_h - 88.0
	_build_list(content, Vector2(0, list_y), left_w, start_y - list_y - 18.0, false)

	start_btn = UI.primary_button("开始游戏   →", 270, 60, 20)
	start_btn.position = Vector2(0, start_y)
	start_btn.pressed.connect(_start_pressed)
	content.add_child(start_btn)

	var hint := UI.text("方向键 / WASD 移动 · 空格暂停 · 每句三星评价", 11, UI.MUTED, "zh")
	hint.position = Vector2(2, start_y + 68)
	content.add_child(hint)

	_build_preview(content, Vector2(content.size.x - preview_w, 8), Vector2(preview_w, minf(706.0, content_h - 16.0)))

func _build_preview(parent: Control, pos: Vector2, sz: Vector2) -> void:
	var board := Panel.new()
	board.add_theme_stylebox_override("panel", UI.box(Color("#1c2136"), 34, Color(1, 1, 1, 0.10), 1, 24))
	board.position = pos
	board.size = sz
	board.clip_contents = true
	parent.add_child(board)

	var grid := PreviewGrid.new()
	grid.position = Vector2.ZERO
	grid.size = sz
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(grid)

	var badge := UI.tag_pill("先看成品 · 一词一节", UI.TEXT, Color(1, 1, 1, 0.08), 11, 13, 7)
	badge.position = Vector2(30, 28)
	board.add_child(badge)
	badge.reset_size()

	preview_note = UI.text("吃块顺序 = 句子顺序\n吃错会弹开，不扣命", 11, UI.MINT, "zh")
	preview_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	preview_note.position = Vector2(sz.x - 250, 28)
	preview_note.size = Vector2(218, 44)
	preview_note.add_theme_constant_override("line_spacing", 4)
	board.add_child(preview_note)

	# snake head + body
	var head := TextureRect.new()
	head.texture = load("res://assets/snake_head.png")
	head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	head.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.position = Vector2(8, 398)
	head.size = Vector2(180, 180)
	head.pivot_offset = Vector2(90, 90)
	head.rotation = deg_to_rad(-7)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(head)

	var cols := [Color("#ff9dbd"), Color("#9cf3d0"), Color("#ffe39a"), Color("#9fe4ff")]
	var x0 := 158.0
	for i in 4:
		var seg := Panel.new()
		var sb := UI.box(cols[i], 15, Color(1, 1, 1, 0.30), 0, 0)
		sb.border_width_top = 4
		seg.add_theme_stylebox_override("panel", sb)
		seg.position = Vector2(x0 + i * 48.0, 472)
		seg.size = Vector2(56, 46)
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board.add_child(seg)

	if data.size() > 0:
		var demo: Dictionary = data[0]
		for item in data:
			if (item.chunks as Array).size() >= 6:
				demo = item
				break
		var chunks: Array = demo.chunks
		_preview_token(board, chunks[3], Vector2(452, 128), true, "lemon")
		_preview_token(board, chunks[5], Vector2(250, 334), false, "mint")
		_preview_token(board, chunks[4], Vector2(440, 508), false, "pink")

func _preview_token(board: Control, chunk: Dictionary, center: Vector2, show_next: bool, cake_name: String) -> void:
	var cake := 108.0
	var img := TextureRect.new()
	img.texture = load("res://assets/cupcake_%s.png" % cake_name)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.position = center - Vector2(cake, cake) * 0.5
	img.size = Vector2(cake, cake)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(img)

	var fs := 12
	var tw := UI.display_font().get_string_size(chunk.en, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := 20.0 + 7.0 + tw + 12.0
	var stick := PanelContainer.new()
	var sb := UI.box(UI.CREAM, 9, Color(0, 0, 0, 0), 0, 10)
	sb.content_margin_left = 4
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	stick.add_theme_stylebox_override("panel", sb)
	stick.position = Vector2(center.x - w * 0.5, center.y + cake * 0.5 - 12)
	stick.size = Vector2(w, 27)
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(stick)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	stick.add_child(row)
	row.add_child(UI.chip(chunk.role, 9, 18))
	var lab := UI.text(chunk.en, fs, UI.INK, "display")
	row.add_child(lab)

	if show_next:
		var tag := UI.tag_pill("NEXT", UI.INK, UI.LEMON, 9, 7, 3)
		tag.position = Vector2(center.x - 22, center.y - cake * 0.5 - 20)
		board.add_child(tag)
		tag.reset_size()
		tag.position = Vector2(center.x - tag.size.x * 0.5, center.y - cake * 0.5 - 20)

# ------------------------------------------------------------------ narrow
func _build_narrow() -> void:
	_topbar(false)
	var margin := 18.0
	var content := Control.new()
	content.position = Vector2(margin, 76)
	content.size = Vector2(vw - margin * 2.0, vh - 76)
	add_child(content)
	var w := content.size.x

	var eyebrow := UI.text("LONG-SENTENCE GRAMMAR · 长句语法", 8, UI.MINT, "body", 2)
	eyebrow.position = Vector2(1, 0)
	content.add_child(eyebrow)

	var title := TitleBlock.new()
	title.narrow = true
	title.fs = 46
	title.position = Vector2(0, 18)
	title.size = Vector2(w, 114)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(title)
	var t1 := UI.text("长句组块", 46, UI.CREAM, "display")
	t1.position = Vector2(0, 0)
	t1.size = Vector2(w, 54)
	title.add_child(t1)
	var t2 := UI.text("贪吃蛇", 46, UI.LEMON, "display")
	t2.position = Vector2(0, 46 * 1.22)
	t2.size = Vector2(w, 54)
	title.add_child(t2)

	var lede := UI.text("吃对词块，按语法顺序拼回一句话。\n一词一节，吃到哪，句子就长到哪。", 12, UI.MUTED, "zh")
	lede.position = Vector2(0, 138)
	lede.size = Vector2(w, 40)
	lede.add_theme_constant_override("line_spacing", 4)
	content.add_child(lede)

	_build_mode_row(content, Vector2(0, 188), w, true)

	var start_y := content.size.y - 72.0
	var list_y := 236.0
	_build_list(content, Vector2(0, list_y), w, start_y - list_y - 22.0, true)

	start_btn = UI.primary_button("开始游戏   →", w, 54, 17)
	start_btn.position = Vector2(0, start_y)
	start_btn.pressed.connect(_start_pressed)
	content.add_child(start_btn)

	var hint := UI.text("滑动棋盘转向 · 暂停按钮随时暂停", 10, UI.MUTED, "zh")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, start_y - 17)
	hint.size = Vector2(w, 14)
	content.add_child(hint)

# ------------------------------------------------------------------ shared parts
func _build_mode_row(parent: Control, pos: Vector2, w: float, is_narrow: bool) -> void:
	var row := HBoxContainer.new()
	row.position = pos
	row.size = Vector2(w, 36 if is_narrow else 44)
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	parent.add_child(row)

	var items := [
		["practice", "练习 · 吃错弹开", "练习 · 弹开"],
		["challenge", "挑战 · 扣命", "挑战 · 扣命"],
		["custom", "自定义句子", "自定义"],
	]
	var bw := 0.0
	if is_narrow:
		bw = (w - 16.0) / 3.0
	else:
		bw = 0.0
	for it in items:
		var label: String = it[2] if is_narrow else it[1]
		var b := Button.new()
		b.text = label
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UI.display_font())
		b.add_theme_font_size_override("font_size", 11 if is_narrow else 13)
		b.custom_minimum_size = Vector2(bw, 34 if is_narrow else 40)
		if bw == 0.0:
			b.custom_minimum_size = Vector2(0, 40)
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(_mode_pressed.bind(it[0]))
		b.pressed.connect(func(): UI.click_sfx())
		row.add_child(b)
		mode_buttons[it[0]] = b
		if it[0] == "custom":
			b.add_theme_stylebox_override("normal", _mode_style(false, is_narrow))
			b.add_theme_stylebox_override("hover", _mode_style(false, is_narrow, true))
			b.add_theme_stylebox_override("pressed", _mode_style(false, is_narrow, true))
			b.add_theme_color_override("font_color", UI.MUTED)
			b.add_theme_color_override("font_hover_color", UI.TEXT)
	_refresh_modes()

func _mode_style(active: bool, is_narrow: bool, hover := false) -> StyleBoxFlat:
	var sb: StyleBoxFlat
	if active:
		sb = UI.box(UI.MINT, 12 if is_narrow else 14, Color(0, 0, 0, 0), 0, 0)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
	else:
		var a := 0.10 if hover else 0.05
		sb = UI.box(Color(1, 1, 1, a), 12 if is_narrow else 14, Color(1, 1, 1, 0.16), 1, 0)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
	return sb

func _refresh_modes() -> void:
	for key in mode_buttons:
		if key == "custom":
			continue
		var b: Button = mode_buttons[key]
		var active: bool = key == mode
		b.add_theme_stylebox_override("normal", _mode_style(active, narrow))
		b.add_theme_stylebox_override("hover", _mode_style(active, narrow, true))
		b.add_theme_stylebox_override("pressed", _mode_style(active, narrow, true))
		b.add_theme_color_override("font_color", UI.INK if active else UI.MUTED)
		b.add_theme_color_override("font_hover_color", UI.INK if active else UI.TEXT)
	if preview_note:
		preview_note.text = "吃块顺序 = 句子顺序\n吃错会弹开，不扣命" if mode == "practice" else "吃块顺序 = 句子顺序\n吃错会扣 1 条命"

func _mode_pressed(key: String) -> void:
	if key == "custom":
		_show_toast("换句子 = 编辑 data/sentences.json，按修饰关系切块")
		return
	mode = key
	_refresh_modes()

func _build_list(parent: Control, pos: Vector2, w: float, h: float, is_narrow: bool) -> void:
	var card_h := 60.0 if is_narrow else 70.0
	var gap := 8.0 if is_narrow else 9.0
	var fit := int(floor((h + gap) / (card_h + gap)))
	if fit > 0:
		h = fit * (card_h + gap) - gap
	var scroll := ScrollContainer.new()
	scroll.position = pos
	scroll.size = Vector2(w, h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent.add_child(scroll)
	UI.style_scroll(scroll)
	list_scroll = scroll
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8 if is_narrow else 9)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.custom_minimum_size = Vector2(w - 12.0, 0)
	scroll.add_child(vbox)

	cards.clear()
	var last_level := -1
	var group_names := {1: "基础 · 4—5 块", 2: "进阶 · 从句", 3: "挑战 · 长难句"}
	for i in data.size():
		var lv := int(data[i].get("level", 2))
		if lv != last_level:
			var head := UI.text("LEVEL %d   %s" % [lv, str(group_names.get(lv, ""))], 9 if is_narrow else 10, UI.MUTED, "zh_bold")
			head.custom_minimum_size = Vector2(0, 18 if is_narrow else 20)
			head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			vbox.add_child(head)
			last_level = lv
		_make_card(vbox, i, w - 12.0, is_narrow)
	refresh_cards()

func _make_card(parent: VBoxContainer, idx: int, w: float, is_narrow: bool) -> void:
	var item: Dictionary = data[idx]
	var card := Panel.new()
	card.custom_minimum_size = Vector2(w, 60 if is_narrow else 70)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(card)
	var overlay := Button.new()
	overlay.flat = true
	overlay.text = ""
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	overlay.pressed.connect(_select.bind(idx))
	overlay.pressed.connect(func(): UI.click_sfx())
	card.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12 if is_narrow else 14)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	row.offset_top = 8
	row.offset_bottom = -8
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	var num := PanelContainer.new()
	var nsb := UI.box(Color(1, 1, 1, 0.08), 12 if is_narrow else 14, Color(0, 0, 0, 0), 0, 0)
	num.add_theme_stylebox_override("panel", nsb)
	num.custom_minimum_size = Vector2(38 if is_narrow else 44, 38 if is_narrow else 44)
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(num)
	var numl := UI.text("%02d" % (idx + 1), 13 if is_narrow else 15, UI.TEXT, "display")
	numl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	numl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.add_child(numl)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3 if is_narrow else 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)

	var en := UI.text(item.ls, 12 if is_narrow else 16, UI.TEXT, "display")
	en.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	en.clip_text = true
	en.custom_minimum_size = Vector2(0, 18 if is_narrow else 22)
	col.add_child(en)

	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 7)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta)
	var lv := int(item.get("level", 2))
	var theme := str(item.get("theme", "综合"))
	var info := UI.text("LV%d · %s · %d 块" % [lv, theme, item.chunks.size()], 9 if is_narrow else 11, UI.MUTED, "zh")
	meta.add_child(info)
	var stars_n: int = int(progress.get(str(idx), {}).get("stars", 0))
	var star_labels: Array = []
	for k in 3:
		var sl := UI.text("★", 10 if is_narrow else 12, UI.LEMON if k < stars_n else Color(1, 1, 1, 0.16), "zh_bold")
		meta.add_child(sl)
		star_labels.append(sl)

	cards.append({"card": card, "num": num, "numl": numl, "en": en, "info": info, "overlay": overlay, "star_labels": star_labels})

func refresh_cards() -> void:
	for i in cards.size():
		var ref: Dictionary = cards[i]
		var card: Panel = ref.card
		var active := i == selected
		var sb: StyleBoxFlat
		if active:
			sb = UI.box(Color("#332b45"), 16, Color(1, 0.48, 0.66, 0.55), 1, 18)
			sb.shadow_color = Color(0.95, 0.31, 0.53, 0.16)
		else:
			sb = UI.box(Color(1, 1, 1, 0.045), 16, Color(1, 1, 1, 0.08), 1, 0)
		card.add_theme_stylebox_override("panel", sb)
		var nsb := UI.box(UI.PINK if active else Color(1, 1, 1, 0.08), 12 if narrow else 14, Color(0, 0, 0, 0), 0, 0)
		ref.num.add_theme_stylebox_override("panel", nsb)
		ref.numl.add_theme_color_override("font_color", UI.INK if active else UI.TEXT)

func _select(idx: int) -> void:
	selected = idx
	refresh_cards()

func _start_pressed() -> void:
	start_requested.emit(selected, mode)

func _show_toast(msg: String) -> void:
	if toast_layer and is_instance_valid(toast_layer):
		toast_layer.queue_free()
	toast_layer = Control.new()
	toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_layer)
	var p := UI.tag_pill(msg, UI.CREAM, Color(0.10, 0.12, 0.20, 0.96), 12, 18, 10)
	p.add_theme_stylebox_override("panel", UI.pad_box(Color(0.10, 0.12, 0.20, 0.96), 10, Color(1, 1, 1, 0.16), 1, 12, 10))
	p.position = Vector2((vw - 480) * 0.5, vh - 96)
	p.size = Vector2(480, 40)
	toast_layer.add_child(p)
	var t := create_tween()
	t.tween_interval(1.8)
	t.tween_property(toast_layer, "modulate:a", 0.0, 0.4)
	t.tween_callback(toast_layer.queue_free)

# ------------------------------------------------------------------ settings
func _show_settings() -> void:
	if settings_layer and is_instance_valid(settings_layer):
		settings_layer.queue_free()
	settings_layer = Control.new()
	settings_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(settings_layer)
	UI.dim(settings_layer, 0.66)
	var pw := minf(560.0, vw - 28.0)
	var ph := minf(420.0, vh - 48.0)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 24, Color(1, 1, 1, 0.12), 1, 30))
	panel.position = Vector2((vw - pw) * 0.5, (vh - ph) * 0.5)
	panel.size = Vector2(pw, ph)
	settings_layer.add_child(panel)
	settings_panel = panel
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.position = Vector2(26, 22)
	col.size = Vector2(pw - 52, ph - 44)
	panel.add_child(col)
	col.add_child(UI.text("设置 · SETTINGS", 22 if not narrow else 18, UI.CREAM, "display", 1))
	col.add_child(UI.text("自动保存 · 下次启动仍然生效", 10, UI.MUTED, "zh"))
	settings_buttons.clear()
	_settings_row(col, "音效音量", "关闭后只保留画面反馈", [["off", "关闭"], ["low", "低"], ["high", "高"]], "volume")
	_settings_row(col, "蛇速", "影响所有模式，越快越考验反应", [["slow", "慢"], ["normal", "标准"], ["fast", "快"]], "speed")
	_settings_row(col, "提示模式", "引导最高 2 星；回忆/闭卷可拿 3 星", [["guided", "引导"], ["recall", "回忆"], ["blind", "闭卷"]], "hint")
	_settings_row(col, "动效", "减少漂浮、抖动与波纹", [["standard", "标准"], ["low", "减少"]], "motion")
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	var close := UI.primary_button("完成", 150, 44, 14)
	close.pressed.connect(_close_settings)
	col.add_child(close)
	_refresh_settings_buttons()

func _settings_row(parent: Control, title: String, hint: String, opts: Array, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.custom_minimum_size = Vector2(112 if narrow else 190, 0)
	row.add_child(info)
	info.add_child(UI.text(title, 12 if narrow else 13, UI.TEXT, "zh_bold"))
	var h := UI.text(hint, 9, UI.MUTED, "zh")
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(h)
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 6)
	seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seg.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(seg)
	for it in opts:
		var b := Button.new()
		b.text = str(it[1])
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UI.zh_bold_font() if not narrow else UI.zh_font())
		b.add_theme_font_size_override("font_size", 12 if not narrow else 11)
		b.custom_minimum_size = Vector2(64 if not narrow else 52, 36)
		b.pressed.connect(_settings_pick.bind(key, str(it[0])))
		b.pressed.connect(func(): UI.click_sfx())
		seg.add_child(b)
		settings_buttons["%s:%s" % [key, it[0]]] = b

func _settings_pick(key: String, value: String) -> void:
	match key:
		"volume":
			GameSettings.set_volume(value)
		"speed":
			GameSettings.set_speed(value)
		"hint":
			GameSettings.set_hint(value)
		"motion":
			GameSettings.set_reduce_motion(value == "low")
	_refresh_settings_buttons()

func _refresh_settings_buttons() -> void:
	for k in settings_buttons:
		var parts: PackedStringArray = str(k).split(":")
		if parts.size() != 2:
			continue
		var active := false
		match parts[0]:
			"volume":
				active = GameSettings.volume == parts[1]
			"speed":
				active = GameSettings.speed == parts[1]
			"hint":
				active = GameSettings.hint == parts[1]
			"motion":
				active = (parts[1] == "low") == GameSettings.reduce_motion
		var b: Button = settings_buttons[k]
		b.add_theme_stylebox_override("normal", _mode_style(active, narrow))
		b.add_theme_stylebox_override("hover", _mode_style(active, narrow, true))
		b.add_theme_stylebox_override("pressed", _mode_style(active, narrow, true))
		b.add_theme_color_override("font_color", UI.INK if active else UI.MUTED)
		b.add_theme_color_override("font_hover_color", UI.INK if active else UI.TEXT)

func _close_settings() -> void:
	if settings_layer and is_instance_valid(settings_layer):
		settings_layer.queue_free()
	settings_layer = null
	settings_panel = null
	settings_buttons.clear()

# ------------------------------------------------------------------ onboarding
func _maybe_onboard() -> void:
	if bool(progress.get("_onboarded", false)):
		return
	_show_onboarding()

func _show_onboarding() -> void:
	if onboarding_layer and is_instance_valid(onboarding_layer):
		onboarding_layer.queue_free()
	onboarding_layer = Control.new()
	onboarding_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(onboarding_layer)
	UI.dim(onboarding_layer, 0.70)
	var pw := minf(600.0, vw - 28.0)
	var ph := minf(400.0, vh - 48.0)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 24, Color(1, 1, 1, 0.13), 1, 32))
	panel.position = Vector2((vw - pw) * 0.5, (vh - ph) * 0.5)
	panel.size = Vector2(pw, ph)
	onboarding_layer.add_child(panel)
	onboarding_panel = panel
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.position = Vector2(26, 22)
	col.size = Vector2(pw - 52, ph - 44)
	panel.add_child(col)
	col.add_child(UI.text("第一次玩？三步上手", 22 if not narrow else 18, UI.CREAM, "display", 1))
	var steps := [
		["01", "先转向", "方向键 / WASD 控制方向，手机直接在棋盘上滑动。"],
		["02", "只吃下一个", "按句子顺序吃词块，引导模式会用 NEXT 标出当前目标。"],
		["03", "别撞墙", "撞墙或咬到自己会结束；练习模式吃错只弹开。"],
	]
	for s in steps:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		col.add_child(row)
		var badge := PanelContainer.new()
		var sb := UI.box(UI.MINT, 10, Color(0, 0, 0, 0), 0, 0)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		badge.add_theme_stylebox_override("panel", sb)
		badge.custom_minimum_size = Vector2(38, 0)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(badge)
		badge.add_child(UI.text(str(s[0]), 11, UI.INK, "display"))
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 2)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(body)
		body.add_child(UI.text(str(s[1]), 13 if not narrow else 12, UI.TEXT, "zh_bold"))
		var desc := UI.text(str(s[2]), 10, UI.MUTED, "zh")
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(desc)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	onboarding_btn = UI.primary_button("知道了", 210, 46, 14)
	onboarding_btn.pressed.connect(_dismiss_onboarding)
	col.add_child(onboarding_btn)

func _dismiss_onboarding() -> void:
	progress["_onboarded"] = true
	if main and main.has_method("_save_progress"):
		main._save_progress()
	if onboarding_layer and is_instance_valid(onboarding_layer):
		onboarding_layer.queue_free()
	onboarding_layer = null

# ------------------------------------------------------------------ help
func _show_help() -> void:
	if help_layer and is_instance_valid(help_layer):
		help_layer.queue_free()
	help_layer = Control.new()
	help_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(help_layer)
	UI.dim(help_layer, 0.62)
	var pw := minf(560.0, vw - 32.0)
	var ph := 380.0 if not narrow else 430.0
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color("#232842"), 24, Color(1, 1, 1, 0.12), 1, 30))
	panel.position = Vector2((vw - pw) * 0.5, (vh - ph) * 0.5)
	panel.size = Vector2(pw, ph)
	help_layer.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.position = Vector2(26, 24)
	col.size = Vector2(pw - 52, ph - 48)
	panel.add_child(col)
	col.add_child(UI.text("怎么玩 · HOW TO PLAY", 22 if not narrow else 18, UI.CREAM, "display", 1))
	var body := UI.rich(13 if not narrow else 12, "zh", UI.TEXT)
	body.text = "[color=#6fe3b6][b]01[/b][/color]  长句按语法成分切块，蛇必须按句子顺序吃。\n\n" \
		+ "[color=#6fe3b6][b]02[/b][/color]  吃对：一词一节、加分提速、白色辉光累积。\n\n" \
		+ "[color=#6fe3b6][b]03[/b][/color]  吃错：练习模式弹开警告；挑战模式扣 1 条命。\n\n" \
		+ "[color=#6fe3b6][b]04[/b][/color]  撞墙或撞到自己结束。每句按吃错次数评三星。\n\n" \
		+ "[color=#6fe3b6][b]05[/b][/color]  设置里可选提示模式：引导显示 NEXT（最高 2 星）；回忆隐藏下一块；闭卷再隐藏中文。后两者使用提示会少 1 星。\n\n" \
		+ "[color=#ffd166]换句子 = 换 data/sentences.json[/color]，按修饰关系切块。"
	col.add_child(body)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	var close := UI.primary_button("知道了", 150, 46, 15)
	close.pressed.connect(func(): help_layer.queue_free())
	col.add_child(close)
