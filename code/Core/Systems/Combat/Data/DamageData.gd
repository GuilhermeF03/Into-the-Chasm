extends Resource
class_name DamageData

#region Data
@export_group("Data")

@export_subgroup("Combat")
@export var damage : int = 1
@export var elements : Array[ElementData.Element]

@export var type : DamageType = DamageType.NORMAL
#endregion

#region Enums
enum DamageType { NORMAL, PIERCING, HEAL }
#endregion


func roll() -> DamageInfo:
	var info := DamageInfo.new()
	info.damage = damage
	info.type = type
	if not elements.is_empty():
		info.element = elements[0]
	return info


class DamageInfo:
	var damage := 0
	var is_crit := false
	var type := DamageType.NORMAL
	var element := ElementData.Element.PHYSICAL
