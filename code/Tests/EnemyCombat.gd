extends Node2D

const PLAYER := preload("res://Core/Entities/Player/Player.tscn")
const SWORD := preload("res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Data] Standard Sword.tres")
const DRIFTSKIN := preload("res://Core/Entities/Mob/Copper Paths/Driftskin/[Enemy] Driftskin.tscn")
const RIFTSCALE := preload("res://Core/Entities/Mob/Copper Paths/Riftscale/Riftscale.tscn")
const DRILLWING := preload("res://Core/Entities/Mob/Copper Paths/Drillwing/Drillwing.tscn")


func _ready() -> void:
	get_tree().create_timer(20.0).timeout.connect(func(): get_tree().quit(1))
	call_deferred("_run")


func _run() -> void:
	var player := PLAYER.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.data.can_be_knocked = false
	if not InventoryManager.set_weapon(SWORD):
		push_error("Could not equip the sword for enemy hit checks")
		get_tree().quit(1)
		return

	for scene: PackedScene in [DRIFTSKIN, RIFTSCALE, DRILLWING]:
		if not await _verify_enemy(scene, player):
			get_tree().quit(1)
			return
	if not await _verify_burrow_dodge(player):
		get_tree().quit(1)
		return
	if not await _verify_knockback(player):
		get_tree().quit(1)
		return
	get_tree().quit()


func _verify_enemy(scene: PackedScene, player: Player) -> bool:
	var enemy := scene.instantiate() as Enemy
	var enemy_name := enemy.name
	enemy.position = Vector2(360, 0)
	add_child(enemy)
	var start := enemy.position
	var player_hp := player.data.curr_hp
	var clips: Array[StringName] = []
	var attack_frames: Dictionary[int, bool] = {}
	var arrow_flew := false
	var tunnel_start := Vector2.INF
	var warned_at := Vector2.INF
	var attack_tick := -1
	var hit_tick := -1
	enemy.animation.animation_started.connect(func(clip: StringName): clips.append(clip))

	for tick in range(330):
		await get_tree().physics_frame
		var clip := enemy.animation.current_animation
		if attack_tick == -1 and clip in [&"Attack_setup", &"Attack"]:
			attack_tick = tick
		if hit_tick == -1 and player.data.curr_hp < player_hp:
			hit_tick = tick
		if clip == &"Attack":
			attack_frames[enemy.sprite.frame] = true
			if warned_at != Vector2.INF:
				assert(enemy.position.is_equal_approx(warned_at), "The burrow strike should stay on its warning")
		if clip == &"Attack_tunnel" and tunnel_start == Vector2.INF:
			tunnel_start = enemy.position
		if clip == &"Attack_telegraph" and enemy.get_node("AttackWarning").visible:
			warned_at = enemy.position
			assert(player.data.curr_hp == player_hp, "The burrow warning must give the player time to move")
		for child in get_children():
			if child is DriftskinArrow:
				arrow_flew = arrow_flew or (
					child.velocity.length() >= 1000.0 and child.global_scale.x > 2.0
					and child.sprite.global_scale.x >= 4.4 and child.sprite.global_scale.y >= 5.4
					and child.animation_player.current_animation == &"Fly"
				)
		if not enemy.attack_timer.is_stopped() and player.data.curr_hp < player_hp:
			break

	var expected: Array[StringName] = [&"Chase", &"Attack"]
	if enemy is not Driftskin:
		expected = [&"Chase", &"Attack_setup"]
		if scene == RIFTSCALE:
			expected.append_array([&"Attack_tunnel", &"Attack_telegraph"])
		expected.append_array([&"Attack", &"Attack_cleanup"])

	var next_clip := 0
	for clip in clips:
		if next_clip < expected.size() and clip == expected[next_clip]:
			next_clip += 1

	if position.distance_to(enemy.position) >= start.length():
		push_error("%s did not approach the player" % enemy_name)
		return false
	if next_clip != expected.size() or attack_frames.size() < 2 or enemy.attack_timer.is_stopped():
		push_error("%s did not finish its animated attack. Clips: %s, frames: %s" % [enemy_name, clips, attack_frames.keys()])
		return false
	if player.data.curr_hp != player_hp - 1 or (scene == DRIFTSKIN and not arrow_flew):
		push_error("%s did not hit exactly once. HP: %s -> %s, arrow flew: %s" % [enemy_name, player_hp, player.data.curr_hp, arrow_flew])
		return false
	assert(hit_tick - attack_tick < 48, "The attack should hit within 0.8 seconds of its windup")
	if scene == DRILLWING:
		assert(enemy.position.x < player.position.x, "Drillwing should dive past the player")
	if scene == RIFTSCALE:
		assert(warned_at != Vector2.INF and tunnel_start.distance_to(warned_at) > 85.0)

	enemy.set_physics_process(false)
	var weapon := player.weapon.handled_weapon
	enemy.global_position = weapon.hitbox.global_position
	enemy.reset_physics_interpolation()
	var enemy_hp := enemy.data.curr_hp
	player.weapon.try_attack()
	await weapon.can_use
	if enemy.data.curr_hp != enemy_hp - 1 or &"hit" not in clips:
		push_error("%s did not take sword damage and play its hit animation" % enemy_name)
		return false

	print("PASS: %s spawned, chased, animated %s, hit the player, and reacted to a sword hit" % [enemy_name, expected])
	enemy.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	player.data.curr_hp = player_hp
	return true


func _verify_burrow_dodge(player: Player) -> bool:
	var enemy := RIFTSCALE.instantiate() as Enemy
	enemy.position = Vector2(170, 0)
	add_child(enemy)
	var warning := enemy.get_node("AttackWarning") as Line2D
	for tick in range(90):
		if warning.visible:
			break
		await get_tree().physics_frame
	assert(warning.visible)

	var hp := player.data.curr_hp
	player.set_physics_process(true)
	player.movement.try_dodge(Vector2.DOWN)
	for tick in range(90):
		if not enemy.attack_timer.is_stopped():
			break
		await get_tree().physics_frame
	assert(not enemy.attack_timer.is_stopped() and player.data.curr_hp == hp)
	player.set_physics_process(false)
	player.global_position = Vector2.ZERO
	player.reset_physics_interpolation()
	enemy.queue_free()
	await get_tree().process_frame
	print("PASS: a dodge out of Riftscale's warning avoids its eruption")
	return true


func _verify_knockback(player: Player) -> bool:
	var attacker := DRILLWING.instantiate() as Enemy
	attacker.position = Vector2(-150, 0)
	add_child(attacker)
	attacker.set_physics_process(false)
	player.data.can_be_knocked = true
	player.data.curr_hp = 10
	var origin := player.global_position

	player.hurtbox.on_hurt.emit(attacker.hitbox)
	assert(player.is_knocked_back())
	for tick in range(10):
		await get_tree().physics_frame
	var displacement := player.global_position - origin
	assert(displacement.distance_to(Vector2(player.data.knockback_force, 0)) < 0.1)
	assert(not player.is_knocked_back(), "Knockback should finish within ten physics ticks")

	var wall := StaticBody2D.new()
	wall.collision_layer = 64
	wall.position = player.position + Vector2(42, 0)
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(8, 100)
	collider.shape = shape
	wall.add_child(collider)
	add_child(wall)
	await get_tree().physics_frame

	var start := player.global_position
	player.hurtbox.on_hurt.emit(attacker.hitbox)
	for tick in range(10):
		await get_tree().physics_frame
	assert(player.global_position.x > start.x and player.global_position.x < wall.global_position.x)
	assert(not player.is_knocked_back(), "A wall should stop the shove")

	wall.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.hurtbox.on_hurt.emit(attacker.hitbox)
	for tick in range(2):
		await get_tree().physics_frame
	start = player.global_position
	attacker.global_position = start + Vector2(150, 0)
	player.hurtbox.on_hurt.emit(attacker.hitbox)
	for tick in range(10):
		await get_tree().physics_frame
	assert((player.global_position - start).distance_to(Vector2(-player.data.knockback_force, 0)) < 0.1)
	assert(not player.is_knocked_back())

	start = player.global_position
	player.set_physics_process(true)
	Input.action_press(&"move_up")
	for tick in range(3):
		await get_tree().physics_frame
	Input.action_release(&"move_up")
	assert(player.global_position.y < start.y, "Movement should resume as soon as the shove ends")
	print("PASS: knockback pushes away briefly, stops at walls, replaces an earlier shove, and returns movement")
	return true
