class_name CombatEntityData extends Resource

#region Core
@export_group("Core")
@export var max_hp: int = 3
@export var max_armor := 0
@export var element_affinities : Dictionary[ElementData.Element, ElementData.ElementResistance]
@export var curr_hp := -1
@export var curr_armor := -1
#endregion

#region Movement
@export_group("Movement")
@export var move_speed: float = 100.0
#endregion

#region Knockback
@export_group("Knockback")
## Can this combatant be knocked back?
@export var can_be_knocked: bool = true
## Knockback distance / force
@export var knockback_force: float = 72.0
@export var knockback_time := 0.14
@export var armor_knockback_ratio := 0.6
#endregion
