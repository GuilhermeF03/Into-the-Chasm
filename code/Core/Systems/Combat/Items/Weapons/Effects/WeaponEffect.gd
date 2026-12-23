@abstract
class_name WeaponEffect extends Node2D
#region Signals
signal finished
#endregion

func apply(entity : CombatEntity) -> void:
	finished.emit()
	pass
