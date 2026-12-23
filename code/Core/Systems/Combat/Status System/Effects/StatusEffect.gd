@tool
@abstract
class_name StatusEffect extends Node2D

#region Data
@export_group("Data")
@export var element: ElementData.Element = ElementData.Element.PHYSICAL

@export var status: Status:
	set(value):
		status = value
		if Engine.is_editor_hint(): update_configuration_warnings()
#endregion

#region builtins
func _enter_tree() -> void:
	if Engine.is_editor_hint(): update_configuration_warnings()

func _ready() -> void:
	if Engine.is_editor_hint(): return

	var parent_status := _resolve_status()
	assert(parent_status != null, "%s requires a Status parent or @export assignment." % name)
	if parent_status == null: return

	status = parent_status


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and Engine.is_editor_hint():
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if _resolve_status() == null:
		warnings.append("StatusEffect requires a Status parent node or an assigned status export.")
	return warnings
#endregion

#region helpers
func _resolve_status() -> Status:
	if status != null: return status
	return get_parent() as Status
#endregion

#region behavior
@abstract
func apply(entity: CombatEntity) -> void
#endregion
