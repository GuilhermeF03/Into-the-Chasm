extends Enemy

@onready var attack_warning: Line2D = $AttackWarning


func _telegraph() -> bool:
	var player := EntityManager.player
	if not is_instance_valid(player):
		return false

	var tunnel_time := animation.get_animation(&"Attack_tunnel").length
	var travel := (player.global_position - global_position).limit_length(data.attack_speed * tunnel_time)
	_face(travel)
	velocity = travel / tunnel_time
	var tunneled := await _play_phase(&"Attack_tunnel")
	velocity = Vector2.ZERO
	if not tunneled:
		return false

	attack_warning.show()
	var completed := await super._telegraph()
	attack_warning.hide()
	return completed


func _perform_attack(_direction: Vector2) -> bool:
	return await _strike()


func _on_hurt(source: Hitbox) -> void:
	attack_warning.hide()
	await super._on_hurt(source)
