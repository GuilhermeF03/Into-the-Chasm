extends StaticBody2D
class_name Chest

const REWARD_OFFSET := Vector2(0, 72)
const REWARD_SPACING := 40.0

@export var loot_table: Array[LootEntry] = []
@onready var interact_area: InteractArea = $InteractArea
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var locked := false
var opened := false


func _ready() -> void:
	interact_area._on_interaction_enter.connect(open)


func set_locked(value: bool) -> void:
	if opened:
		return
	locked = value
	interact_area.set_deferred("monitoring", not locked)


func open() -> void:
	if locked or opened:
		return
	opened = true
	interact_area.queue_free()
	animation_player.play(&"Open")
	if loot_table.is_empty():
		return
	await animation_player.animation_finished

	var drops: Array[PackedScene] = []
	for entry in loot_table:
		if entry:
			drops.append_array(entry.roll())

	var parent := get_parent() as Node2D
	for index in drops.size():
		var pickup := drops[index].instantiate() as Node2D
		var offset_x := (index - (drops.size() - 1) * 0.5) * REWARD_SPACING
		pickup.position = parent.to_local(global_position + REWARD_OFFSET + Vector2(offset_x, 0))
		pickup.scale /= parent.global_scale
		parent.add_child(pickup)
