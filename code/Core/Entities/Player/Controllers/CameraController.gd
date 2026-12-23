extends Camera2D
class_name CameraController

const MAX_AIM_LEAD := 84.0
const MAX_LEAD := 128.0

@export_range(0.0, 0.3, 0.01) var movement_lead_time := 0.14
@export_range(0.0, 0.4, 0.01) var aim_lead_scale := 0.18
@export_range(1.0, 30.0) var lead_response := 14.0

signal flip_x(value: bool)
signal flip_y(value: bool)


func handle_camera(move_velocity: Vector2, delta: float) -> void:
	var mouse_offset := get_viewport().get_mouse_position() - get_viewport_rect().get_center()
	var aim_lead := (mouse_offset / zoom * aim_lead_scale).limit_length(MAX_AIM_LEAD)
	var target_lead := (move_velocity * movement_lead_time + aim_lead).limit_length(MAX_LEAD)
	offset = offset.lerp(target_lead, 1.0 - exp(-lead_response * delta))

	var aim := get_global_mouse_position() - global_position
	flip_x.emit(aim.x < 0.0)
	flip_y.emit(aim.y < 0.0)


func snap_to_player() -> void:
	offset = Vector2.ZERO
	reset_physics_interpolation()
	force_update_scroll()
