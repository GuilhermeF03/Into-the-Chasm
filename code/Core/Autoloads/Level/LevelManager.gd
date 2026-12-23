extends Node


## ================
##  Level Manager
## ================

## Responsible for handling object spawning and interaction between rooms of
## a level

#region Nodes
@export_group("Nodes")
@onready var bullets := $Bullets
#endregion

#region Data
@export_group("Data")

@export_subgroup("Level")
enum Biome {
	COPPER_PATHS, 
	MOSS_GARDENS, 
	CRYSTAL_GLADE, 
	MAGMA_GROTTO,
	PLACEHOLDER
}

var biome : Biome
var area_id : int
var level_id : int
var is_boss_level : bool
var level : Level

@export_subgroup("Scene")
var scene : Node
var screen_size : Vector2i
#endregion

#region builtins
func _ready():
	scene = get_tree().current_scene
	screen_size = DisplayServer.screen_get_size()
#endregion

#region Room Management
func open_room(room_id: StringName) -> void:
	var room := level.get_room(room_id) if is_instance_valid(level) else null
	if room and not is_instance_valid(room.enemy):
		_set_room_doors(room, true)


func close_room(room_id: StringName) -> void:
	_set_room_doors(level.get_room(room_id), false)


func _set_room_doors(room: Room, opened: bool) -> void:
	for connection in room.data.connections:
		var other := connection.connect_to.split("_")
		var neighbor := level.get_room(other[0])
		if opened and neighbor.combat_locked:
			continue

		var door_id := connection.id.get_slice("_", 1)
		room.get_door(door_id).set_open(opened)
		neighbor.get_door(other[1]).set_open(opened)


func get_closest_room(position : Vector2) -> StringName:
	var closest_room_id : StringName = ""
	var closest_distance = INF
	
	for room_id in level.data.layout.rooms.keys():
		var room : Room = level.get_room(room_id)
		var distance = room.get_global_position().distance_to(position)
		
		if distance < closest_distance:
			closest_distance = distance
			closest_room_id = room_id
	
	return closest_room_id
#endregion

#region Spawning
func spawn(node: Node2D, position := Vector2.ZERO, curr_room := false) -> void:
	var parent := _spawn_parent(position, curr_room)
	parent.add_child(node)
	node.global_position = position
	node.reset_physics_interpolation()


func reparent_node(node: Node2D, position := Vector2.ZERO, curr_room := false) -> void:
	node.reparent(_spawn_parent(position, curr_room))
	node.global_position = position
	node.reset_physics_interpolation()


func spawn_bullet(bullet: Node2D, position := Vector2.ZERO) -> void:
	bullets.add_child(bullet)
	bullet.global_position = position
	bullet.reset_physics_interpolation()


func _spawn_parent(position: Vector2, curr_room: bool) -> Node:
	if curr_room and is_instance_valid(level):
		var room := level.get_room(get_closest_room(position))
		if room:
			return room
	return get_tree().current_scene
#endregion

#region Helpers
func add_pause_trigger(sig : Signal):
	sig.connect(
		func(value: bool): 
			get_tree().paused = value
	)


func set_timer(time : float, callback : Callable):
	get_tree().create_timer(time).timeout.connect(callback)


func biome_to_string(_biome : Biome) -> String:
	match _biome:
		Biome.COPPER_PATHS:
			return "Copper Paths"
		Biome.MOSS_GARDENS:
			return "Moss Gardens" # Not yet implemented
		Biome.CRYSTAL_GLADE:
			return "Crystal Glades" # Not yet implemented
		Biome.MAGMA_GROTTO:
			return "Magma Grotto" # Not yet implemented
		Biome.PLACEHOLDER:
			return "Placeholder"
		_:
			return ""
#endregion
