extends Node2D

const PLAYER := "res://Core/Entities/Player/Player.tscn"
const DUMMY := "res://Core/Entities/Mob/Other/Dummy/Dummy.tscn"
const SWORD_DATA := "res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Data] Standard Sword.tres"
const PICKAXE_DATA := "res://Core/Systems/Combat/Items/Weapons/Pickaxe/Standard/[Data] Standard Pickaxe.tres"
const TOOL_TEMPLATE := preload("res://Core/Systems/Combat/Items/Tools/ToolItem.tscn")
const SWORD_TEMPLATE := "res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Packed Data] Standard Sword.tres"
const SHADER_DEMOS := [
	"res://Core/Systems/Combat/Status System/Status/Heal/Shader/heal_shader_demo.tscn",
	"res://Core/Systems/Combat/Status System/Status/Poison/Shader/poison_shader_demo.tscn",
]
const PICKUPS := {
	"res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Pickable] Standard Sword.tscn": 40.0,
	"res://Core/Systems/Combat/Items/Weapons/Pickaxe/Standard/[Pickable] Standard Pickaxe.tscn": 39.6,
	"res://Core/Systems/Combat/Items/Tools/Potions/Healing Potion/[Pickable] Healing Potion.tscn": 34.0,
	"res://Core/Systems/Combat/Items/Tools/Potions/Poison Vial/[Pickable] Poison Vial.tscn": 34.0,
	"res://Core/Systems/Crafting/Items/Recipes/Data/Sword/StandardSwordRecipe.tscn": 27.5,
	"res://Core/Systems/Trading/Items/Trinkets/PickableTrinket.tscn": 32.5,
}


func _ready() -> void:
	get_tree().create_timer(15.0).timeout.connect(func(): get_tree().quit(1))
	call_deferred("_run")


func _run() -> void:
	if OS.get_cmdline_user_args().has("templates"):
		var verified := await _verify_templates()
		get_tree().quit(0 if verified else 1)
		return

	if OS.get_cmdline_user_args().has("depth"):
		var verified := await _verify_depth_render()
		get_tree().quit(0 if verified else 1)
		return

	if OS.get_cmdline_user_args().has("shader"):
		var rendered := await _verify_shader_render()
		get_tree().quit(0 if rendered else 1)
		return

	var low_tick := OS.get_cmdline_user_args().has("low-tick")
	if low_tick:
		Engine.physics_ticks_per_second = 20

	var player := load(PLAYER).instantiate() as Player
	add_child(player)
	if not await _verify_pickups(player):
		get_tree().quit(1)
		return
	print("PASS: distant hover, animated shadows, pickup scales, and single-target highlighting and input")
	if low_tick:
		print("PASS: pickup presentation and target handoff at 20 physics ticks per second")
		get_tree().quit()
		return
	if not await _verify_camera(player):
		get_tree().quit(1)
		return
	if not await _verify_weapons(player):
		get_tree().quit(1)
		return
	print("PASS: attack frames, earned charge, sword special and pickaxe return")
	if not await _verify_inventory(player):
		get_tree().quit(1)
		return
	print("PASS: inventory open, close, page turns and rapid reopening")
	get_tree().quit()


func _verify_pickups(player: Player) -> bool:
	var sword_path: String = PICKUPS.keys()[0]
	var distant := load(sword_path).instantiate() as PickableItem
	distant.position.x = -400
	add_child(distant)
	for frame in range(3):
		await get_tree().physics_frame
	assert(distant.animation_player.current_animation == &"hover" and distant.sprite.material == null)
	var shadow := distant.get_node("Shadow") as Sprite2D
	distant.animation_player.seek(0.0, true)
	var low := distant.sprite.position.y
	var shadow_scale := shadow.scale
	var shadow_alpha := shadow.self_modulate.a
	distant.animation_player.seek(0.7, true)
	assert(distant.sprite.position.y < low - 5.0, "Hover should continue without the player nearby")
	assert(shadow.scale.x > shadow_scale.x and shadow.self_modulate.a < shadow_alpha)
	assert(shadow.position == Vector2.ZERO and distant.interact_area.position == Vector2.ZERO)

	for path: String in PICKUPS:
		var pickup := load(path).instantiate() as PickableItem
		pickup.position.x = 200
		add_child(pickup)
		var sprite := pickup.sprite
		var shape := pickup.interact_area.get_node("CollisionShape2D") as CollisionShape2D
		var visible_height := sprite.texture.get_image().get_used_rect().size.y * sprite.global_scale.y
		assert(is_equal_approx(visible_height, PICKUPS[path]), "Incorrect pickup scale for " + path)
		assert(shape.global_scale.is_equal_approx(Vector2.ONE) and shape.shape.radius == 45.0)
		assert(sprite.material == null)

		player.global_position = pickup.global_position
		for frame in range(5):
			await get_tree().physics_frame
		assert(pickup.animation_player.current_animation == &"hover")
		assert(sprite.position.y < -18.0, "The sprite should hover for " + path)
		assert(pickup.interact_area.position == Vector2.ZERO)
		var material := sprite.material as ShaderMaterial
		assert(material and material.shader.resource_path.ends_with("hovered_shader.gdshader"))
		assert(distant.sprite.material == null)

		player.global_position = Vector2.ZERO
		for frame in range(5):
			await get_tree().physics_frame
		assert(sprite.material == null and pickup.animation_player.current_animation == &"hover")
		pickup.queue_free()

	distant.queue_free()
	return await _verify_pickup_priority(player)


func _verify_pickup_priority(player: Player) -> bool:
	var first := load(PICKUPS.keys()[0]).instantiate() as PickableItem
	first.position = Vector2(220, 0)
	add_child(first)
	player.global_position = first.global_position
	for frame in range(5):
		await get_tree().physics_frame

	var second := load(PICKUPS.keys()[2]).instantiate() as PickableItem
	second.position = Vector2(285, 0)
	add_child(second)
	player.global_position = second.global_position
	for frame in range(5):
		await get_tree().physics_frame

	var icon := InteractionManager.icon
	assert(first.sprite.material != null and second.sprite.material == null)
	assert(icon.visible and icon.size == Vector2(36, 36) and icon.texture)
	assert(icon.global_position.x + icon.size.x * 0.5 == first.global_position.x)
	_press(&"interact")
	for frame in range(5):
		await get_tree().physics_frame
	assert(not is_instance_valid(first) and is_instance_valid(second))
	assert(second.sprite.material != null and icon.visible)
	assert(icon.global_position.x + icon.size.x * 0.5 == second.global_position.x)
	second.queue_free()
	await get_tree().process_frame
	assert(not icon.visible)
	player.global_position = Vector2.ZERO
	return true


func _verify_camera(player: Player) -> bool:
	var camera := player.camera
	var aim_scale := camera.aim_lead_scale
	camera.aim_lead_scale = 0.0
	camera.snap_to_player()
	Input.action_press(&"move_right")
	for tick in range(10):
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	assert(camera.offset.x > 45.0 and camera.offset.x < CameraController.MAX_LEAD)
	player.movement.try_dodge(Vector2.LEFT)
	for tick in range(12):
		await get_tree().physics_frame
	assert(camera.offset.x < -30.0, "The camera should quickly lead a dodge in the opposite direction")
	for tick in range(20):
		await get_tree().physics_frame
	assert(camera.offset.length() < 5.0, "Movement lead should recenter when the player stops")

	player.set_physics_process(false)
	camera.aim_lead_scale = aim_scale
	var mouse := get_viewport().get_mouse_position() - camera.get_viewport_rect().get_center()
	camera.handle_camera(Vector2.ZERO, 1.0)
	assert(camera.offset.distance_to((mouse / camera.zoom * aim_scale).limit_length(CameraController.MAX_AIM_LEAD)) < 0.1)
	player.global_position = Vector2(640, -360)
	player.reset_physics_interpolation()
	camera.snap_to_player()
	assert(camera.offset == Vector2.ZERO)
	assert(camera.get_screen_center_position().distance_to(player.global_position) < 1.0)
	player.global_position = Vector2.ZERO
	player.reset_physics_interpolation()
	camera.snap_to_player()
	player.set_physics_process(true)
	print("PASS: responsive movement and dodge lead, bounded aim lead, and immediate camera reset on spawn")
	return true


func _verify_templates() -> bool:
	var player := load(PLAYER).instantiate() as Player
	add_child(player)
	player.set_physics_process(false)

	var first := TOOL_TEMPLATE.instantiate() as PickableItem
	var second := first.duplicate() as PickableItem
	first.position.x = 200
	second.position.x = 420
	for pickup in [first, second]:
		add_child(pickup)
		player.global_position = pickup.global_position
		for tick in range(5):
			await get_tree().physics_frame
		_press(&"interact")
		await get_tree().process_frame
		await get_tree().process_frame
		assert(not is_instance_valid(pickup))

	var first_tool: ToolInstance = InventoryManager.tools[0]
	var second_tool: ToolInstance = InventoryManager.tools[1]
	assert(first_tool and second_tool and first_tool != second_tool)
	player.data.curr_hp = 1
	assert(player.tools.try_use_tool() and player.data.curr_hp == 2)
	assert(first_tool.remaining_uses == 1 and second_tool.remaining_uses == 2)
	print("PASS: original and duplicated ToolItem picked up and kept separate potion uses")

	var source := load(SWORD_TEMPLATE) as WeaponData
	var sword := source.duplicate(true) as WeaponData
	sword.damage_data.damage = 2
	assert(source.damage_data.damage == 1)
	assert(InventoryManager.set_weapon(sword))
	var weapon := player.weapon.handled_weapon
	var target := load(DUMMY).instantiate() as Enemy
	target.position = weapon.hitbox.global_position
	add_child(target)
	var hp := target.data.curr_hp
	_press(&"attack")
	await weapon.can_use
	assert(target.data.curr_hp == hp - 2)
	print("PASS: duplicated packed sword data equipped and dealt its independently edited damage")

	for path: String in SHADER_DEMOS:
		var scene := load(path) as PackedScene
		var demo := scene.instantiate() as Node2D
		var copy := demo.duplicate() as Node2D
		add_child(demo)
		add_child(copy)
		var sprite := demo.get_node("Preview") as Sprite2D
		var other := copy.get_node("Preview") as Sprite2D
		assert(sprite.texture and other.texture)
		var material := sprite.material as ShaderMaterial
		var copy_material := other.material as ShaderMaterial
		assert(material and copy_material and material != copy_material)
		var intensity := float(copy_material.get_shader_parameter(&"intensity"))
		material.set_shader_parameter(&"intensity", 0.0)
		assert(is_equal_approx(copy_material.get_shader_parameter(&"intensity"), intensity))
		if sprite.has_node("PoisonParticles"):
			var particles := sprite.get_node("PoisonParticles") as GPUParticles2D
			var copy_particles := other.get_node("PoisonParticles") as GPUParticles2D
			assert(particles.process_material != copy_particles.process_material)
		demo.queue_free()
		copy.queue_free()
		print("PASS: %s instantiated and duplicated with its own shader settings" % path.get_file())
	return true


func _verify_shader_render() -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(12, 12)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var pattern := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	pattern.fill_rect(Rect2i(2, 2, 4, 4), Color("347ba6"))
	var sprite := Sprite2D.new()
	sprite.position = Vector2(6, 6)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = ImageTexture.create_from_image(pattern)
	sprite.material = load("res://Core/Items/Shader/hovered_shader_material.tres")
	viewport.add_child(sprite)

	await RenderingServer.frame_post_draw
	var pixels := viewport.get_texture().get_image()
	assert(pixels.get_pixel(6, 6).is_equal_approx(Color.WHITE), "The shader should fill the sprite interior with white")
	assert(pixels.get_pixel(3, 6).a < 0.05, "The pixel immediately outside the sprite should stay transparent")
	assert(pixels.get_pixel(1, 1).a < 0.05, "The surrounding transparent pixels should stay transparent")
	print("PASS: rendered white fill and preserved transparent sprite edges")
	return true


func _verify_depth_render() -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(64, 64)
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var level := preload("res://Core/Levels/Procedural/Meta/Level/Level.tscn").instantiate() as Level
	viewport.add_child(level)
	var player := level.player
	player.set_physics_process(false)
	player.camera.enabled = false
	player.get_node("HUD").hide()

	var enemy: Enemy
	for room in level.room_nodes.values():
		if room.enemy:
			enemy = room.enemy
			room.get_node("CombatEntry").monitoring = false
			break
	assert(enemy)

	level.global_position += Vector2(32, 32) - enemy.global_position
	level.reset_physics_interpolation()
	_paint_actor(enemy, Color.BLUE)
	_paint_actor(player, Color.WHITE)
	player.global_position = Vector2(32, 26)
	player.reset_physics_interpolation()
	await RenderingServer.frame_post_draw
	var pixel := viewport.get_texture().get_image().get_pixel(32, 32)
	assert(pixel.b > 0.9 and pixel.r < 0.1, "The lower enemy should render in front")

	player.global_position.y = 38.0
	player.reset_physics_interpolation()
	await RenderingServer.frame_post_draw
	pixel = viewport.get_texture().get_image().get_pixel(32, 32)
	assert(pixel.is_equal_approx(Color.WHITE), "The player should render in front after moving below the enemy")
	print("PASS: rendered player and enemy swap draw order by Y in a generated room")

	player.data.curr_hp = 1
	player.heal(1)
	await RenderingServer.frame_post_draw
	pixel = viewport.get_texture().get_image().get_pixel(32, 32)
	assert(pixel.r > 0.9 and pixel.g < 0.5, "Healing should render a red flash")
	player.flash_status(Color.GREEN)
	await RenderingServer.frame_post_draw
	pixel = viewport.get_texture().get_image().get_pixel(32, 32)
	assert(pixel.g > 0.9 and pixel.r < 0.5, "Poison should render a green flash")
	print("PASS: rendered red healing and green poison flashes")
	return true


func _paint_actor(actor: CombatEntity, color: Color) -> void:
	var pattern := Image.create_empty(20, 20, false, Image.FORMAT_RGBA8)
	pattern.fill(color)
	actor.animation.stop()
	actor.sprite.texture = ImageTexture.create_from_image(pattern)
	actor.sprite.hframes = 1
	actor.sprite.vframes = 1
	actor.sprite.scale = Vector2.ONE / actor.global_scale
	actor.sprite.position = Vector2.ZERO


func _verify_weapons(player: Player) -> bool:
	player.set_physics_process(false)
	player.weapon.rotation = 0.0
	player.weapon.handler.rotation = 0.0
	var target := load(DUMMY).instantiate() as Enemy
	add_child(target)

	for path: String in [SWORD_DATA, PICKAXE_DATA]:
		assert(InventoryManager.set_weapon(load(path)))
		var weapon := player.weapon.handled_weapon
		target.global_position = weapon.hitbox.global_position
		InventoryManager.weapon_ability_progress = 0.0
		var clips: Array[StringName] = []
		weapon.anim_player.animation_started.connect(func(clip: StringName): clips.append(clip))

		for swing in range(5):
			var hp := target.data.curr_hp
			_press(&"attack")
			assert(weapon.anim_player.current_animation == &"attack" and weapon.sprite.frame == 1)
			await weapon.can_use
			assert(target.data.curr_hp == hp - 1, "A swing should hit the dummy once for " + path)
			assert(InventoryManager.weapon_ability_progress == 20.0 * (swing + 1))

		var hp := target.data.curr_hp
		var rest := weapon.transform
		if path == PICKAXE_DATA:
			target.global_position = weapon.global_position + Vector2(220, 0)
		_press(&"special_attack")
		assert(not player.weapon.can_attack and InventoryManager.weapon_ability_progress == 0.0)
		if path == SWORD_DATA:
			assert(weapon.anim_player.current_animation == &"special" and weapon.sprite.frame == 4)
		else:
			assert(weapon.anim_player.current_animation == &"special_begin")
			await weapon.anim_player.animation_finished
			assert(weapon.top_level and weapon.anim_player.current_animation == &"special")
		await weapon.can_use
		assert(target.data.curr_hp == hp - 1, "The special should hit the dummy once for " + path)
		assert(not weapon.top_level and weapon.transform.is_equal_approx(rest))
		assert(weapon.anim_player.current_animation == &"idle" and weapon.sprite.frame == 0)
		if path == PICKAXE_DATA:
			assert(&"special_end" in clips)

	target.queue_free()
	player.set_physics_process(true)
	return true


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)


func _verify_inventory(player: Player) -> bool:
	var inventory := player.inventory
	assert(not inventory.visible and not inventory.handling_input)
	_press(&"inventory")
	assert(inventory.player.current_animation == &"Open" and inventory.handling_input)
	await inventory.player.animation_finished
	assert(inventory.visible and inventory.pages.visible and inventory.pages.get_child(0).visible)

	_press(&"attack")
	assert(player.weapon.can_attack, "Inventory should consume the player's gameplay input")
	var origin := player.position
	Input.action_press(&"move_right")
	for frame in range(4):
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	assert(player.position.is_equal_approx(origin))

	_press(&"next_page")
	assert(inventory.player.current_animation == &"leaf_right")
	await inventory.player.animation_finished
	assert(inventory.current_page == 1 and inventory.pages.get_child(1).visible)
	var cover := inventory.get_node("Background Panel/Outer Margin/UI") as NinePatchRect
	var second_page := cover.texture

	_press(&"inventory")
	assert(inventory.player.current_animation == &"Close" and inventory.handling_input)
	await inventory.player.animation_finished
	assert(not inventory.visible and not inventory.handling_input)

	_press(&"inventory")
	await get_tree().process_frame
	_press(&"inventory")
	await get_tree().process_frame
	_press(&"inventory")
	assert(inventory.player.current_animation == &"Open")
	await inventory.player.animation_finished
	assert(inventory.visible and inventory.handling_input and inventory.pages.visible)
	assert(inventory.pages.get_child(1).visible and cover.texture == second_page)

	_press(&"prev_page")
	assert(inventory.player.current_animation == &"leaf_left")
	await inventory.player.animation_finished
	assert(inventory.current_page == 0 and inventory.pages.get_child(0).visible)
	_press(&"inventory")
	await inventory.player.animation_finished
	assert(not inventory.visible and not inventory.handling_input)
	return true
