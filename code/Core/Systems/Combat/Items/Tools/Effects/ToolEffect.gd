@abstract
class_name ToolEffect extends Node2D


## Return true when the item should spend a use. Effects that continue after
## this call add themselves to the scene and free themselves when finished.
@abstract func apply(entity: CombatEntity) -> bool


func preview_landing(_entity: CombatEntity) -> Vector2:
	return Vector2.INF


func preview_spread(_entity: CombatEntity, _landing: Vector2) -> Array[PackedVector2Array]:
	return []
