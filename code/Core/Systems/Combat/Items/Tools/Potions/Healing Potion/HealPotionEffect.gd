extends ToolEffect

@export var amount := 1


func apply(entity: CombatEntity) -> bool:
	return entity.heal(amount) > 0
