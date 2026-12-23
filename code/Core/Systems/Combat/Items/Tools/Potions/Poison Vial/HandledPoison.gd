extends ToolEffect

const POISON_POOL := preload("res://Core/Systems/Combat/Status System/Sources/AoE/Poison/PoisonAoE.tscn")
const SOLID_LAYER := 1 << 6
const ENEMY_HURTBOX_LAYER := 1 << 5
const ENEMY_HIT_RADIUS := 20.0
const IMPACT_CLEARANCE := 4.0

@export var throw_speed := 350.0
@export var max_distance := 1000.0

@onready var animation: AnimationPlayer = $Player

var _flight: Tween
var _flight_ray := PhysicsRayQueryParameters2D.new()
var _enemy_sweep := PhysicsShapeQueryParameters2D.new()
var _throw_origin: Vector2
var _burst_started := false
var _pending_pool: StatusAoE


func _init() -> void:
	_flight_ray.collision_mask = SOLID_LAYER
	_flight_ray.hit_from_inside = true
	var circle := CircleShape2D.new()
	circle.radius = ENEMY_HIT_RADIUS
	_enemy_sweep.shape = circle
	_enemy_sweep.collision_mask = ENEMY_HURTBOX_LAYER
	_enemy_sweep.collide_with_bodies = false
	_enemy_sweep.collide_with_areas = true


func preview_landing(entity: CombatEntity) -> Vector2:
	var origin := entity.global_position
	var target := _aim_target(entity)
	_flight_ray.exclude = [entity.get_rid()]
	var impact := _find_impact(entity.get_world_2d().direct_space_state, origin, target, origin)
	return target if impact == Vector2.INF else impact


func preview_spread(entity: CombatEntity, landing: Vector2) -> Array[PackedVector2Array]:
	if not _pending_pool:
		_pending_pool = POISON_POOL.instantiate() as StatusAoE
	var parent := entity.get_parent() as Node2D
	var parent_transform := parent.global_transform if parent else Transform2D.IDENTITY
	return _pending_pool.preview_footprints(entity.get_world_2d().direct_space_state, landing, parent_transform)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _pending_pool:
		_pending_pool.free()


func apply(entity: CombatEntity) -> bool:
	if not entity or not entity.is_inside_tree():
		return false

	entity.get_parent().add_child(self)
	global_position = entity.global_position
	reset_physics_interpolation()
	_throw_origin = global_position
	_flight_ray.exclude = [entity.get_rid()]

	var target := _aim_target(entity)
	var duration := minf(global_position.distance_to(target) / throw_speed, 2.0)
	animation.play("idle")
	_flight = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_flight.tween_method(_move_vial, global_position, target, duration)
	_flight.finished.connect(_burst)
	return true


func _aim_target(entity: CombatEntity) -> Vector2:
	var origin := entity.global_position
	return origin + (entity.get_global_mouse_position() - origin).limit_length(max_distance)


func _move_vial(next_position: Vector2) -> void:
	var impact := _find_impact(get_world_2d().direct_space_state, global_position, next_position, _throw_origin)
	if impact == Vector2.INF:
		global_position = next_position
		return

	global_position = impact
	reset_physics_interpolation()
	_burst()


func _find_impact(space: PhysicsDirectSpaceState2D, start: Vector2, target: Vector2, origin: Vector2) -> Vector2:
	_flight_ray.from = start
	_flight_ray.to = target
	var hit := space.intersect_ray(_flight_ray)
	if not hit.is_empty() and hit.normal == Vector2.ZERO and start != origin:
		# A door can close around the vial between flight steps.
		_flight_ray.from = origin
		hit = space.intersect_ray(_flight_ray)
		return start if hit.is_empty() else hit.position + hit.normal * IMPACT_CLEARANCE

	var sweep_end: Vector2 = target if hit.is_empty() else hit.position
	var enemy_impact := _find_enemy_impact(space, start, sweep_end)
	if enemy_impact != Vector2.INF:
		return enemy_impact
	return Vector2.INF if hit.is_empty() else hit.position + hit.normal * IMPACT_CLEARANCE


func _find_enemy_impact(space: PhysicsDirectSpaceState2D, start: Vector2, target: Vector2) -> Vector2:
	_enemy_sweep.transform = Transform2D(0.0, start)
	_enemy_sweep.motion = Vector2.ZERO
	if not space.intersect_shape(_enemy_sweep, 1).is_empty():
		return start

	_enemy_sweep.motion = target - start
	var contact := space.cast_motion(_enemy_sweep)
	if contact[0] == 1.0:
		return Vector2.INF

	# Refine the contact so the full preview and short flight steps agree.
	var safe_position := start.lerp(target, contact[0])
	var contact_position := start.lerp(target, contact[1])
	_enemy_sweep.transform = Transform2D(0.0, safe_position)
	_enemy_sweep.motion = contact_position - safe_position
	return safe_position.lerp(contact_position, space.cast_motion(_enemy_sweep)[1])


func _burst() -> void:
	if _burst_started:
		return
	_burst_started = true
	_flight.kill()
	animation.play("use")
	await animation.animation_finished

	var pool := _pending_pool if _pending_pool else POISON_POOL.instantiate() as StatusAoE
	_pending_pool = null
	get_parent().add_child(pool)
	pool.global_position = global_position
	pool.reset_physics_interpolation()
	queue_free()
