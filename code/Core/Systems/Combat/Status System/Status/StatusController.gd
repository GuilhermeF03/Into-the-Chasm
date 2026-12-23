@tool
@icon("res://addons/at-icons/node2d/fire.svg")
class_name StatusController extends Node2D

#region Constants
@export_group("Constants")
@export_range(0.1, 10.0) var TIME_TO_TICK: float = 1.0
#endregion

#region Nodes
@export_group("Nodes")
@export var combat_entity: CombatEntity:
	set(value):
		combat_entity = value
		if Engine.is_editor_hint(): update_configuration_warnings()

@onready var tick_timer: Timer = $TickTimer
#endregion

#region Signals
signal status_applied(status: Status)
signal status_disabled(status: Status)
#endregion

#region Data
var statuses: Dictionary[StringName, Status] = {}
#endregion

#region builtins
func _enter_tree() -> void:
	if Engine.is_editor_hint(): update_configuration_warnings()

func _ready() -> void:
	if Engine.is_editor_hint(): return

	var entity := _resolve_combat_entity()
	assert(entity != null, "%s requires a CombatEntity parent or @export assignment." % name)
	if entity == null:
		return

	combat_entity = entity

	tick_timer.timeout.connect(process_statuses)
	tick_timer.start(TIME_TO_TICK)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and Engine.is_editor_hint():
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if _resolve_combat_entity() == null:
		warnings.append("StatusController requires a CombatEntity parent node or an assigned combat_entity export.")
	return warnings
#endregion

#region helpers
func _resolve_combat_entity() -> CombatEntity:
	if combat_entity != null:
		return combat_entity
	return get_parent() as CombatEntity
#endregion

#region signal handlers
func process_statuses() -> void:
	for status: Status in statuses.values():
		var tick := status.data.lifetime_ticks - status.ttl + 1
		if tick % status.data.apply_every_ticks == 0:
			status.apply(combat_entity)
			status_applied.emit(status)
		status.ttl -= 1
#endregion

#region API
func add_status(data: StatusData) -> void:
	var key := data.status_name
	var entry: Status = statuses.get(key)

	if entry == null:
		entry = data.instantiate_status()
		if entry == null:
			return
		add_child(entry)
		statuses[key] = entry
	entry.ttl = data.lifetime_ticks


func disable_status(status: Status) -> void:
	statuses.erase(status.data.status_name)
	status_disabled.emit(status)
	status.queue_free()
#endregion
