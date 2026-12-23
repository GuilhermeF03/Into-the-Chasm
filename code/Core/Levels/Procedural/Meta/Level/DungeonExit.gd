extends Node2D

signal used

@onready var interact_area: InteractArea = $InteractArea
@onready var marker: Polygon2D = $Marker
@onready var label: Label = $Label

var unlocked := false


func _ready() -> void:
	interact_area._on_interaction_enter.connect(_use)


func unlock() -> void:
	unlocked = true
	marker.color = Color(0.28, 0.79, 0.69, 0.9)
	label.text = "Exit"
	interact_area.set_deferred("monitoring", true)


func _use() -> void:
	if not unlocked:
		return
	unlocked = false
	interact_area.queue_free()
	used.emit()
