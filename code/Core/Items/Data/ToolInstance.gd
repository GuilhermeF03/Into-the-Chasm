class_name ToolInstance extends RefCounted

var data: ToolData
var remaining_uses: int


func _init(definition: ToolData) -> void:
	data = definition
	remaining_uses = data.max_uses
