extends Node

## ===================
##  Inventory Manager
## ===================
##
## Handles player inventory metadata


#region Constants
@export_group("Constants")

@export_subgroup("Resources")
const RESOURCE_CAP : int = 80

@export_subgroup("Tools")
const MAX_TOOLS : int = 4
const INITIAL_TOOLS : int = 3

@export_subgroup("Weapons")
const REGISTERED_ATTACK_PROGRESS_AMOUNT = 20
#endregion

#region Data
@export_group("Data")

@export_subgroup("Resources")
var minerals : int
var organics : int
var cristals : int

enum ResourceType{MINERAL, ORGANIC, CRISTAL}

@export_subgroup("Weapon")
var curr_weapon: WeaponData
var weapon_ability_progress : float = 0.0

@export_subgroup("Tools")
var curr_tool_idx = -1
var curr_tool: ToolInstance
var tools: Array[ToolInstance] = []
var curr_tools_size = INITIAL_TOOLS

@export_subgroup("Trinkets")
var trinkets : Array[TrinketData]

@export_subgroup("Recipes")
var recipes : Array[RecipeData]
#endregion

#region Signals
@export_group("Signals")

@export_subgroup("Resources")
signal resource_changed(resource : ResourceType, ammount : int)

@export_subgroup("Weapon")
signal weapon_changed(weapon: WeaponData)
signal weapon_ability_progress_changed(value : float)

@export_subgroup("Tools")
signal tool_unequipped(index : int)
signal tool_selected(index : int)
signal tool_slots_upgraded(ammount : int)
signal tool_equipped(tool : ToolData, index : int)

@export_subgroup("Trinkets")
signal trinket_added(trinket : TrinketData)
signal trinket_removed(index : int)

@export_subgroup("Recipes")
signal recipe_added(recipe : RecipeData)
#endregion


#region builtins
func _enter_tree() -> void:
	tools.resize(curr_tools_size)
	tools.fill(null)
#endregion


#region Setters
func reset_run(starting_weapon: WeaponData) -> void:
	minerals = 0
	organics = 0
	cristals = 0
	curr_weapon = starting_weapon
	weapon_ability_progress = 0.0
	curr_tool_idx = -1
	curr_tool = null
	curr_tools_size = INITIAL_TOOLS
	tools.resize(curr_tools_size)
	tools.fill(null)
	trinkets.clear()
	recipes.clear()


func set_resource_and_queue(item : PickableResource, override : bool = false):
	var resource = item.type
	var ammount = item.ammount
	
	set_resource(resource, ammount, override)
	item.queue_free()


func set_resource(resource : ResourceType, ammount : int, override : bool = false):
	var resource_holder = (
		minerals if resource == ResourceType.MINERAL
		else organics if resource == ResourceType.ORGANIC
		else cristals
	)

	var value = (0 if override else resource_holder) + ammount
	var new_amount = clamp(value, 0, RESOURCE_CAP)
	
	match resource:
		ResourceType.MINERAL: minerals = new_amount
		ResourceType.ORGANIC: organics = new_amount
		ResourceType.CRISTAL: cristals = new_amount
	
	resource_changed.emit(resource, new_amount)


func try_pick_up(data: ItemData, tool: ToolInstance = null) -> bool:
	if not data:
		return false
	match data.type:
		ItemData.ItemType.Weapon:
			return set_weapon(data as WeaponData)
		ItemData.ItemType.Tool:
			var definition := data as ToolData
			if not definition:
				return false
			return equip_tool(tool if tool else ToolInstance.new(definition))
		ItemData.ItemType.Recipe:
			if data is RecipeData:
				add_recipe(data)
				return true
		ItemData.ItemType.Trinket:
			if data is TrinketData:
				add_trinket(data)
				return true
	return false


func spawn_pickup(player: Player, data: ItemData, tool: ToolInstance = null) -> void:
	var scene: PackedScene = load("res://Core/Items/Data/PickableItem.tscn")
	var pickup := scene.instantiate() as PickableItem
	pickup.data = data
	pickup.tool = tool
	player.get_parent().add_child(pickup)
	pickup.global_position = player.global_position
	pickup.reset_physics_interpolation()
	pickup.scatter()


func set_weapon(data: WeaponData) -> bool:
	var player := get_tree().get_first_node_in_group("Player") as Player
	if not data or not player or not player.weapon.set_weapon(data):
		return false
	if curr_weapon:
		spawn_pickup(player, curr_weapon)
	curr_weapon = data
	weapon_changed.emit(data)
	return true
	
	
func register_attack():
	weapon_ability_progress = clamp(
		weapon_ability_progress + REGISTERED_ATTACK_PROGRESS_AMOUNT,
		0, 100
	)
	weapon_ability_progress_changed.emit(weapon_ability_progress)


func register_special():
	weapon_ability_progress = 0
	weapon_ability_progress_changed.emit(weapon_ability_progress)
#endregion


#region Tools
func equip_tool(tool: ToolInstance) -> bool:
	if tool.remaining_uses <= 0:
		return false
	var index := tools.find(null)
	if index == -1:
		var player := get_tree().get_first_node_in_group("Player") as Player
		if not player or not curr_tool:
			return false
		index = curr_tool_idx
		var replaced_tool := tools[index]
		spawn_pickup(player, replaced_tool.data, replaced_tool)
	tools[index] = tool
	tool_equipped.emit(tool.data, index)
	if not curr_tool or curr_tool_idx == index:
		select_tool(index)
	return true


func select_tool(index: int) -> void:
	curr_tool_idx = index
	curr_tool = tools[index] if index >= 0 else null
	tool_selected.emit(index)


func cycle_tool(step: int) -> void:
	for offset in range(1, tools.size() + 1):
		var index := posmod(curr_tool_idx + offset * step, tools.size())
		if tools[index]:
			select_tool(index)
			return
	select_tool(-1)


func add_tool_slots(amount: int) -> void:
	var previous_size := tools.size()
	curr_tools_size = clampi(previous_size + amount, previous_size, MAX_TOOLS)
	tools.resize(curr_tools_size)
	tool_slots_upgraded.emit(curr_tools_size - previous_size)


func consume_tool(tool: ToolInstance) -> void:
	var index := tools.find(tool)
	if index == -1:
		return
	tool.remaining_uses -= 1
	if tool.remaining_uses == 0:
		_unequip_tool(index)


func drop_tool(index: int) -> void:
	if index < 0 or index >= tools.size() or not tools[index]:
		return
	var player := get_tree().get_first_node_in_group("Player") as Player
	if not player:
		return
	var tool := tools[index]
	spawn_pickup(player, tool.data, tool)
	_unequip_tool(index)


func _unequip_tool(index: int) -> void:
	tools[index] = null
	tool_unequipped.emit(index)
	if curr_tool_idx == index:
		cycle_tool(1)

#endregion


#region Trinkets
func add_trinket(trinket : TrinketData):
	trinkets.push_back(trinket)
	trinket_added.emit(trinket)


func remove_trinket(index):
	var trinket: TrinketData = trinkets[index]
	trinkets.remove_at(index)
	trinket_removed.emit(trinket, index)
#endregion


#region Recipes
func add_recipe(recipe : RecipeData):
	recipes.push_back(recipe)
	recipe_added.emit(recipe)
#endregion
