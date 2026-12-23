extends ItemData
class_name ToolData

#region Data
@export_group("Data")
@export_range(1, 99) var max_uses: int = 1
@export var effect : PackedScene
#endregion
