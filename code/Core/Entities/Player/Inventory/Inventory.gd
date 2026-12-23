class_name Inventory extends CanvasLayer

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var pages: MarginContainer = $"Background Panel/Outer Margin/UI/Content"

var current_page := 0
var handling_input := false:
	set(value):
		if handling_input != value:
			handling_input = value
			on_handling_changed.emit(value)

signal on_handling_changed(value: bool)


func _ready() -> void:
	player.animation_finished.connect(_on_animation_finished)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		toggle()
		get_viewport().set_input_as_handled()
	elif handling_input and not player.is_playing():
		handle_page_leaf(event)


func toggle() -> void:
	if not handling_input or player.current_animation == &"Close":
		open()
	else:
		close()


func open() -> void:
	handling_input = true
	pages.hide()
	show()
	player.play(&"Open")


func close() -> void:
	pages.hide()
	player.play(&"Close")


func leaf(next_page: int) -> void:
	pages.hide()
	player.play(&"leaf_right" if next_page > current_page else &"leaf_left")
	current_page = next_page


func handle_page_leaf(event: InputEvent) -> void:
	if event.is_action_pressed("next_page") and current_page + 1 < pages.get_child_count():
		leaf(current_page + 1)
	elif event.is_action_pressed("prev_page") and current_page > 0:
		leaf(current_page - 1)


func _on_animation_finished(clip: StringName) -> void:
	if clip == &"Close":
		hide()
		handling_input = false
		return

	if clip == &"Open" and current_page > 0:
		# The opening clip ends on the first page. Restore the selected page's pose.
		player.play(&"leaf_right")
		player.seek(player.current_animation_length, true)
		player.pause()

	for page in pages.get_child_count():
		pages.get_child(page).visible = (page == current_page)
	pages.show()
