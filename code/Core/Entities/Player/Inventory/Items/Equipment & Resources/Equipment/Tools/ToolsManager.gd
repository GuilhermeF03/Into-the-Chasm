extends BoxContainer
class_name ToolsManager

#region Data
@export_group("Data")
var curr_tool : ToolSlot = null
@export var dock : UiDock.DOCK

@export_subgroup("Preloads")
var unselected_icon = preload("uid://6v3v0reidi10")
var tool_slot_node: PackedScene = preload("uid://ckocjrsrqurep")
var selected_icon = preload("uid://bsh6r365ldtjf")
#endregion

#region builtins
func _ready():
	for index in InventoryManager.tools.size():
		add_tool()
		var tool := InventoryManager.tools[index]
		if tool:
			equip(tool.data, index)
	select_tool(InventoryManager.curr_tool_idx)

	InventoryManager.tool_equipped.connect(equip)
	InventoryManager.tool_unequipped.connect(unequip)
	InventoryManager.tool_selected.connect(select_tool)
	InventoryManager.tool_slots_upgraded.connect(add_slots)
#endregion

#region equipment management
func equip(tool : ToolData, index : int = -1):
	update_holder(tool, index)


func unequip(index : int = -1):
	update_holder(null, index)


func add_slots(ammount : int):
	for i in ammount:
		add_tool()


func add_tool():
	var tool : ToolSlot = tool_slot_node.instantiate()
	tool.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tool.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	tool.dock = dock

	self.add_child(tool)
	tool.on_drop.connect(drop_tool)
	
	
func update_holder(tool : ToolData, index : int = -1):
	var tool_slot: ToolSlot = self.get_child(index) as ToolSlot
	tool_slot.data = tool

	
func select_tool(index: int) -> void:
	if curr_tool:
		curr_tool.item_slot.container_texture = unselected_icon
	curr_tool = get_child(index) as ToolSlot if index >= 0 else null
	if curr_tool:
		curr_tool.item_slot.container_texture = selected_icon
		

func drop_tool(slot : ToolSlot):
	var index: int = self.get_children().find(slot)
	if index in range(InventoryManager.tools.size()):
		InventoryManager.drop_tool(index)
#endregion
