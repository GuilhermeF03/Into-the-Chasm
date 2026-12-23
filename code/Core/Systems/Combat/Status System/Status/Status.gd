@tool
class_name Status extends Node

#region Data
@export_group("Data")
@export var data: StatusData:
	set(value):
		data = value
		if Engine.is_editor_hint(): update_configuration_warnings()

@export var status_controller: StatusController:
	set(value):
		status_controller = value
		if Engine.is_editor_hint(): update_configuration_warnings()

var effects: Array[StatusEffect] = []
#endregion

#region State
var ttl: int:
	set(value):
		ttl = value
		if Engine.is_editor_hint(): return
		if ttl <= 0: _expire()
#endregion

#region Signals
signal applied(status: Status)
signal expired(status: Status)
#endregion

#region builtins
func _enter_tree() -> void:
	if Engine.is_editor_hint(): update_configuration_warnings()

func _ready() -> void:
	if Engine.is_editor_hint(): return

	var controller := _resolve_status_controller()
	assert(controller != null, "%s requires a StatusController parent or @export assignment." % name)
	if controller == null: return

	status_controller = controller
	effects.clear()
	for child in get_children():
		var effect := child as StatusEffect
		if effect != null: effects.append(effect)

	if data != null: ttl = data.lifetime_ticks


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and Engine.is_editor_hint():
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if _resolve_status_controller() == null:
		warnings.append("Status requires a StatusController parent node or an assigned status_controller export.")
	if data == null:
		warnings.append("Status has no StatusData assigned.")
	return warnings
#endregion

#region helpers
func _resolve_status_controller() -> StatusController:
	if status_controller != null:
		return status_controller
	return get_parent() as StatusController


func _expire() -> void:
	expired.emit(self)
	var controller := _resolve_status_controller()
	if controller == null: return
	controller.disable_status(self)
#endregion

#region behavior
func apply(entity: CombatEntity) -> void:
	for effect in effects:
		effect.apply(entity)

	applied.emit(self)
#endregion
