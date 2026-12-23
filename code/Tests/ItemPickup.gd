extends Node2D

const PLAYER := "res://Core/Entities/Player/Player.tscn"
const SWORD := "res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Pickable] Standard Sword.tscn"
const PICKAXE := "res://Core/Systems/Combat/Items/Weapons/Pickaxe/Standard/[Pickable] Standard Pickaxe.tscn"
const POTION := "res://Core/Systems/Combat/Items/Tools/Potions/Healing Potion/[Pickable] Healing Potion.tscn"
const POISON := "res://Core/Systems/Combat/Items/Tools/Potions/Poison Vial/[Pickable] Poison Vial.tscn"
const POISON_DATA := preload("res://Core/Systems/Combat/Items/Tools/Potions/Poison Vial/[Data] Poison Vial.tres")
const POISON_POOL := preload("res://Core/Systems/Combat/Status System/Sources/AoE/Poison/PoisonAoE.tscn")
const DOOR := preload("res://Core/Levels/Procedural/Meta/Door/Door.tscn")
const DUNGEON_TILES := preload("res://Core/Levels/Procedural/Biomes/Placeholder/PlaceholderTiles.tres")
const DUMMY := "res://Core/Entities/Mob/Other/Dummy/Dummy.tscn"
const RECIPE := "res://Core/Systems/Crafting/Items/Recipes/Data/Sword/StandardSwordRecipe.tscn"
const TRINKET := "res://Core/Systems/Trading/Items/Trinkets/PickableTrinket.tscn"
const RESOURCE_PICKUP := "res://Core/Systems/Crafting/Items/Resources/PickableResource.tscn"


func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): get_tree().quit(1))
	call_deferred("_run")


func _run() -> void:
	var world := self
	var player := load(PLAYER).instantiate() as Player
	world.add_child(player)
	var inventory = InventoryManager

	var sword := _place(world, load(SWORD), 200)
	var sword_data := sword.data
	await _interact(player, sword)
	assert(not is_instance_valid(sword), "The collected sword should leave the world")
	assert(inventory.curr_weapon == sword_data)
	var first_weapon := player.weapon.handled_weapon
	assert(first_weapon and first_weapon.data == sword_data)

	var pickaxe := _place(world, load(PICKAXE), 500)
	var pickaxe_data := pickaxe.data
	await _interact(player, pickaxe)
	assert(not is_instance_valid(pickaxe) and not is_instance_valid(first_weapon))
	assert(inventory.curr_weapon == pickaxe_data)
	assert(player.weapon.handled_weapon.data == pickaxe_data)
	assert(player.weapon.handler.get_child_count() == 1)
	var dropped_sword := world.get_child(-1) as PickableItem
	assert(dropped_sword and dropped_sword.data == sword_data)

	player.set_physics_process(false)
	var dummy := load(DUMMY).instantiate() as Enemy
	dummy.position = player.weapon.handled_weapon.hitbox.global_position
	world.add_child(dummy)
	var hp_before_attack := dummy.data.curr_hp
	_press("attack")
	assert(not player.weapon.can_attack, "Attack input should start the pickaxe swing")
	for frame in range(4):
		await get_tree().physics_frame
	assert(dummy.data.curr_hp == hp_before_attack - 1, "The pickaxe should hit the dummy once (HP %s -> %s, areas %s)" % [hp_before_attack, dummy.data.curr_hp, player.weapon.handled_weapon.hitbox.get_overlapping_areas()])
	dummy.position = Vector2(2200, 0)
	player.set_physics_process(true)

	await _interact(player, dropped_sword)
	assert(not is_instance_valid(dropped_sword) and inventory.curr_weapon == sword_data)
	var dropped_pickaxe := world.get_child(-1) as PickableItem
	assert(dropped_pickaxe and dropped_pickaxe.data == pickaxe_data)

	var potion := _place(world, load(POTION), 850)
	var potion_data := potion.data as ToolData
	await _interact(player, potion)
	assert(not is_instance_valid(potion))
	var first_tool: ToolInstance = inventory.curr_tool
	assert(first_tool.remaining_uses == 2)

	var second_potion := _place(world, load(POTION), 1150)
	await _interact(player, second_potion)
	var other_tool: ToolInstance = inventory.tools[1]
	assert(other_tool != first_tool and other_tool.data == potion_data)
	assert(player.data.curr_hp == player.data.max_hp, "Potion test expected full HP, got %d/%d" % [player.data.curr_hp, player.data.max_hp])
	assert(not player.tools.try_use_tool(), "Full health should leave the potion untouched")
	assert(first_tool.remaining_uses == 2)
	player.data.curr_hp = 1
	_press("throw_consumable")
	assert(player.data.curr_hp == 2 and first_tool.remaining_uses == 1)
	assert(other_tool.remaining_uses == 2 and potion_data.max_uses == 2)

	var tool_slots := player.find_child("Tool Slots") as ToolsManager
	var first_slot := tool_slots.get_child(0) as ToolSlot
	var drop := InputEventAction.new()
	drop.action = &"drop_item"
	drop.pressed = true
	first_slot._on_gui_input(drop)
	assert(inventory.tools[0] == null)
	var dropped_potion := world.get_child(-1) as PickableItem
	assert(dropped_potion and dropped_potion.tool == first_tool)
	await _interact(player, dropped_potion)
	assert(not is_instance_valid(dropped_potion))
	assert(inventory.tools[0] == first_tool and first_tool.remaining_uses == 1)
	assert(other_tool.remaining_uses == 2)

	inventory.select_tool(0)
	_press("throw_consumable")
	assert(player.data.curr_hp == 3 and inventory.tools[0] == null)
	assert(inventory.curr_tool == other_tool and other_tool.remaining_uses == 2)
	if not await _verify_flash(player, Color(1.0, 0.08, 0.16)) or not await _verify_poison(world, player, dummy):
		get_tree().quit(1)
		return
	await _verify_pool_blockers(player)
	if not await _verify_recipe_and_trinket(world, player, sword_data):
		get_tree().quit(1)
		return
	if not await _verify_selected_tool_swap(world, player):
		get_tree().quit(1)
		return
	await _verify_vial_impacts()
	print("PASS: sword and pickaxe swap, pickaxe hit, potion drop and re-pickup, and poison throw, damage and expiry")
	print("PASS: raw material gathering, recipe and trinket pickups, and crafting and equipping the sword")
	get_tree().quit()


func _verify_selected_tool_swap(world: Node2D, player: Player) -> bool:
	var inventory := InventoryManager
	for x in [4000.0, 4300.0]:
		var potion := _place(world, load(POTION), x)
		await _interact(player, potion)
		assert(not is_instance_valid(potion))
	assert(not inventory.tools.has(null))
	var first := inventory.tools[0]
	var selected := inventory.tools[1]
	var last := inventory.tools[2]
	inventory.select_tool(1)
	player.data.curr_hp = 2
	_press(&"throw_consumable")
	assert(selected.remaining_uses == 1)

	var incoming := _place(world, load(POISON), 4600)
	var incoming_data := incoming.data
	inventory.select_tool(-1)
	await _interact(player, incoming)
	assert(is_instance_valid(incoming) and inventory.tools[1] == selected)
	inventory.select_tool(1)
	await _interact(player, incoming)
	assert(not is_instance_valid(incoming))
	var new_tool := inventory.curr_tool
	assert(inventory.curr_tool_idx == 1 and new_tool == inventory.tools[1] and new_tool.data == incoming_data)
	assert(inventory.tools[0] == first and inventory.tools[2] == last)

	var dropped := world.get_child(-1) as PickableItem
	assert(dropped and dropped.tool == selected and dropped.tool.remaining_uses == 1)
	await _interact(player, dropped)
	assert(not is_instance_valid(dropped))
	assert(inventory.curr_tool == selected and inventory.curr_tool_idx == 1 and selected.remaining_uses == 1)
	assert(inventory.tools[0] == first and inventory.tools[2] == last)
	print("PASS: full inventory swapped the selected middle tool and preserved its use on re-pickup")
	return true


func _verify_poison(world: Node2D, player: Player, dummy: Enemy) -> bool:
	var vial_pickup := _place(world, load(POISON), 1450)
	await _interact(player, vial_pickup)
	assert(not is_instance_valid(vial_pickup))
	var poison := InventoryManager.tools[0]
	assert(poison.remaining_uses == 1)
	InventoryManager.drop_tool(0)
	var dropped := world.get_child(-1) as PickableItem
	assert(dropped and dropped.tool == poison)
	await _interact(player, dropped)
	assert(not is_instance_valid(dropped) and InventoryManager.tools[0] == poison)
	InventoryManager.select_tool(0)
	for frame in range(3):
		await get_tree().physics_frame
	var pending_pool := player.tools._selected_effect.get("_pending_pool") as StatusAoE
	pending_pool.max_puddles = 1
	_press("throw_consumable")
	assert(poison.remaining_uses == 0 and InventoryManager.tools[0] == null)
	var vial := world.get_child(-1) as ToolEffect
	assert(vial and vial.is_inside_tree())
	player.global_position += Vector2(1400, 0)
	await vial.tree_exited
	var pool := world.get_child(-1) as StatusAoE
	assert(pool and pool.status_data.status_name == &"Poison")
	var initial_scale := pool.scale
	var puddle := pool.get_node("Visuals/Sprite") as Sprite2D
	var bubbles := pool.get_node("Visuals/Bubbles") as GPUParticles2D
	assert(puddle.texture and puddle.material is ShaderMaterial)
	assert(bubbles.emitting and bubbles.texture and bubbles.process_material)
	assert(not player.status_controller.statuses.has(&"Poison"))

	var hp_before_poison := dummy.data.curr_hp
	dummy.global_position = pool.global_position
	for frame in range(4):
		await get_tree().physics_frame
	assert(dummy.status_controller.statuses.has(&"Poison"))
	var material := dummy.sprite.material as ShaderMaterial
	assert(material.get_shader_parameter(&"status_color").is_equal_approx(Color.GREEN))
	dummy.global_position = pool.global_position + Vector2(-220, 0)

	var original_player_hp := player.data.curr_hp
	player.data.curr_hp += 4
	var player_hp_before_poison := player.data.curr_hp
	player.global_position = pool.global_position + Vector2(64, 0)
	for frame in range(4):
		await get_tree().physics_frame
	var player_status := player.status_controller
	assert(not player_status.statuses.has(&"Poison"), "The player starts beyond the initial edge")

	var last_scale := initial_scale
	var spread_steps := 0
	for frame in range(60):
		await get_tree().physics_frame
		if not pool.scale.is_equal_approx(last_scale):
			spread_steps += 1
			last_scale = pool.scale
	assert(spread_steps == 3 and pool.scale.is_equal_approx(initial_scale * 1.15))
	var poison_status: Status = player_status.statuses.get(&"Poison")
	assert(poison_status, "The spreading edge should reach the stationary player")
	var first_status_id := poison_status.get_instance_id()
	var player_material := player.sprite.material as ShaderMaterial
	assert(player_material.get_shader_parameter(&"status_color").is_equal_approx(Color.GREEN))
	assert(poison_status.get_node("Particles").emitting)

	await dummy.status_controller.status_applied
	if not await _verify_flash(dummy, Color.GREEN):
		return false
	await dummy.status_controller.status_disabled
	assert(dummy.data.curr_hp == hp_before_poison - 2)
	assert(not dummy.status_controller.statuses.has(&"Poison"))

	for frame in range(80):
		poison_status = player_status.statuses.get(&"Poison")
		if poison_status and poison_status.get_instance_id() != first_status_id:
			break
		await get_tree().physics_frame
	assert(poison_status and poison_status.get_instance_id() != first_status_id, "Staying in the pool should renew poison")
	assert(player.data.curr_hp == player_hp_before_poison - 2)
	await player_status.status_applied
	assert(player.data.curr_hp == player_hp_before_poison - 3)
	player.global_position = pool.global_position + Vector2(69, 0)
	await player_status.status_disabled
	await get_tree().create_timer(0.35).timeout
	assert(is_instance_valid(pool) and not player_status.statuses.has(&"Poison"))
	assert(pool.scale.is_equal_approx(initial_scale * 1.15), "The pool should stay at its final size")
	assert(player.data.curr_hp == original_player_hp)
	print("PASS: the pool spreads in three steps, poisons at its new edge, and stays within the 15 percent cap")
	print("PASS: the bubbling pool poisons the player, renews while standing, and stops renewing after leaving")

	var former_pool_position := pool.global_position
	var full_size := pool.scale
	await pool.lifetime_timer.timeout
	assert(not pool.monitoring, "The pool should stop applying poison as soon as it expires")
	player.global_position = former_pool_position
	await get_tree().create_timer(0.15).timeout
	assert(is_instance_valid(pool) and pool.scale.x < full_size.x and pool.modulate.a < 1.0)
	assert(not player_status.statuses.has(&"Poison"), "The fading pool should no longer poison the player")
	await pool.tree_exited
	await get_tree().create_timer(0.35).timeout
	assert(not is_instance_valid(pool) and not player_status.statuses.has(&"Poison"))
	assert(player.data.curr_hp == original_player_hp)
	print("PASS: the expired pool shrinks, fades, and stops applying poison")
	return true


func _verify_pool_blockers(player: Player) -> void:
	var origin := player.position + Vector2(400, 0)
	var wall := TileMapLayer.new()
	wall.tile_set = DUNGEON_TILES
	wall.position = origin + Vector2(-26, 0) - wall.map_to_local(Vector2i.ZERO)
	for row in range(-2, 3):
		wall.set_cell(Vector2i(0, row), 0, Vector2i(4, 0))
	add_child(wall)

	var door := DOOR.instantiate() as Door
	door.position = origin + Vector2(20, 0)
	add_child(door)
	var pool := POISON_POOL.instantiate() as StatusAoE
	pool.max_puddles = 1
	pool.position = origin
	add_child(pool)

	var statuses := player.status_controller
	var hp := player.data.curr_hp
	for offset in [-52.0, 50.0]:
		player.position = origin + Vector2(offset, 0)
		await get_tree().create_timer(0.35).timeout
		assert(pool.overlaps_area(player.hurtbox), "The player's hurtbox should overlap the pool across the blocker")
		assert(not statuses.statuses.has(&"Poison") and player.data.curr_hp == hp)

	var mask := pool.visual_mask
	assert(mask.visible and mask.polygon.size() >= 3)
	for vertex in mask.polygon:
		var x := mask.to_global(vertex).x - pool.global_position.x
		assert(x >= -18.1 and x <= 8.1, "The liquid should be clipped at the wall and door")

	door.set_open(true)
	await get_tree().create_timer(0.35).timeout
	assert(statuses.statuses.has(&"Poison"), "Opening the door should allow poison to reach the player")
	await statuses.status_applied
	assert(player.data.curr_hp == hp - 1)

	pool.queue_free()
	door.queue_free()
	wall.queue_free()
	statuses.disable_status(statuses.statuses[&"Poison"])
	player.data.curr_hp = hp
	print("PASS: the pool stops at walls and closed doors, and damages the player through an open doorway")


func _verify_vial_impacts() -> void:
	# A subviewport can aim the real player without moving the system cursor.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 240)
	viewport.world_2d = World2D.new()
	add_child(viewport)
	var arena := Node2D.new()
	viewport.add_child(arena)
	InventoryManager.reset_run(null)

	var player := load(PLAYER).instantiate() as Player
	player.position = Vector2(320, 120)
	arena.add_child(player)
	player.set_physics_process(false)
	player.camera.snap_to_player()

	var wall := TileMapLayer.new()
	wall.tile_set = DUNGEON_TILES
	wall.position = Vector2(240, 120) - wall.map_to_local(Vector2i.ZERO)
	wall.set_cell(Vector2i.ZERO, 0, Vector2i(4, 0))
	arena.add_child(wall)
	var door := DOOR.instantiate() as Door
	door.position = Vector2(400, 120)
	arena.add_child(door)

	var wall_spread := await _throw_vial_at(player, Vector2(140, 120), Vector2(252, 120))
	assert(is_equal_approx(wall_spread.position.x, 248.0), "The spread preview should stop at the wall")
	var door_spread := await _throw_vial_at(player, Vector2(500, 120), Vector2(384, 120))
	assert(is_equal_approx(door_spread.end.x, 388.0), "The spread preview should stop at the closed door")
	door.set_open(true)
	var open_spread := await _throw_vial_at(player, Vector2(410, 120), Vector2(410, 120))
	assert(open_spread.size.x > door_spread.size.x and open_spread.position.x < 388.0, "Opening the door should show the pool spreading across the doorway")

	var enemy := load(DUMMY).instantiate() as Enemy
	enemy.scale = Vector2.ONE
	enemy.position = Vector2(450, 138)
	arena.add_child(enemy)
	# The aim line misses this hurtbox, but the vial's width catches the edge.
	await _throw_vial_at(player, Vector2(590, 120), Vector2(429.12, 120), enemy)
	door.set_open(false)
	await _throw_vial_at(player, Vector2(590, 120), Vector2(384, 120))
	await _verify_puddle_poison(player, enemy)
	await _verify_configured_puddles(arena)
	viewport.queue_free()
	print("PASS: the vial lands at its preview by a wall, by a closed door, and through an open door")
	print("PASS: the vial lands at its preview on an enemy hit and the closed door takes priority")
	print("PASS: the vial's spread preview matches the final pool at a wall, a closed door, and an open doorway")


func _throw_vial_at(player: Player, target: Vector2, expected_pool: Vector2, enemy: Enemy = null) -> Rect2:
	for frame in range(3):
		await get_tree().physics_frame
	var launch_position := player.global_position
	var arena := player.get_parent()
	var viewport := player.get_viewport()
	var mouse := InputEventMouseMotion.new()
	mouse.position = player.get_canvas_transform() * target
	mouse.global_position = mouse.position
	viewport.push_input(mouse, true)
	assert(player.get_global_mouse_position().is_equal_approx(target))

	var tool := ToolInstance.new(POISON_DATA)
	assert(InventoryManager.equip_tool(tool))
	for frame in range(3):
		await get_tree().physics_frame
	var preview := player.tools.to_global(player.tools._landing_preview)
	assert(preview.distance_to(expected_pool) <= 0.5,
		"Aim toward %s should preview %s, got %s" % [target, expected_pool, preview])
	var spread_preview: Array[PackedVector2Array] = []
	for footprint in player.tools._spread_preview:
		spread_preview.append(player.tools.global_transform * footprint)
	assert(not spread_preview.is_empty(), "The preview should show the puddles' final footprints")
	assert(player.tools.try_use_tool() and tool.remaining_uses == 0)
	assert(player.tools._landing_preview == Vector2.INF and player.tools._spread_preview.is_empty(),
		"The preview should hide after the vial is spent")
	var vial := arena.get_child(-1) as ToolEffect
	assert(vial and vial.is_inside_tree())
	await vial.tree_exited
	var pool := arena.get_child(-1) as StatusAoE
	assert(pool and pool.global_position.distance_to(preview) <= 0.5,
		"Pool should land at the preview (%s), got %s" % [preview, pool.global_position if pool else "no pool"])
	player.global_position = launch_position + Vector2(0, 200)
	for frame in range(3):
		await get_tree().physics_frame
	assert(pool.visual_mask.visible, "The pool should be visible on the floor")
	if enemy:
		assert(enemy.status_controller.statuses.has(&"Poison"), "The enemy hit by the vial should be poisoned")
	await get_tree().create_timer((pool.max_puddles - 1) * pool.puddle_spawn_interval + 0.85).timeout
	var puddles := arena.get_children().filter(func(child: Node): return child is StatusAoE)
	assert(puddles.size() == spread_preview.size(), "The preview should show every puddle that spawns")
	for index in range(puddles.size()):
		var puddle := puddles[index] as StatusAoE
		var collision := puddle.get_node("CollisionShape2D") as CollisionPolygon2D
		var footprint := collision.global_transform * collision.polygon
		var mask := puddle.visual_mask.global_transform * puddle.visual_mask.polygon
		var spread := Geometry2D.intersect_polygons(footprint, mask)
		var expected := Array(spread_preview[index])
		assert(spread.size() == 1 and spread[0].size() == expected.size())
		for vertex in spread[0]:
			assert(expected.any(func(point: Vector2): return point.distance_to(vertex) <= 0.5),
				"Each puddle should match its previewed outline")
		puddle.queue_free()
	player.global_position = launch_position

	var bounds := Rect2(spread_preview[0][0], Vector2.ZERO)
	for vertex in spread_preview[0]:
		bounds = bounds.expand(vertex)
	return bounds


func _verify_configured_puddles(arena: Node2D) -> void:
	var pool := POISON_POOL.instantiate() as StatusAoE
	pool.max_puddles = 5
	pool.puddle_spacing = 28.0
	pool.puddle_randomness = 0.0
	pool.puddle_spawn_interval = 0.4
	pool.position = Vector2(700, 300)
	arena.add_child(pool)

	await get_tree().create_timer(0.2).timeout
	for count in range(1, 6):
		var puddles := arena.get_children().filter(func(child: Node): return child is StatusAoE)
		assert(puddles.size() == count, "Puddles should spawn one at a time at the configured interval")
		await get_tree().create_timer(0.4).timeout
	var puddles := arena.get_children().filter(func(child: Node): return child is StatusAoE)
	assert(puddles.size() == 5, "The first puddle counts toward the configured cap")
	assert(puddles[1].position.is_equal_approx(pool.position + Vector2(28, 0)))
	assert(puddles[4].position.is_equal_approx(pool.position + Vector2(56, 0)))
	print("PASS: configured puddles spawn one at a time, use the requested spacing, and stop at the cap")


func _verify_puddle_poison(player: Player, enemy: Enemy) -> void:
	var arena := player.get_parent()
	var origin := Vector2(1000, 500)
	var actors: Array[CombatEntity] = [player, enemy]
	for actor in actors:
		var old_poison: Status = actor.status_controller.statuses.get(&"Poison")
		if old_poison:
			actor.status_controller.disable_status(old_poison)
		actor.global_position = origin + Vector2(0, 200)

	var separate := await _spawn_test_puddles(arena, origin, 130.0)
	for puddle in separate:
		for actor in actors:
			actor.global_position = puddle.global_position
		for frame in range(4):
			await get_tree().physics_frame
		for actor in actors:
			assert(puddle.overlaps_area(actor.hurtbox))
			assert(separate.filter(func(other: StatusAoE): return other.overlaps_area(actor.hurtbox)).size() == 1)
			var poison: Status = actor.status_controller.statuses.get(&"Poison")
			assert(poison, "Each puddle should independently poison the player and enemy")
			actor.global_position = origin + Vector2(0, 200)
		for frame in range(3):
			await get_tree().physics_frame
		for actor in actors:
			actor.status_controller.disable_status(actor.status_controller.statuses[&"Poison"])
	for puddle in separate:
		puddle.queue_free()

	var overlapping := await _spawn_test_puddles(arena, origin, 12.0)
	player.data.curr_hp = player.data.max_hp
	for actor in actors:
		actor.global_position = origin
	for frame in range(4):
		await get_tree().physics_frame
	for puddle in overlapping:
		for actor in actors:
			assert(puddle.overlaps_area(actor.hurtbox), "Both actors should stand in all four puddles")
	var player_hp := player.data.curr_hp
	var enemy_hp := enemy.data.curr_hp
	await get_tree().create_timer(1.85).timeout
	assert(player.data.curr_hp == player_hp - 1 and enemy.data.curr_hp == enemy_hp - 1,
		"Four overlapping puddles should deal one point of poison damage on the first tick")
	await get_tree().create_timer(1.75).timeout
	assert(player.data.curr_hp == player_hp - 2 and enemy.data.curr_hp == enemy_hp - 2,
		"Four overlapping puddles should deal one point of poison damage on the second tick")
	for puddle in overlapping:
		puddle.queue_free()
	print("PASS: every puddle poisons both actors and four overlapping puddles deal one damage per tick")


func _spawn_test_puddles(arena: Node, origin: Vector2, spacing: float) -> Array[Node]:
	var pool := POISON_POOL.instantiate() as StatusAoE
	pool.max_puddles = 4
	pool.puddle_spacing = spacing
	pool.puddle_randomness = 0.0
	pool.puddle_spawn_interval = 0.1
	pool.position = origin
	arena.add_child(pool)
	await get_tree().create_timer(0.45).timeout
	var puddles := arena.get_children().filter(func(child: Node): return child is StatusAoE)
	assert(puddles.size() == 4)
	return puddles


func _verify_flash(entity: CombatEntity, color: Color) -> bool:
	var material := entity.sprite.material as ShaderMaterial
	assert(material.get_shader_parameter(&"status_color").is_equal_approx(color))
	var strength := float(material.get_shader_parameter(&"status_strength"))
	assert(strength > 0.5)
	var faded := false
	var brightened := false
	for tick in range(30):
		await get_tree().physics_frame
		var current := float(material.get_shader_parameter(&"status_strength"))
		faded = faded or current < 0.15
		brightened = brightened or (faded and current > 0.45)
		strength = current
	assert(brightened and is_zero_approx(strength) and entity.sprite.material == material)
	print("PASS: %s flickered %s and kept its hit shader" % [entity.name, "red" if color.r > color.g else "green"])
	return true


func _verify_recipe_and_trinket(world: Node2D, player: Player, sword_data: ItemData) -> bool:
	var trinket_pickup := _place(world, load(TRINKET), 2700)
	var trinket := trinket_pickup.data as TrinketData
	assert(trinket and trinket_pickup.sprite.texture == trinket.texture and trinket.texture)
	await _interact(player, trinket_pickup)
	assert(not is_instance_valid(trinket_pickup))
	assert(InventoryManager.trinkets.size() == 1 and InventoryManager.trinkets[0] == trinket)
	var trinket_grid: GridContainer = player.inventory.get_node("%Trinkets").grid
	var trinket_slot := trinket_grid.get_child(0) as TrinketSlot
	assert(trinket_slot.item_slot.item_data == trinket)

	var recipe_pickup := _place(world, load(RECIPE), 3000)
	var recipe := recipe_pickup.data as RecipeData
	assert(recipe and recipe_pickup.sprite.texture == recipe.texture and recipe.texture)
	await _interact(player, recipe_pickup)
	assert(not is_instance_valid(recipe_pickup))
	assert(InventoryManager.recipes.size() == 1 and InventoryManager.recipes[0] == recipe)
	var recipe_grid: GridContainer = player.inventory.get_node("%Recipes").grid
	var recipe_slot := recipe_grid.get_child(0) as RecipeSlot
	assert(recipe_slot.item_slot.item_data == recipe)
	assert(recipe.crafted_item == sword_data)

	var inventory := InventoryManager
	if not await _gather_resource(world, player, inventory.ResourceType.MINERAL, 5):
		return false
	if not await _gather_resource(world, player, inventory.ResourceType.CRISTAL, 15):
		return false
	assert(inventory.minerals == 5 and inventory.organics == 0 and inventory.cristals == 15)
	var double_click := InputEventMouseButton.new()
	double_click.button_index = MOUSE_BUTTON_LEFT
	double_click.pressed = true
	double_click.double_click = true
	var nodes_before_crafting := world.get_child_count()
	recipe_slot.item_slot._on_gui_input(double_click)
	assert(world.get_child_count() == nodes_before_crafting)
	assert(inventory.minerals == 5 and inventory.organics == 0 and inventory.cristals == 15)

	if not await _gather_resource(world, player, inventory.ResourceType.ORGANIC, 20):
		return false
	assert(inventory.organics == 20 and recipe.can_craft())
	recipe_slot.item_slot._on_gui_input(double_click)
	assert(world.get_child_count() == nodes_before_crafting + 1)
	assert(inventory.minerals == 5 and inventory.organics == 5 and inventory.cristals == 0)
	var crafted := world.get_child(-1) as PickableItem
	assert(crafted and crafted.data == sword_data and crafted.sprite.texture == sword_data.texture)
	var previous_weapon := player.weapon.handled_weapon
	await _interact(player, crafted)
	assert(not is_instance_valid(crafted) and not is_instance_valid(previous_weapon))
	assert(inventory.curr_weapon == sword_data and player.weapon.handled_weapon.data == sword_data)
	return true


func _gather_resource(world: Node2D, player: Player, type: InventoryManager.ResourceType, amount: int) -> bool:
	var pickup := load(RESOURCE_PICKUP).instantiate() as PickableResource
	pickup.type = type
	pickup.ammount = amount
	pickup.position = player.position + Vector2(90, 0)
	world.add_child(pickup)
	var origin := pickup.global_position
	for frame in range(5):
		await get_tree().physics_frame
	assert(is_instance_valid(pickup) and pickup.global_position.x < origin.x, "The material should start following on approach")
	player.position += Vector2(-30, 25)
	await pickup.tree_exited
	await get_tree().process_frame
	assert(not is_instance_valid(pickup), "The material should vanish after reaching the moving player")
	return true


func _place(world: Node2D, scene: PackedScene, x: float) -> PickableItem:
	var pickup := scene.instantiate() as PickableItem
	pickup.position.x = x
	world.add_child(pickup)
	return pickup


func _interact(player: Player, pickup: PickableItem) -> void:
	player.global_position = pickup.global_position
	for frame in range(4):
		await get_tree().physics_frame
	_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)
