extends Control
class_name PlacementScreen

# 分级测试结果页。新用户首次进入时做完 3 道诊断题，这里告诉他被分到哪一阶段，
# 以及为什么——不给分数评级，只给「从哪开始」和一句可解释的依据。

signal start_requested
signal from_start_requested

var main: Node
var start_at := 0
var band := ""
var mistakes := 0
var questions := 3
var vw := 1440.0
var vh := 900.0
var narrow := false

func setup(main_ref: Node, start_idx: int, band_name: String, mst: int, qn: int, viewport_size: Vector2) -> void:
	main = main_ref
	start_at = start_idx
	band = band_name
	mistakes = mst
	questions = qn
	vw = viewport_size.x
	vh = viewport_size.y
	narrow = vw < 980.0 or vw < vh
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _band_line() -> String:
	match band:
		"从句阶段":
			return "后置定语和从句你都能排对，直接从定语从句、宾语从句这些长句开始。"
		"基础阶段":
			return "主干没问题，个别后置成分还需要练。从每句 5 块的中等长度开始。"
		_:
			return "先把「主谓宾 + 状语」的语序走顺，再进从句。句子都不长，一块一块来。"

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = Vector2(vw, vh)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.size = Vector2(vw, vh)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel_w := clampf(vw - 48.0, 320.0, 640.0)
	var pad := 22.0 if narrow else 40.0
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(panel_w, 0)
	card.add_theme_stylebox_override("panel", UI.pad_box(UI.PANEL, 24, UI.BORDER, 1, 28, pad))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12 if narrow else 16)
	card.add_child(vb)

	var eb := UI.text("PLACEMENT · 分级测试", 12, UI.MINT, "body", 3)
	eb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(eb)

	var title := UI.text("分级完成", 34 if narrow else 44, UI.TEXT, "zh_bold")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var stat := UI.text("%d 道诊断题 · 共失误 %d 次" % [questions, mistakes], 15, UI.MUTED, "zh")
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(stat)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	vb.add_child(gap)

	var band_pill := UI.tag_pill(band, UI.INK, UI.LEMON, 15, 16, 8)
	var pill_row := CenterContainer.new()
	pill_row.add_child(band_pill)
	vb.add_child(pill_row)

	var line := UI.text(_band_line(), 16 if not narrow else 15, UI.TEXT, "zh")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.custom_minimum_size = Vector2(panel_w - pad * 2, 0)
	vb.add_child(line)

	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 8)
	vb.add_child(gap2)

	var start_btn := UI.primary_button("从第 %d 关开始" % (start_at + 1), 300, 56, 18)
	start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_btn.pressed.connect(func(): start_requested.emit())
	vb.add_child(start_btn)

	if start_at > 0:
		var again := UI.ghost_button("我想从第 1 关重新开始", 300, 46, 14)
		again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		again.pressed.connect(func(): from_start_requested.emit())
		vb.add_child(again)
