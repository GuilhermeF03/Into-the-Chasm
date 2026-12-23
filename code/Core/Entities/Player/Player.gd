extends CombatEntity
class_name Player

#region Nodes
@export_group("Nodes")
@onready var weapon : WeaponController = $Weapon
@onready var tools : ToolsController = $Tools
@onready var inventory : Inventory = $Inventory
@onready var camera : CameraController = $Camera
#endregion

#region Data
@export_group("Data")
var back_view := false

var data : PlayerData
#endregion


#region Lifecycle
func _enter_tree() -> void:
	EntityManager.player = self
	data = EntityManager.player_data
	if not data:
		data = preload("res://Core/Entities/Player/PlayerData.tres").duplicate()
		EntityManager.player_data = data
	if data.curr_hp < 0:
		data.curr_hp = data.max_hp


func _ready() -> void:
	super._ready()
	# Signals

	movement.dodge_started.connect(_on_dodge_started)
	movement.dodge_finished.connect(_on_dodge_finished)
	
	camera.flip_x.connect(_on_flip_x)
	camera.flip_y.connect(_on_flip_y)
#endregion


#region Physics loop (continuous intent)
func _physics_process(delta: float) -> void:
	if inventory.handling_input or not InputManager.can_receive_input():
		return

	var input := Input.get_vector(
		"move_left", "move_right",
		"move_up", "move_down"
	)
	
	var move_velocity := Vector2.ZERO
	if InputManager.can_move() and not is_knocked_back():
		movement.move(input)
		move_velocity = get_real_velocity()
	camera.handle_camera(move_velocity, delta)

	# Combat
	weapon.aim_at(get_global_mouse_position())

	# Animation
	if InputManager.can_animate():
		animation.handle_animation(
			input == Vector2.ZERO,
			back_view
		)
#endregion


#region Input loop (discrete actions)
func _input(event: InputEvent) -> void:
	if inventory.handling_input or not InputManager.can_receive_input():
		return

	# Dodge
	if event.is_action_pressed("dodge") and InputManager.can_move() and not is_knocked_back():
		var input := Input.get_vector(
			"move_left", "move_right",
			"move_up", "move_down"
		)
		movement.try_dodge(input)

	# Tools / UI
	tools.handle_tool_selection(event)
	
	if event.is_action_pressed("attack"):
		weapon.try_attack()

	if event.is_action_pressed("special_attack"):
		weapon.try_special_attack()

#endregion


#region Combat reactions
func _on_status_dealt(status: Status) -> void:
	InputManager.block_all()

	super._on_status_dealt(status)

	InputManager.allow_all()
#endregion


#region Dodge reactions
func _on_dodge_started() -> void:
	InputManager.block_animation()
	animation.play_directional_animation("roll", back_view)


func _on_dodge_finished() -> void:
	InputManager.allow_all()
#endregion

#region Camera reactions
func _on_flip_x(value : bool):
	sprite.flip_h = value
	
func _on_flip_y(value : bool):
	back_view = value
#endregion

#region interface functions
func get_data() -> CombatEntityData: return data
func update_data(new_data: CombatEntityData) -> void:
	EntityManager.player_data = new_data
	data = new_data as PlayerData
#endregion
