@tool
class_name PoisonStatus extends Status


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint() and status_controller:
		$ShaderEffect.apply(status_controller.combat_entity)
