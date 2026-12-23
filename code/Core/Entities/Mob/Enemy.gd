class_name Enemy extends CombatEntity

@export var data: EnemyData
@export_group("AI")
## A zero range leaves the enemy idle, as with the training dummy.
@export var attack_range := 0.0
@export var chase_range := 600.0
## Distance in world pixels from the enemy to its lunging hitbox.
@export var strike_offset := 0.0

@onready var attack_timer := get_node_or_null("Attack timer") as Timer
@onready var bt := get_node_or_null("Behaviour Tree") as BTPlayer

var _attacking := false
var _hit_during_attack := false


func _ready() -> void:
	data = data.duplicate() as EnemyData if data else EnemyData.new()
	super._ready()
	if hitbox:
		hitbox.damage_data = data.damage_data
	if bt:
		bt.blackboard.set_var(&"enemy", self)
		bt.blackboard.set_var(&"player", EntityManager.player)
	set_physics_process(attack_range > 0.0)


func _exit_tree() -> void:
	EntityManager.unregister(self)


func _physics_process(_delta: float) -> void:
	if is_knocked_back():
		return

	if _attacking or animation.animation_locked:
		move_and_slide()
		return

	var player := EntityManager.player
	if not is_instance_valid(player) or not player.is_inside_tree():
		_stop()
		return

	var to_player := player.global_position - global_position
	var distance := to_player.length()
	if distance > chase_range:
		_stop()
		return

	var direction := to_player.normalized()
	_face(direction)

	if distance > attack_range:
		animation.play(&"Chase")
		velocity = direction * data.move_speed
		move_and_slide()
	else:
		_stop()
		request_attack(direction)


func _stop() -> void:
	velocity = Vector2.ZERO
	animation.play(&"Idle")


func request_attack(direction: Vector2) -> void:
	if _attacking or not attack_timer or animation.animation_locked or not attack_timer.is_stopped():
		return

	_attacking = true
	_hit_during_attack = false
	if await _play_phase(&"Attack_setup") and await _telegraph():
		direction = _aim_at_player(direction)
		_face(direction)
		if await _perform_attack(direction):
			await _play_phase(&"Attack_cleanup")
	velocity = Vector2.ZERO
	_attacking = false
	attack_timer.start(data.attack_cooldown)


func _telegraph() -> bool:
	return await _play_phase(&"Attack_telegraph")


func _perform_attack(direction: Vector2) -> bool:
	var player := EntityManager.player
	if is_instance_valid(player):
		add_collision_exception_with(player)
	hitbox.position = to_local(global_position + direction * strike_offset)
	velocity = direction * data.attack_speed
	var completed := await _strike()
	velocity = Vector2.ZERO
	if is_instance_valid(player):
		remove_collision_exception_with(player)
	return completed


func _strike() -> bool:
	hitbox.set_deferred("monitoring", true)
	var completed := await _play_phase(&"Attack")
	hitbox.set_deferred("monitoring", false)
	return completed


func _aim_at_player(fallback: Vector2) -> Vector2:
	var player := EntityManager.player
	if is_instance_valid(player):
		var direction := global_position.direction_to(player.global_position)
		if not direction.is_zero_approx():
			return direction
	return fallback


func _face(direction: Vector2) -> void:
	if not is_zero_approx(direction.x):
		sprite.flip_h = direction.x < 0.0


func _play_phase(clip: StringName) -> bool:
	if not animation.has_animation(clip):
		return true
	animation.play(clip)
	return (await animation.animation_finished) == clip


func _on_hit(target: Hurtbox) -> void:
	if not _attacking or _hit_during_attack:
		return
	_hit_during_attack = true
	target.on_hurt.emit(hitbox)


func _on_hurt(source: Hitbox) -> void:
	velocity = Vector2.ZERO
	if hitbox:
		hitbox.set_deferred("monitoring", false)
	if bt:
		bt.blackboard.set_var(&"hit", true)
	await super._on_hurt(source)


func die() -> void:
	for drop in data.get_drops():
		if drop:
			LevelManager.spawn(drop.instantiate(), global_position, true)
	super.die()


func get_data() -> CombatEntityData:
	return data


func update_data(new_data: CombatEntityData) -> void:
	data = new_data as EnemyData
