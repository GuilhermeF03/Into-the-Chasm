@tool
class_name StatusData extends Resource

#region Nodes
@export_group("Nodes")
@export var packed_status: PackedScene:
	set(value):
		packed_status = value
		if Engine.is_editor_hint() and packed_status != null and not _has_status_root(packed_status):
			push_warning("StatusData '%s': '%s' may not have a Status root." % [status_name, packed_status.resource_path])
#endregion

#region Data
@export_group("Data")
@export_subgroup("Core")
@export var status_name: StringName

@export_subgroup("Ticks")
@export_range(1, 9999) var lifetime_ticks: int = 1
@export_range(1, 9999) var apply_every_ticks: int = 1
#endregion


func instantiate_status() -> Status:
	if packed_status == null:
		push_error("StatusData '%s' has no packed_status." % status_name)
		return null

	var node := packed_status.instantiate()
	var status := node as Status
	if status == null:
		push_error("StatusData '%s': expected Status root, got %s." % [status_name, node.get_class()])
		node.queue_free()
		return null

	status.data = self
	return status


func _has_status_root(scene: PackedScene) -> bool:
	var state := scene.get_state()
	if state.get_node_count() == 0:
		return false
	if ClassDB.is_parent_class(state.get_node_type(0), "Status"):
		return true

	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == &"script":
			var script := state.get_node_property_value(0, i) as Script
			return script != null and script.resource_path.ends_with("status.gd") # or check via a shared helper
	return false
