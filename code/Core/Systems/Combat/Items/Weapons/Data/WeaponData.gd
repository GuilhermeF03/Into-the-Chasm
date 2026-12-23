class_name WeaponData extends ItemData

#region Data
@export_group("Data")
enum WEAPON_TYPE{ CLOSE_COMBAT, RANGED }
@export var weapon_type : WEAPON_TYPE
@export var equipped_scene: PackedScene

@export_subgroup("Damage")
@export var damage_data : DamageData
@export_range(0.05, 0.7) var attack_cooldown : float = 0.15
@export var special_attack_effect : PackedScene
#endregion
