extends Node2D

const ICON_GAP := 52.0

@onready var icon: TextureRect = $icon

var can_interact := true
var curr_interactable: InteractArea
var on_interaction_mode := false
var interactable_queue: Array[InteractArea] = []
var _selected: InteractArea


func register_interaction(interactable: InteractArea) -> void:
	if not interactable_queue.has(interactable):
		interactable_queue.push_back(interactable)


func unregister_interaction(interactable: InteractArea) -> void:
	interactable_queue.erase(interactable)
	if _selected == interactable:
		_refresh_selection()


func start_interaction_mode(interactable: InteractArea) -> void:
	on_interaction_mode = true
	InputManager.setLimit(InputManager.INPUT_LEVEL.NO_MOVEMENT)
	curr_interactable = interactable
	_refresh_selection()


func _physics_process(_delta: float) -> void:
	if on_interaction_mode:
		if is_instance_valid(curr_interactable):
			curr_interactable.handle_interaction()
		else:
			on_interaction_mode = false
	_refresh_selection()


func _refresh_selection() -> void:
	var next: InteractArea
	var player := EntityManager.player
	if can_interact and not on_interaction_mode and is_instance_valid(player) and not player.inventory.handling_input:
		for interactable in interactable_queue:
			if not interactable.is_queued_for_deletion() and not interactable.get_parent().is_queued_for_deletion():
				next = interactable
				break

	var changed := next != _selected
	if changed:
		if is_instance_valid(_selected):
			_selected.selection_changed.emit(false)
		_selected = next
		if _selected:
			_selected.selection_changed.emit(true)

	icon.visible = _selected != null
	if _selected:
		icon.global_position = _selected.global_position - Vector2(icon.size.x * 0.5, icon.size.y + ICON_GAP)
		if changed:
			icon.reset_physics_interpolation()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	var player := EntityManager.player
	if is_instance_valid(player) and player.inventory.handling_input:
		return

	if on_interaction_mode:
		on_interaction_mode = false
		if is_instance_valid(curr_interactable):
			await curr_interactable.exit_interaction()
		curr_interactable = null
		return

	_refresh_selection()
	if not _selected:
		return

	var interactable := _selected
	can_interact = false
	if not interactable.toggle_only:
		on_interaction_mode = true
		curr_interactable = interactable
	await interactable.interact()
	can_interact = true
	_refresh_selection()
