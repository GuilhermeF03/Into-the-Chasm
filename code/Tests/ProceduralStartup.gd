extends Node2D

const LEVEL := "res://Core/Levels/Procedural/Meta/Level/Level.tscn"
const CONTAINER := "res://Core/Levels/Procedural/Meta/Level/LevelContainer.tscn"
const SWORD := preload("res://Core/Systems/Combat/Items/Weapons/Sword/Standard/[Data] Standard Sword.tres")
const ENEMY_NAMES := [&"Driftskin", &"Riftscale", &"Drillwing"]


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func(): get_tree().quit(1))
	call_deferred("_run")


func _run() -> void:
	if OS.get_cmdline_user_args().has("complete"):
		var verified := await _verify_completion()
		get_tree().quit(0 if verified else 1)
		return

	if OS.get_cmdline_user_args().has("retry"):
		var verified := await _verify_retry()
		get_tree().quit(0 if verified else 1)
		return

	for path: String in [LEVEL, CONTAINER]:
		var scene := load(path).instantiate() as Node2D
		if scene is Level:
			# Use the same scenes in a different order to check that the data controls generation.
			var config := preload("res://Core/Levels/Procedural/Biomes/Placeholder/PlaceholderLevelData.tres").duplicate() as LevelData
			config.room_scenes = [config.room_scenes[1], config.room_scenes[0]]
			config.enemy_scenes = [config.enemy_scenes[2], config.enemy_scenes[1], config.enemy_scenes[0]]
			(scene as Level).data = config
		add_child(scene)
		var level := scene as Level if scene is Level else scene.get_node("Level") as Level
		assert(LevelManager.level == level)
		var layout := level.data.layout
		assert(layout.rooms.size() > 1 and level.room_nodes.size() == layout.rooms.size())
		var encounters: Dictionary[StringName, Enemy] = {}
		var layouts_seen: Dictionary[String, bool] = {}
		var room_index := 0
		var enemy_index := 0
		for room_id in layout.rooms:
			var room := level.get_room(room_id)
			assert(room and room.is_inside_tree() and room.data == layout.rooms[room_id].data)
			var room_scene := level.data.room_scenes[room_index % level.data.room_scenes.size()]
			assert(room.scene_file_path == room_scene.resource_path)
			layouts_seen[room.scene_file_path] = true
			room_index += 1
			if room.scene_file_path.ends_with("RoomB.tscn"):
				assert(room.has_node("NorthCover/Collision") and room.has_node("SouthCover/Collision"))
			var spawn := room.get_node("EnemySpawn") as Marker2D
			if room_id == layout.curr_room_id:
				assert(spawn.get_child_count() == 0, "The starting room should be safe")
				continue
			assert(spawn.get_child_count() == 1, "Each combat room should have one enemy")
			var enemy := spawn.get_child(0) as Enemy
			assert(enemy and enemy.is_inside_tree())
			var enemy_scene := level.data.enemy_scenes[enemy_index % level.data.enemy_scenes.size()]
			assert(enemy.scene_file_path == enemy_scene.resource_path)
			enemy_index += 1
			assert(enemy.global_scale.is_equal_approx(Vector2(5, 5)), "Room scaling should preserve enemy size")
			encounters.get_or_add(enemy.name, enemy)
			var room_floor := room.get_node("Floor") as TileMapLayer
			var enemy_tile := room_floor.local_to_map(room_floor.to_local(enemy.global_position))
			assert(room_floor.get_cell_source_id(enemy_tile) != -1, "The enemy must spawn on the room floor")
		assert(layouts_seen.size() == 2, "Both room scenes should generate in the same dungeon")
		for enemy_name in ENEMY_NAMES:
			assert(encounters.has(enemy_name), "The generated level is missing %s" % enemy_name)

		var start := level.get_room(layout.curr_room_id)
		var floor := start.get_node("Floor") as TileMapLayer
		var player := level.player
		assert(player == EntityManager.player and player.is_inside_tree())
		for frame in range(12):
			await get_tree().physics_frame
		var spawn_tile := floor.local_to_map(floor.to_local(player.global_position))
		assert(floor.get_cell_source_id(spawn_tile) != -1, "The player must spawn on the starting room floor")
		var camera_tile := floor.local_to_map(floor.to_local(player.camera.get_screen_center_position()))
		assert(floor.get_cell_source_id(camera_tile) != -1, "The starting room should also be in view")
		print("PASS: %s generated %d rooms using both layouts and spawned the player in %s at floor tile %s" % [
			path.get_file(), level.room_nodes.size(), start.name, spawn_tile,
		])
		if path == CONTAINER and not await _walk_through_level(level, start):
			get_tree().quit(1)
			return

		scene.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		assert(LevelManager.level == null)

	get_tree().quit()


func _walk_through_level(level: Level, room: Room) -> bool:
	var player := level.player
	player.data.curr_hp = 100
	player.data.can_be_knocked = false
	assert(player.weapon.handled_weapon.data == SWORD)
	assert(_minimaps_share_level(level) and level.current_room_id == room.name)
	assert(level.discovered_rooms.size() == 1 and level.discovered_rooms.has(room.name))
	var start_hp := player.data.curr_hp
	var visited: Array[StringName] = [room.name]

	while visited.size() < level.room_nodes.size():
		assert(not level.dungeon_exit.unlocked and not level.dungeon_exit.interact_area.monitoring)
		var passage: RoomConnection
		for connection in room.data.connections:
			if StringName(connection.connect_to.get_slice("_", 0)) not in visited:
				passage = connection
				break
		assert(passage, "The remaining rooms must be reachable from the starting room")

		var next := level.get_room(passage.connect_to.get_slice("_", 0))
		assert(not level.discovered_rooms.has(next.name))
		var exit := room.get_door(passage.id.get_slice("_", 1))
		var entrance := next.get_door(passage.connect_to.get_slice("_", 1))
		var direction := (next.global_position - room.global_position).sign()
		if not await _cross_door(player, exit, entrance, direction):
			return false

		assert(_doors_match(next, false), "All connected doors should lock")
		assert(level.current_room_id == next.name and not next.combat_cleared)
		assert(level.discovered_rooms.has(next.name) and level.discovered_rooms.size() == visited.size() + 1)
		for id in visited:
			assert(level.discovered_rooms.has(id))
		assert(next.combat_locked and not exit.collision_shape.disabled)
		assert(next.chest.locked and not next.chest.interact_area.monitoring)
		next.chest.open()
		assert(not next.chest.opened, "Opening a locked chest should do nothing")
		if level.dungeon_exit.get_parent() == next:
			level.dungeon_exit.interact_area.interact()
			assert(not get_tree().paused and not level.dungeon_exit.unlocked)
		# Walk against the locked entrance and confirm it stops the player inside.
		for tick in range(70):
			_steer(entrance.global_position - direction * 120.0 - player.global_position)
			await get_tree().physics_frame
		_steer(Vector2.ZERO)
		var distance_inside := (player.global_position - entrance.global_position).dot(direction)
		assert(distance_inside > 85.0 and distance_inside < 160.0, "The locked entrance must stop the player")

		var enemy_name := next.enemy.name
		if not await _defeat_enemy(player, next):
			return false
		assert(_doors_match(next, true), "All connected doors should unlock")
		assert(exit.collision_shape.disabled and not next.combat_locked)
		assert(next.combat_cleared)
		assert(not next.chest.locked and next.chest.interact_area.monitoring)
		print("PASS: entered %s (%s), was stopped by its locked door, defeated %s, and unlocked the room" % [
			next.name, next.scene_file_path.get_file(), enemy_name,
		])
		if visited.size() == 1 and not await _collect_reward(player, next):
			return false
		if visited.size() == 1:
			_press(&"inventory")
			await player.inventory.player.animation_finished
			assert(player.inventory.visible and _inventory_map(player).is_visible_in_tree())
			_press(&"inventory")
			await player.inventory.player.animation_finished
		visited.append(next.name)
		room = next
		assert(level.dungeon_exit.unlocked == (visited.size() == level.room_nodes.size()))

	assert(player.data.curr_hp < start_hp, "The enemies should fight back during the walkthrough")
	print("PASS: rooms were discovered on entry and both minimaps shared discovery, clears, and exit state")
	return true


func _collect_reward(player: Player, room: Room) -> bool:
	var chest := room.chest
	var reward_position := chest.global_position + Chest.REWARD_OFFSET
	var lane_x := reward_position.x + 150.0
	if not await _walk_to(player, Vector2(lane_x, player.global_position.y)):
		return false
	if not await _walk_to(player, Vector2(lane_x, reward_position.y)):
		return false
	if not await _walk_to(player, reward_position):
		return false
	var prompt := InteractionManager.icon
	assert(prompt.visible and prompt.texture and prompt.size == Vector2(36, 36))
	assert(is_equal_approx(prompt.global_position.x + prompt.size.x * 0.5, chest.global_position.x))
	var healing := preload("res://Core/Systems/Combat/Items/Tools/Potions/Healing Potion/[Data] Healing Potion.tres")
	var poison := preload("res://Core/Systems/Combat/Items/Tools/Potions/Poison Vial/[Data] Poison Vial.tres")
	var recipe := preload("res://Core/Systems/Crafting/Items/Recipes/Data/Sword/StandardSwordRecipeData.tres")
	var minerals_before := InventoryManager.minerals
	var organics_before := InventoryManager.organics
	var crystals_before := InventoryManager.cristals
	var trinkets_before := InventoryManager.trinkets.size()

	# Force the authored bonus entries to drop in this test without changing their chances in the level.
	assert(chest.loot_table.size() == 7)
	var guaranteed: Array[LootEntry] = []
	for entry in chest.loot_table:
		var copy := entry.duplicate() as LootEntry
		copy.drop_chance = 1.0
		guaranteed.append(copy)
	chest.loot_table = guaranteed

	_press(&"interact")
	assert(chest.opened, "The chest should open through the interaction input")
	chest.open()
	await chest.animation_player.animation_finished
	for tick in range(4):
		await get_tree().physics_frame
	var pickups := room.get_children().filter(func(node: Node): return node is PickableItem)
	assert(pickups.size() == 4, "Both potions, the recipe, and the trinket should spawn")
	for pickup: PickableItem in pickups:
		assert(pickup.global_scale.is_equal_approx(Vector2.ONE))
	for index in pickups.size():
		_press(&"interact")
		await get_tree().physics_frame
		await get_tree().physics_frame
	for tick in range(30):
		if InventoryManager.minerals > minerals_before and InventoryManager.organics > organics_before and InventoryManager.cristals > crystals_before:
			break
		await get_tree().physics_frame

	assert(InventoryManager.minerals == minerals_before + 5)
	assert(InventoryManager.organics == organics_before + 5)
	assert(InventoryManager.cristals == crystals_before + 5)
	var tools := InventoryManager.tools.filter(func(tool: ToolInstance): return tool != null)
	assert(tools.any(func(tool: ToolInstance): return tool.data == healing and tool.remaining_uses == healing.max_uses))
	assert(tools.any(func(tool: ToolInstance): return tool.data == poison and tool.remaining_uses == poison.max_uses))
	assert(InventoryManager.recipes.has(recipe))
	assert(InventoryManager.trinkets.size() == trinkets_before + 1)
	chest.open()
	assert(not room.get_children().any(func(node: Node): return node is PickableItem or node is PickableResource))
	print("PASS: collected all three materials, both potions, the sword recipe, and a trinket from one cleared room chest")
	return true


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)


func _doors_match(room: Room, opened: bool) -> bool:
	for connection in room.data.connections:
		var door := room.get_door(connection.id.get_slice("_", 1))
		if door.is_open != opened or door.collision_shape.disabled != opened:
			return false
	return true


func _cross_door(player: Player, exit: Door, entrance: Door, direction: Vector2) -> bool:
	assert(exit.is_open and entrance.is_open)
	var approach := exit.global_position - direction * 165.0
	if direction == Vector2.UP:
		# The chest is on the center line south of the north door.
		var lane_x := approach.x + 180.0
		if not await _walk_to(player, Vector2(lane_x, player.global_position.y)):
			return false
		if not await _walk_to(player, Vector2(lane_x, approach.y)):
			return false
	if not await _walk_to(player, approach):
		return false
	return await _walk_to(player, entrance.global_position + direction * 255.0)


func _walk_to(player: Player, destination: Vector2) -> bool:
	for tick in range(300):
		var offset := destination - player.global_position
		if offset.length() <= 16.0:
			_steer(Vector2.ZERO)
			return true
		_steer(offset)
		await get_tree().physics_frame
	_steer(Vector2.ZERO)
	push_error("Walk blocked at %s on the way to %s" % [player.global_position, destination])
	return false


func _defeat_enemy(player: Player, room: Room) -> bool:
	var weapon := player.weapon.handled_weapon
	for tick in range(600):
		if not is_instance_valid(room.enemy):
			_steer(Vector2.ZERO)
			await get_tree().physics_frame
			await get_tree().physics_frame
			return true
		var offset := room.enemy.global_position - player.global_position
		if offset.length() <= 85.0:
			_steer(Vector2.ZERO)
			player.set_physics_process(false)
			player.weapon.global_rotation = offset.angle()
			player.weapon.handler.global_rotation = offset.angle()
			player.weapon.try_attack()
			await weapon.can_use
			player.set_physics_process(true)
		else:
			_steer(offset)
		await get_tree().physics_frame
	_steer(Vector2.ZERO)
	push_error("Could not defeat %s in %s (enemy HP %d, player %s, enemy %s)" % [
		room.enemy.name, room.name, room.enemy.data.curr_hp, player.global_position, room.enemy.global_position,
	])
	return false


func _verify_retry() -> bool:
	var tree := get_tree()
	var dungeon := await _launch_main()
	var level := dungeon.get_node("Level") as Level
	var player := level.player
	var weapon := player.weapon.handled_weapon
	assert(weapon and weapon.data == SWORD and player.data.curr_hp == player.data.max_hp)
	var layout := level.data.layout
	var start := level.get_room(layout.curr_room_id)
	var passage := start.data.connections[0]
	var room := level.get_room(passage.connect_to.get_slice("_", 0))
	var exit := start.get_door(passage.id.get_slice("_", 1))
	var entrance := room.get_door(passage.connect_to.get_slice("_", 1))
	var direction := (room.global_position - start.global_position).sign()
	if not await _cross_door(player, exit, entrance, direction):
		return false
	assert(room.combat_locked)
	print("PASS: main scene launched with a Standard Sword and the player walked into combat")

	var enemy := room.enemy
	var enemy_hp := enemy.data.curr_hp
	for tick in range(210):
		if not is_instance_valid(player):
			break
		var offset := enemy.global_position - player.global_position
		if offset.length() <= 85.0:
			_steer(Vector2.ZERO)
			player.set_physics_process(false)
			player.weapon.global_rotation = offset.angle()
			player.weapon.handler.global_rotation = offset.angle()
			_press(&"attack")
			await weapon.can_use
			player.set_physics_process(true)
			if enemy.data.curr_hp < enemy_hp:
				break
		else:
			_steer(offset)
		await tree.physics_frame
	_steer(Vector2.ZERO)

	assert(enemy.data.curr_hp < enemy_hp and InventoryManager.weapon_ability_progress > 0.0)
	print("PASS: attack input landed a hit with the starting sword")
	InventoryManager.set_resource(InventoryManager.ResourceType.MINERAL, 5)
	for tick in range(750):
		if tree.paused:
			break
		await tree.physics_frame

	var end_screen := dungeon.get_node("RunEndScreen") as CanvasLayer
	var retry := dungeon.get_node("%Restart") as Button
	assert(tree.paused and end_screen.visible and retry.has_focus() and retry.text == "Retry")
	assert(EntityManager.player == null)
	print("PASS: enemy attacks killed the player and opened the focused retry prompt")
	return await _restart_and_check(dungeon, layout)


func _verify_completion() -> bool:
	var dungeon := await _launch_main()
	var level := dungeon.get_node("Level") as Level
	var layout := level.data.layout
	var start := level.get_room(layout.curr_room_id)
	if not await _walk_through_level(level, start):
		return false

	var dungeon_exit := level.dungeon_exit
	assert(dungeon_exit.get_parent() == level.room_nodes.values().back())
	assert(dungeon_exit.unlocked and dungeon_exit.interact_area.monitoring)
	if not await _walk_to(level.player, dungeon_exit.global_position):
		return false
	_press(&"interact")
	var end_screen := dungeon.get_node("RunEndScreen") as CanvasLayer
	var new_run := dungeon.get_node("%Restart") as Button
	assert(get_tree().paused and end_screen.visible and new_run.has_focus())
	assert(dungeon.get_node("%RunResult").text == "Dungeon cleared" and new_run.text == "New run")
	print("PASS: exit stayed locked through combat and interaction finished the run after the last clear")
	return await _restart_and_check(dungeon, layout)


func _launch_main() -> Node:
	var tree := get_tree()
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree.current_scene = null
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene"))
	var error := tree.change_scene_to_file(main_scene)
	assert(main_scene == CONTAINER and error == OK)
	await tree.scene_changed
	return tree.current_scene


func _restart_and_check(dungeon: Node, layout: LevelLayout) -> bool:
	var tree := get_tree()
	await tree.process_frame
	var restart := dungeon.get_node("%Restart") as Button
	var click_retry := OS.get_cmdline_user_args().has("mouse")
	var retry_input: InputEvent
	if click_retry:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = restart.get_global_transform_with_canvas() * (restart.size * 0.5)
		retry_input = click
	else:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		retry_input = enter
	retry_input.pressed = true
	get_viewport().push_input(retry_input, true)
	retry_input.pressed = false
	get_viewport().push_input(retry_input, true)
	await tree.scene_changed

	var new_dungeon := tree.current_scene
	var new_level := new_dungeon.get_node("Level") as Level
	var new_player := new_level.player
	assert(not is_instance_valid(dungeon) and new_level.data.layout != layout)
	assert(not tree.paused and not new_dungeon.get_node("RunEndScreen").visible and InputManager.can_move())
	assert(new_player.data.curr_hp == new_player.data.max_hp and new_player.weapon.handled_weapon.data == SWORD)
	assert(InventoryManager.minerals == 0 and InventoryManager.weapon_ability_progress == 0.0)
	assert(not new_level.dungeon_exit.unlocked and not new_level.dungeon_exit.interact_area.monitoring)
	assert(_minimaps_share_level(new_level) and new_level.current_room_id == new_level.data.layout.curr_room_id)
	assert(new_level.discovered_rooms.size() == 1 and new_level.discovered_rooms.has(new_level.current_room_id))
	assert(new_level.room_nodes.values().all(func(room: Room): return not room.combat_cleared))
	var position_before := new_player.global_position
	_steer(Vector2.RIGHT * 20.0)
	for tick in range(5):
		await tree.physics_frame
	_steer(Vector2.ZERO)
	assert(new_player.global_position.x > position_before.x)
	print("PASS: %s started a fresh dungeon with full HP, the sword, reset inventory, reset minimaps, and working movement" % ("button click" if click_retry else "Enter"))
	return true


func _inventory_map(player: Player) -> Control:
	return player.inventory.get_node("%Inventory Map/MarginContainer/Content/DungeonMap") as Control


func _minimaps_share_level(level: Level) -> bool:
	var hud_map := level.player.get_node("HUD/Container/Minimap/DungeonMap") as Control
	var inventory_map := _inventory_map(level.player)
	return hud_map.visible and hud_map.level == level and inventory_map.level == level


func _steer(offset: Vector2) -> void:
	_hold(&"move_left", offset.x < -10.0)
	_hold(&"move_right", offset.x > 10.0)
	_hold(&"move_up", offset.y < -10.0)
	_hold(&"move_down", offset.y > 10.0)


func _hold(action: StringName, held: bool) -> void:
	if held:
		Input.action_press(action)
	else:
		Input.action_release(action)
