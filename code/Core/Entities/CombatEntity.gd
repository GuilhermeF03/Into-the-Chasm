@abstract
class_name CombatEntity extends CharacterBody2D

const HIT_SHADER := preload("res://Core/Systems/Combat/Contacts/Hurtbox/Shader/hit_shader.gdshader")
const HEAL_FLASH := Color(1.0, 0.08, 0.16)

var _status_flash: Tween

#region Nodes
@export_group("Nodes")

@export_subgroup("Combat")
var hurtbox : Hurtbox
var hitbox : Hitbox
var knockback_controller : KnockbackController
var status_controller : StatusController

@export_subgroup("Misc")
var animation : AnimationController
var sprite : Sprite2D

@export_subgroup("Movement")
var movement : MovementController
#endregion

#region Signals
@export_group("Signals")
signal on_damaged(
	info : DamageData.DamageInfo,
	direction: Vector2,
	this: CombatEntity
)

signal on_healed(amount: int, this: CombatEntity)

signal on_armor_damaged(
	info : DamageData.DamageInfo,
	direction: Vector2,
	this: CombatEntity
)
signal on_armor_broken()

signal on_died()

signal on_hp_changed(new_hp : int)
signal on_armor_changed(new_armor : int)
#endregion

#region Data
@export_group("Data")

@export_subgroup("Combat")
@export var damage_data : DamageData
#endregion

#region Runtime Data
# hp, armor

#region builtins
func _ready() -> void:
	var entity_data : CombatEntityData = EntityManager.fetch(self)
	# NO DATA - REGISTER ENTITY
	if entity_data == null:
		entity_data = get_data()
		EntityManager.register(self, entity_data)
	if entity_data.curr_hp < 0:
		entity_data.curr_hp = entity_data.max_hp
	if entity_data.curr_armor < 0:
		entity_data.curr_armor = entity_data.max_armor
	
	update_data(entity_data)
	
	hurtbox = get_node_or_null("Hurtbox")
	if hurtbox != null:
		hurtbox.combat_entity_data = entity_data
		hurtbox.on_hurt.connect(_on_hurt)
		
	hitbox = get_node_or_null("Hitbox")
	if hitbox != null:
		hitbox.damage_data = damage_data
		hitbox.on_hit.connect(_on_hit)
	
	movement = get_node_or_null("Movement")
	if movement != null:
		movement.body = self
		movement.move_speed = entity_data.move_speed
		
	status_controller = get_node_or_null("Status")
	if status_controller != null:
		status_controller.status_applied.connect(_on_status_dealt)
		
	knockback_controller = get_node_or_null("Knockback")
	animation = get_node_or_null("Animation")
	
	sprite = get_node_or_null("Sprite")
	if sprite != null:
		sprite.frame = 0 # Idle
		var material := sprite.material as ShaderMaterial
		if material and material.shader == HIT_SHADER and not material.resource_local_to_scene:
			sprite.material = material.duplicate()
#endregion

#region Combat - signal handlers
func _on_hurt(attacker_hitbox: Hitbox) -> void:
	# Apply damage and play hit animation
	await apply_damage_from_hitbox(attacker_hitbox)


func _on_hit(_other : Hurtbox):
	pass


func _on_status_dealt(_status: Status) -> void:
	if animation and animation.has_animation("deal_status"):
		await animation.play_animation("deal_status", true)
#endregion

#region Combat

func apply_damage_from_hitbox(attacker_hitbox: Hitbox) -> void:
	var info := CombatManager.resolve_attack(attacker_hitbox, hurtbox)
	
	if info.type == DamageData.DamageType.HEAL:
		await heal(info.damage)
		return
	elif info.type == DamageData.DamageType.NORMAL:
		var origin := attacker_hitbox.global_position
		var attacker := attacker_hitbox.combat_entity
		if is_instance_valid(attacker) and attacker.is_ancestor_of(attacker_hitbox):
			origin = attacker.global_position
		await apply_damage(info, origin)


func apply_damage(
	info: DamageData.DamageInfo,
	origin_pos: Vector2 = Vector2.INF
) -> void:
	if is_queued_for_deletion():
		return

	var remaining := info.damage
	var armor_absorbed := false

	var _data = EntityManager.fetch(self)
	var hp = _data.curr_hp
	var armor = _data.curr_armor
	var dir := Vector2.ZERO if origin_pos == Vector2.INF else global_position.direction_to(origin_pos)

	# 1. Armor absorbs first
	if armor > 0 and remaining > 0:
		armor_absorbed = true
		var absorbed = min(armor, remaining)
		armor -= absorbed
		remaining -= absorbed

		var _armor_damage_info = info
		_armor_damage_info.damage = absorbed
		on_armor_damaged.emit(_armor_damage_info, dir, self)
		if armor <= 0:
			on_armor_broken.emit()

	# 2. HP takes leftover damage
	if remaining > 0:
		hp -= remaining
		var _damage_info = info
		_damage_info.damage = remaining
		_damage_info.is_crit = info.is_crit and not armor_absorbed
		on_damaged.emit(_damage_info, dir, self)

	if remaining > 0 or armor_absorbed:
		apply_knockback(-dir, remaining <= 0)

	# 3. Update HP/armor signals
	if hp != _data.curr_hp:
		on_hp_changed.emit(hp)
	if armor != _data.curr_armor:
		on_armor_changed.emit(armor)

	_data.curr_hp = hp
	_data.curr_armor = armor

	# 4. Play unskippable hit animation
	await animation.play_animation("hit", true)
	if is_queued_for_deletion():
		return

	# 5. Death / data persistence
	if hp <= 0 and _data.max_hp > 0:
		die()
	else:
		update_data(_data)
		EntityManager.update(self, _data)


func heal(amount: int) -> int:
	var entity_data := get_data()
	if amount <= 0 or not entity_data:
		return 0
	var healed := mini(amount, entity_data.max_hp - entity_data.curr_hp)
	if healed <= 0:
		return 0
	entity_data.curr_hp += healed
	flash_status(HEAL_FLASH)
	on_hp_changed.emit(entity_data.curr_hp)
	on_healed.emit(healed, self)
	return healed


func flash_status(color: Color) -> void:
	if not sprite:
		return
	if not sprite.material:
		var flash_material := ShaderMaterial.new()
		flash_material.shader = HIT_SHADER
		sprite.material = flash_material
	var material := sprite.material as ShaderMaterial
	if not material or material.shader != HIT_SHADER:
		return
	if _status_flash:
		_status_flash.kill()

	material.set_shader_parameter(&"status_color", color)
	material.set_shader_parameter(&"status_strength", 0.85)
	_status_flash = create_tween()
	for peak in [0.75, 0.55]:
		_status_flash.tween_property(material, "shader_parameter/status_strength", 0.0, 0.08)
		_status_flash.tween_property(material, "shader_parameter/status_strength", peak, 0.06)
	_status_flash.tween_property(material, "shader_parameter/status_strength", 0.0, 0.12)


func apply_knockback(dir : Vector2, armor_knockback : bool):
	var entity_data := get_data()
	if not knockback_controller or not entity_data.can_be_knocked:
		return

	var knockback_force := (
		entity_data.knockback_force if not armor_knockback
		else entity_data.knockback_force * entity_data.armor_knockback_ratio
	)
	knockback_controller.apply_knockback(self, knockback_force, dir, entity_data.knockback_time)


func is_knocked_back() -> bool:
	return knockback_controller != null and knockback_controller.is_active()


func die():
	if is_queued_for_deletion():
		return
	queue_free()
	on_died.emit()
	EntityManager.unregister(self)
#endregion

#region Abstract methods
@abstract func get_data() -> CombatEntityData
@abstract func update_data(new_data : CombatEntityData) -> void
#endregion
