extends Resource
class_name LevelData

@export_category("Data")
@export var layout : LevelLayout
@export var biome : Biome
@export var is_boss_level : bool
## Room scenes are used in list order, starting with the safe room.
@export var room_scenes: Array[PackedScene] = []
## Enemy scenes cycle through rooms with an EnemySpawn marker.
@export var enemy_scenes: Array[PackedScene] = []

enum Biome {
	COPPER_PATHS, 
	MOSS_GARDENS, 
	CRYSTAL_GLADE, 
	MAGMA_GROTTO,
	PLACEHOLDER
}

func init() -> void:
	if layout == null:
		layout = LevelLayout.new()
