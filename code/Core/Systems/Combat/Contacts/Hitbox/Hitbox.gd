@tool
class_name Hitbox extends Area2D

#region Data
var damage_data: DamageData

@export_group("Config")
@export var combat_entity: CombatEntity:
	set(value):
		combat_entity = value
		if Engine.is_editor_hint(): update_configuration_warnings()
#endregion

#region Signals
@export_group("Signals")
signal on_hit(other: Hurtbox)
#endregion


#region Builtins
func _enter_tree() -> void:
	if Engine.is_editor_hint(): update_configuration_warnings()


func _ready() -> void:
	if Engine.is_editor_hint(): return

	var entity := _resolve_combat_entity()
	assert(entity != null, "%s requires a CombatEntity parent or @export assignment." % name)
	if entity == null: return

	combat_entity = entity
	if not damage_data:
		damage_data = entity.damage_data
	monitoring = false
	area_entered.connect(_on_hit)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and Engine.is_editor_hint():
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var entity = _resolve_combat_entity()
	if entity == null:
		warnings.append("CombatHitbox requires a CombatEntity parent node or an assigned combat_entity export.")
	elif entity.damage_data == null:
		warnings.append("CombatHitbox requires valid DamageData data.")
	return warnings


func _resolve_combat_entity() -> CombatEntity:
	if combat_entity != null:
		return combat_entity
	var ancestor := get_parent()
	while ancestor and not ancestor is CombatEntity:
		ancestor = ancestor.get_parent()
	return ancestor as CombatEntity


func _on_hit(other: Area2D) -> void:
	var hurtbox := other as Hurtbox
	assert(hurtbox != null, "Invalid type for area: %s" % other.get_class())
	if hurtbox == null: return
	on_hit.emit(hurtbox)
#endregion
