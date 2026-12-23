extends WeaponEffect

@export var throw_distance := 500.0
@export var throw_time := 0.45
@export var return_time := 0.35

@onready var weapon: UsableWeapon = get_parent()

var _home: Transform2D
var _flight: Tween
var _returning := false


func apply(_entity: CombatEntity) -> void:
	weapon.anim_player.play(&"special_begin")
	await weapon.anim_player.animation_finished

	_home = weapon.transform
	var launch := weapon.global_transform
	weapon.top_level = true
	weapon.global_transform = launch
	weapon.reset_physics_interpolation()
	weapon.anim_player.play(&"special")
	weapon.hitbox.on_hit.connect(_return_to_holder)
	weapon.set_hitbox_active(true)

	var destination := launch.origin + launch.x.normalized() * throw_distance
	_flight = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flight.tween_property(weapon, "global_position", destination, throw_time)
	_flight.finished.connect(_return_to_holder)
	await finished


func _return_to_holder(_target: Hurtbox = null) -> void:
	if _returning:
		return
	_returning = true
	weapon.hitbox.on_hit.disconnect(_return_to_holder)
	weapon.set_hitbox_active(false)
	_flight.kill()

	var origin := weapon.global_position
	var flight_back := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	flight_back.tween_method(_move_toward_holder.bind(origin), 0.0, 1.0, return_time)
	await flight_back.finished

	weapon.top_level = false
	weapon.transform = _home
	weapon.reset_physics_interpolation()
	weapon.anim_player.play(&"special_end")
	await weapon.anim_player.animation_finished
	_returning = false
	finished.emit()


func _move_toward_holder(weight: float, origin: Vector2) -> void:
	var holder := weapon.get_parent() as Node2D
	weapon.global_position = origin.lerp(holder.to_global(_home.origin), weight)
