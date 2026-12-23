class_name Driftskin extends Enemy

const ARROW := preload("res://Core/Entities/Mob/Copper Paths/Driftskin/Arrow/Driftskin Arrow.tscn")


func _perform_attack(direction: Vector2) -> bool:
	animation.play(&"Attack")
	await get_tree().create_timer(0.18, false).timeout
	if animation.current_animation != &"Attack" or animation.animation_locked:
		return false

	direction = _aim_at_player(direction)
	_face(direction)
	var arrow := ARROW.instantiate() as Bullet
	arrow.setup(self, data.damage_data, direction, data.attack_speed)
	get_parent().add_child(arrow)
	arrow.global_position = global_position + direction * 36.0
	arrow.fly()
	arrow.reset_physics_interpolation()
	return (await animation.animation_finished) == &"Attack"
