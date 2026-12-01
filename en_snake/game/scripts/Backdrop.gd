extends Control
class_name Backdrop

## 四屏共用的深色影棚背景：径向渐变 + 点阵 + 暗角。

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var base := ColorRect.new()
	base.color = UI.BG
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.34, 0.66, 1.0])
	grad.colors = PackedColorArray([
		Color("#2c3354"), Color("#232a47"), Color("#191d30"), Color("#111420"),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.72, 0.06)
	gtex.fill_to = Vector2(1.02, 0.64)
	gtex.width = 1024
	gtex.height = 640
	var glow := TextureRect.new()
	glow.texture = gtex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	var dots := TextureRect.new()
	dots.texture = UI.dot_texture(22, 1.1, 0.11)
	dots.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	dots.stretch_mode = TextureRect.STRETCH_TILE
	dots.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dots)

	var vgrad := Gradient.new()
	vgrad.offsets = PackedFloat32Array([0.0, 0.52, 0.82, 1.0])
	vgrad.colors = PackedColorArray([
		Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.16), Color(0, 0, 0, 0.46),
	])
	var vtex := GradientTexture2D.new()
	vtex.gradient = vgrad
	vtex.fill = GradientTexture2D.FILL_RADIAL
	vtex.fill_from = Vector2(0.5, 0.5)
	vtex.fill_to = Vector2(1.02, 0.5)
	vtex.width = 1024
	vtex.height = 640
	var vig := TextureRect.new()
	vig.texture = vtex
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)
