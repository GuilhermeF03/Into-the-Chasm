extends Node2D
class_name Room

signal cleared
signal player_entered

@export_category("Data")
@export var data : RoomData
@onready var chest := get_node_or_null("ChestDefault") as Chest
@onready var enemy_spawn := get_node_or_null("EnemySpawn") as Marker2D

var enemy: Enemy
var combat_locked := false
var combat_cleared := false

func get_door(id : StringName) -> Door:
	return find_child(id)


func set_enemy(value: Enemy) -> void:
	enemy = value
	enemy.set_physics_process(false)
	enemy.on_died.connect(_on_enemy_defeated, CONNECT_ONE_SHOT)
	if chest:
		chest.set_locked(true)


func _on_combat_entry_body_entered(body: Node2D) -> void:
	if not body is Player:
		return
	player_entered.emit()
	if combat_locked:
		return
	if not is_instance_valid(enemy):
		LevelManager.open_room(name)
		return

	combat_locked = true
	LevelManager.close_room(name)
	enemy.set_physics_process(true)


func _on_enemy_defeated() -> void:
	enemy = null
	combat_locked = false
	combat_cleared = true
	if chest:
		chest.set_locked(false)
	LevelManager.open_room(name)
	cleared.emit()
