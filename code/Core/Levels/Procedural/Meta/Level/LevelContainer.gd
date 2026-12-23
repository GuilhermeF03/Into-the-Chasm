extends Node2D

const STARTING_SWORD := preload("res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Data] Standard Sword.tres")

@onready var end_screen: CanvasLayer = $RunEndScreen
@onready var result_title: Label = %RunResult
@onready var restart_button: Button = %Restart


func _enter_tree() -> void:
	InventoryManager.reset_run(STARTING_SWORD)
	EntityManager.player_data = null
	InputManager.allow_all()


func _ready() -> void:
	$Level.player.on_died.connect(_end_run.bind("You fell", "Retry"), CONNECT_ONE_SHOT)
	$Level.completed.connect(_end_run.bind("Dungeon cleared", "New run"), CONNECT_ONE_SHOT)
	restart_button.pressed.connect(_restart)


func _end_run(title: String, action: String) -> void:
	if end_screen.visible:
		return
	InputManager.block_all()
	result_title.text = title
	restart_button.text = action
	end_screen.show()
	get_tree().paused = true
	restart_button.grab_focus()


func _restart() -> void:
	restart_button.disabled = true
	get_tree().paused = false
	var error := get_tree().reload_current_scene()
	if error != OK:
		get_tree().paused = true
		restart_button.disabled = false
		push_error("Could not restart the dungeon: %s" % error_string(error))
