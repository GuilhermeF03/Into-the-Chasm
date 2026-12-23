class_name PickableItem extends Node2D

#region Constants
@export_category("Constants")
const MAX_SPAWN_RANGE = 125
const MIN_SPAWN_RANGE = 75
const HOVER_MATERIAL = preload("res://Core/Items/Shader/hovered_shader_material.tres")
#endregion

#region Nodes
@export_category("Nodes")
@onready var sprite : Sprite2D = $Sprite2D
@onready var interact_area : InteractArea = $InteractArea
@onready var animation_player : AnimationPlayer = $AnimationPlayer
#endregion

#region Data
@export_category("Data")
@export var data : ItemData
var tool: ToolInstance
var _picking_up := false
#endregion

#region Signals
@export_category("Signals")
signal on_picked
#endregion


#region builtins
func _ready() -> void:
	if data:
		sprite.texture = data.texture
		sprite.scale = Vector2.ONE * data.pickup_scale
	interact_area.toggle_only = true
	interact_area._on_interaction_enter.connect(_on_picked)
	interact_area.selection_changed.connect(_on_selection_changed)


func scatter() -> void:
	var direction := Vector2(randf_range(-1, 1), randf_range(-1, 1))
	var destination := global_position + direction * randi_range(MIN_SPAWN_RANGE, MAX_SPAWN_RANGE)
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "global_position", destination, 1.5)
#endregion

#region Signal Handling
func _on_picked() -> void:
	if _picking_up or not data:
		return
	_picking_up = true
	if not InventoryManager.try_pick_up(data, tool):
		_picking_up = false
		return
	on_picked.emit()
	queue_free()


func _on_selection_changed(selected: bool) -> void:
	sprite.material = HOVER_MATERIAL if selected else null
#endregion
