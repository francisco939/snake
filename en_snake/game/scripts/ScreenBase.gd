extends Control
class_name ScreenBase

const ScreenContext := preload("res://scripts/ScreenContext.gd")

# 全屏页面基类：视口尺寸、窄屏断点与鼠标过滤在此统一计算，
# 页面自身只负责构建 UI 与向外发信号。

var context: ScreenContext
var vw := 1440.0
var vh := 900.0
var narrow := false

func setup_viewport(viewport_size: Vector2) -> void:
	vw = viewport_size.x
	vh = viewport_size.y
	# 窄屏断点按真实窗口判定；canvas_items 下逻辑视口可能恒为基准尺寸
	var probe := UI.window_probe(viewport_size)
	narrow = probe.x < 980.0 or probe.x < probe.y
	mouse_filter = Control.MOUSE_FILTER_STOP
