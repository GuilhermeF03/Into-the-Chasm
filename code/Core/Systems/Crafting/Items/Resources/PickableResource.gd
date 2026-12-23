@tool
class_name PickableResource extends Area2D

const FOLLOW_SPEED := 650.0
const COLLECT_DISTANCE := 8.0

@export_range(0, 80, 5) var ammount: int
@export var type: InventoryManager.ResourceType

@onready var sprite: Sprite2D = $Sprite2D

var mineral_icon: Texture2D = preload("uid://ekmbsrud0m58")
var organic_icon: Texture2D = preload("uid://ci2fc814jymsq")
var cristal_icon: Texture2D = preload("uid://cf22k8dv7sqdg")

var _target: Player


func _ready() -> void:
	set_physics_process(false)
	sprite.texture = get_texture()
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	sprite.texture = get_texture()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_inside_tree():
		_target = null
		set_physics_process(false)
		return

	var destination := _target.global_position
	global_position = global_position.move_toward(destination, FOLLOW_SPEED * delta)
	if global_position.distance_squared_to(destination) <= COLLECT_DISTANCE * COLLECT_DISTANCE:
		set_physics_process(false)
		InventoryManager.set_resource_and_queue(self)


func get_texture() -> Texture2D:
	match type:
		InventoryManager.ResourceType.MINERAL:
			return mineral_icon
		InventoryManager.ResourceType.ORGANIC:
			return organic_icon
		InventoryManager.ResourceType.CRISTAL:
			return cristal_icon
	return null


func _on_player_enter(area: Area2D) -> void:
	if Engine.is_editor_hint() or is_instance_valid(_target):
		return
	_target = area.get_parent() as Player
	if _target:
		set_physics_process(true)
