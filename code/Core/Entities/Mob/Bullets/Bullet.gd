class_name Bullet extends CharacterBody2D

@export var MOVEMENT_SPEED := 50.0
@export var DESPAWN_TIME := 3.0

@onready var player_hitbox: Hitbox = $"Player Hitbox"
@onready var enemy_hitbox: Hitbox = $"Enemy Hitbox"
@onready var sprite: Sprite2D = $Sprite2D
@onready var parry_area: Area2D = $Parry
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var despawn_timer: Timer = $"De-spawn timer"

signal on_destruction(arrow: Bullet)

var direction: Vector2
var _source: CombatEntity
var _reflected := false
var _destroyed := false


func setup(source: CombatEntity, damage: DamageData, heading: Vector2, speed: float) -> void:
	_source = source
	direction = heading
	MOVEMENT_SPEED = speed
	for child: Hitbox in [$"Player Hitbox", $"Enemy Hitbox"]:
		child.combat_entity = source
		child.damage_data = damage


func _ready() -> void:
	if _source:
		add_collision_exception_with(_source)
	if is_instance_valid(EntityManager.player):
		add_collision_exception_with(EntityManager.player)

	parry_area.area_entered.connect(on_parry)
	player_hitbox.on_hit.connect(_on_hit.bind(player_hitbox))
	enemy_hitbox.on_hit.connect(_on_hit.bind(enemy_hitbox))
	despawn_timer.timeout.connect(on_destroy)


func _physics_process(delta: float) -> void:
	if move_and_collide(velocity * delta):
		on_destroy()


func fly() -> void:
	animation_player.play(&"Fly")
	despawn_timer.start(DESPAWN_TIME)
	global_rotation = direction.angle()
	velocity = direction * MOVEMENT_SPEED
	player_hitbox.set_deferred("monitoring", true)


func reset() -> void:
	velocity = Vector2.ZERO
	_destroyed = false
	_reflected = false
	player_hitbox.set_deferred("monitoring", false)
	enemy_hitbox.set_deferred("monitoring", false)
	despawn_timer.stop()


func on_parry(_area: Area2D) -> void:
	if _reflected or _destroyed:
		return
	_reflected = true
	velocity = -direction * MOVEMENT_SPEED
	player_hitbox.set_deferred("monitoring", false)
	enemy_hitbox.set_deferred("monitoring", true)
	global_rotation = velocity.angle()


func _on_hit(target: Hurtbox, hitbox: Hitbox) -> void:
	if not _destroyed:
		target.on_hurt.emit(hitbox)
		on_destroy()


func on_destroy() -> void:
	if _destroyed:
		return
	_destroyed = true
	if on_destruction.has_connections():
		on_destruction.emit(self)
	else:
		queue_free()
