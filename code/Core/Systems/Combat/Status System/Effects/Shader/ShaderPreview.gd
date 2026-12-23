extends Sprite2D


func _ready() -> void:
	# Node duplication can still share materials between previews.
	if material:
		material = material.duplicate()
	for child in get_children():
		if child is GPUParticles2D and child.process_material:
			child.process_material = child.process_material.duplicate(true)
