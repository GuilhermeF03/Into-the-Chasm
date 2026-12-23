class_name UsableWeapon extends UsableItem

signal attack_landed

@onready var hitbox: Hitbox = $Hitbox

var data: WeaponData
var _special_attack_effect: WeaponEffect
var _targets_hit: Array[Hurtbox] = []
var _charge_available := false


func _enter_tree() -> void:
	$Hitbox.damage_data = data.damage_data


func _ready() -> void:
	if not sprite.texture:
		sprite.texture = data.texture
	hitbox.on_hit.connect(_on_hit)

	if data.special_attack_effect:
		_special_attack_effect = data.special_attack_effect.instantiate()
		add_child(_special_attack_effect)
	_play_idle()


func _do_work() -> void:
	_targets_hit.clear()
	_charge_available = true
	set_hitbox_active(true)
	if anim_player.has_animation(&"attack"):
		var duration := anim_player.get_animation(&"attack").length
		anim_player.play(&"attack", -1.0, duration / data.attack_cooldown)
		anim_player.advance(0.0)
		await anim_player.animation_finished
	else:
		await get_tree().create_timer(data.attack_cooldown, false).timeout
	_charge_available = false
	set_hitbox_active(false)
	_play_idle()


func has_special_attack() -> bool:
	return is_instance_valid(_special_attack_effect) or anim_player.has_animation(&"special")


func special_attack() -> void:
	_targets_hit.clear()
	can_use.emit(false)
	if _special_attack_effect:
		await _special_attack_effect.apply(hitbox.combat_entity)
	else:
		anim_player.play(&"special")
		anim_player.advance(0.0)
		await anim_player.animation_finished
	set_hitbox_active(false)
	_play_idle()
	can_use.emit(true)


func set_hitbox_active(active: bool) -> void:
	hitbox.set_deferred("monitoring", active)


func _on_hit(target: Hurtbox) -> void:
	if _targets_hit.has(target):
		return
	_targets_hit.append(target)
	target.on_hurt.emit(hitbox)
	if _charge_available:
		_charge_available = false
		attack_landed.emit()


func _play_idle() -> void:
	if anim_player.has_animation(&"idle"):
		anim_player.play(&"idle")
		anim_player.advance(0.0)
