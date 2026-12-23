@tool
class_name HealEffect extends StatusEffect

@export_range(1, 10) var amount: int = 1


func apply(entity: CombatEntity) -> void:
	entity.heal(amount)
