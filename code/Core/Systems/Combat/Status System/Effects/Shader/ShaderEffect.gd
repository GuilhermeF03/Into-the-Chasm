@tool
class_name ShaderEffect extends StatusEffect

@export var color := Color.WHITE


func apply(entity: CombatEntity) -> void:
	entity.flash_status(color)
