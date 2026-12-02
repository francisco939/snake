extends RefCounted

# 页面与 Main 之间的共享契约：句子数据、进度、测试标记与保存回调。
# 页面只读使用这些字段，不再持有 Main 节点，因此可以脱离路由单独实例化。

var data: Array = []
var progress: Dictionary = {}
var test_mode := false
var save_progress := Callable()
