@icon("res://addons/at-icons/node/boxing_glove.svg")
class_name KnockbackController extends Node

var _push: Tween
var _traveled := 0.0


func is_active() -> bool:
	return _push != null and _push.is_running()


func apply_knockback(entity: CombatEntity, distance: float, direction: Vector2, duration: float) -> void:
	if distance <= 0.0 or duration <= 0.0 or direction.is_zero_approx():
		return
	if _push:
		_push.kill()
	_traveled = 0.0
	entity.velocity = Vector2.ZERO
	_push = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_push.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_push.tween_method(_move_body.bind(entity, direction.normalized()), 0.0, distance, duration)


func _move_body(traveled: float, entity: CombatEntity, direction: Vector2) -> void:
	var motion := direction * (traveled - _traveled)
	_traveled = traveled
	if entity.move_and_collide(motion):
		_push.kill()
