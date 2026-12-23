@tool
class_name Hurtbox extends Area2D

#region Signals
signal on_hurt(hitbox: Hitbox)
#endregion

#region Data
@export var combat_entity: CombatEntity:
	set(value):
		combat_entity = value
		if Engine.is_editor_hint():
			update_configuration_warnings()

var combat_entity_data: CombatEntityData
#endregion

#region Builtins
func _enter_tree() -> void:
	if Engine.is_editor_hint():
		update_configuration_warnings()


func _ready() -> void:
	if Engine.is_editor_hint(): return

	var entity := _resolve_combat_entity()
	assert(
		entity != null,
		"%s requires a CombatEntity parent or @export assignment." % name
	)
	if entity == null: return

	combat_entity = entity
	area_entered.connect(_on_area_entered)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and Engine.is_editor_hint():
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var _combat_entity = _resolve_combat_entity()
	if _combat_entity == null:
		warnings.append("Hurtbox requires a CombatEntity parent node or an assigned combat_entity export.")
	elif _combat_entity.get_data() == null:
		warnings.append("Hurtbox requires valid CombatEntityData data.")

	return warnings


func _resolve_combat_entity() -> CombatEntity:
	if combat_entity != null:
		return combat_entity
	return get_parent() as CombatEntity


func _on_area_entered(area: Area2D) -> void:
	var hitbox := area as Hitbox
	assert(hitbox != null, "Area is of invalid type %s" % area.get_class())
	if hitbox == null: return
	on_hurt.emit(hitbox)
#endregion
