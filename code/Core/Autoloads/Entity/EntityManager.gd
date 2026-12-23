extends Node

# ================================= #
#		Entity Manager				#
# ================================= #

## Responsible for:
## Storing the data for entities and player
## Nodes reference this as their truth source
## 
## Operation flow: Nodes fetch data from here, update it, save the new version

#region Nodes
@export_category("Nodes")
@onready var player : Player = get_tree().get_first_node_in_group("Player")
#endregion

#region Data
@export_group("Data")

@export_subgroup("Player")
@export var player_data : PlayerData

@export_subgroup("Mobs")
var mobs : Dictionary[int, CombatEntityData]
#endregion


#region builtins
func _ready() -> void:
	# IF PLAYER_DATA IS NULL - LOAD
	if player_data == null:
		player_data = load("uid://cwsp5bk7qm4i3")
#endregion


func register(this : CombatEntity, data : CombatEntityData):
	if this is Player:
		player_data = data
	elif this is Enemy:
		mobs.set(this.get_instance_id(), data)


func fetch(this : CombatEntity) -> CombatEntityData:
	if this is Player:
		return player_data
	elif this is Enemy:
		return mobs.get(this.get_instance_id())
	else:
		return null


func update(this : CombatEntity, data : CombatEntityData):
	if this is Player:
		player_data = data
	elif this is Enemy:
		mobs.set(this.get_instance_id(), data)


func unregister(this : CombatEntity):
	if this is Player:
		player = null
		player_data = null
	elif this is Enemy:
		mobs.erase(this.get_instance_id())
