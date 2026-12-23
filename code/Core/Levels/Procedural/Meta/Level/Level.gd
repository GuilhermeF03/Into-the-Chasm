class_name Level extends Node2D

signal completed
signal map_changed

const DEFAULT_DATA := preload("res://Core/Levels/Procedural/Biomes/Placeholder/PlaceholderLevelData.tres")
const DungeonExit := preload("res://Core/Levels/Procedural/Meta/Level/DungeonExit.gd")
const DUNGEON_EXIT_SCENE := preload("res://Core/Levels/Procedural/Meta/Level/DungeonExit.tscn")
const ROOM_CENTER := Vector2.ONE * (LevelConfigConstants.ROOM_BASE_SIZE * LevelConfigConstants.INDIVIDUAL_TILE_SIZE * 0.5)

@export var data: LevelData
@export var combat_loot: Array[LootEntry] = []
@onready var player: Player = $Player

var room_nodes: Dictionary[StringName, Room] = {}
var dungeon_exit: DungeonExit
var current_room_id: StringName
var discovered_rooms: Dictionary[StringName, bool] = {}


func _ready() -> void:
	if data:
		data = data.duplicate()
	else:
		data = DEFAULT_DATA.duplicate()
		data.biome = LevelManager.biome as LevelData.Biome
		data.is_boss_level = LevelManager.is_boss_level
	data.init()

	var room_scenes := data.room_scenes.filter(func(scene: PackedScene): return scene != null)
	if room_scenes.is_empty():
		push_error("Assign at least one room scene in LevelData.")
		return

	var start: LevelLayout.RoomNode = data.layout.rooms.get(data.layout.curr_room_id)
	if not start:
		push_error("The generated level has no starting room.")
		return

	generate_rooms(start.tile, room_scenes)
	var starting_room := get_room(data.layout.curr_room_id)
	player.global_position = starting_room.to_global(ROOM_CENTER)
	player.reset_physics_interpolation()
	player.camera.snap_to_player()
	LevelManager.level = self
	LevelManager.open_room(starting_room.name)
	_place_exit(room_nodes.values().back())
	_set_current_room(starting_room.name)


func _exit_tree() -> void:
	if LevelManager.level == self:
		LevelManager.level = null


func generate_rooms(start_tile: Vector2, room_scenes: Array[PackedScene]) -> void:
	var grid_size := LevelConfigConstants.GRID_TILE_SIZE
	var room_spacing := Vector2(
		grid_size - LevelConfigConstants.to_real_size(2),
		grid_size - LevelConfigConstants.to_real_size(4)
	)
	var next_enemy := 0
	var enemy_scenes := data.enemy_scenes.filter(func(scene: PackedScene): return scene != null)

	for entry: LevelLayout.RoomNode in data.layout.rooms.values():
		var scene := room_scenes[room_nodes.size() % room_scenes.size()]
		var room := scene.instantiate() as Room
		room.name = entry.data.id
		room.data = entry.data
		room.scale = Vector2.ONE * LevelConfigConstants.ROOM_SCALE
		room.position = start_tile * grid_size + (entry.tile - start_tile) * room_spacing
		add_child(room)
		room_nodes[entry.data.id] = room
		room.player_entered.connect(_set_current_room.bind(room.name))
		
		var spawn := room.enemy_spawn
		if entry.data.id == data.layout.curr_room_id or not spawn or enemy_scenes.is_empty():
			continue

		# Room scaling is for tiles. Enemies and their projectiles use world scale.
		spawn.scale = Vector2.ONE / room.global_scale
		var enemy := enemy_scenes[next_enemy].instantiate() as Enemy
		spawn.add_child(enemy)
		room.set_enemy(enemy)
		room.cleared.connect(_on_room_cleared)
		if room.chest and room.chest.loot_table.is_empty():
			room.chest.loot_table = combat_loot
		next_enemy = (next_enemy + 1) % enemy_scenes.size()


func _place_exit(room: Room) -> void:
	dungeon_exit = DUNGEON_EXIT_SCENE.instantiate() as DungeonExit
	dungeon_exit.position = ROOM_CENTER
	dungeon_exit.scale = Vector2.ONE / room.global_scale
	dungeon_exit.used.connect(completed.emit, CONNECT_ONE_SHOT)
	room.add_child(dungeon_exit)
	_update_exit()


func _update_exit() -> void:
	for room in room_nodes.values():
		if is_instance_valid(room.enemy):
			return
	dungeon_exit.unlock()


func _set_current_room(id: StringName) -> void:
	if current_room_id == id:
		return
	current_room_id = id
	discovered_rooms[id] = true
	map_changed.emit()


func _on_room_cleared() -> void:
	_update_exit()
	map_changed.emit()


func get_room(id: StringName) -> Room:
	return room_nodes.get(id)
