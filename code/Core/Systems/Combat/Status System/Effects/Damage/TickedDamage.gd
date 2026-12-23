@tool
class_name TickedDamage extends StatusEffect

#region Data
@export_group("Data")
@export var damage_data : DamageData
#endregion


func apply(entity : CombatEntity) -> void:
	entity.apply_damage(
		damage_data.roll()
	)
