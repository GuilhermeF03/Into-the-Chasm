extends Control

const ROOM := Color(0.39, 0.35, 0.47)
const CLEARED := Color(0.27, 0.61, 0.48)
const CURRENT := Color(1.0, 0.85, 0.54)
const LOCKED_EXIT := Color(0.89, 0.60, 0.48)
const OPEN_EXIT := Color(0.78, 1.0, 0.87)

var level: Level


func _ready() -> void:
	var ancestor := get_parent()
	while ancestor and not ancestor is Level:
		ancestor = ancestor.get_parent()
	level = ancestor as Level
	if not level:
		hide()
		return
	level.map_changed.connect(queue_redraw)
	resized.connect(queue_redraw)


func _draw() -> void:
	if not is_instance_valid(level) or not level.dungeon_exit or minf(size.x, size.y) <= 0.0:
		return

	var grid_size := Vector2(LevelLayout.GRID_WIDTH, LevelLayout.GRID_HEIGHT)
	var cell_size := minf(size.x / grid_size.x, size.y / grid_size.y) * 0.86
	var origin := (size - grid_size * cell_size) * 0.5 + Vector2.ONE * cell_size * 0.5
	var half_room := Vector2.ONE * cell_size * 0.31
	var rooms := level.data.layout.rooms
	var discovered := level.discovered_rooms
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.07, 0.12, 0.93))

	for id in discovered:
		var entry: LevelLayout.RoomNode = rooms[id]
		var center := origin + entry.tile * cell_size
		for connection in entry.data.connections:
			var neighbor_id := StringName(connection.connect_to.get_slice("_", 0))
			if not discovered.has(neighbor_id) or String(id) >= String(neighbor_id):
				continue
			var neighbor: LevelLayout.RoomNode = rooms[neighbor_id]
			draw_line(center, origin + neighbor.tile * cell_size, ROOM, cell_size * 0.14)

	var exit_room := level.dungeon_exit.get_parent()
	for id in discovered:
		var entry: LevelLayout.RoomNode = rooms[id]
		var center := origin + entry.tile * cell_size
		var room := level.get_room(id)
		var bounds := Rect2(center - half_room, half_room * 2.0)
		draw_rect(bounds, CLEARED if room.combat_cleared else ROOM)
		if room == exit_room:
			var radius := cell_size * 0.17
			var diamond := PackedVector2Array([
				center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
				center + Vector2.DOWN * radius, center + Vector2.LEFT * radius,
			])
			draw_colored_polygon(diamond, OPEN_EXIT if level.dungeon_exit.unlocked else LOCKED_EXIT)
		if id == level.current_room_id:
			draw_rect(bounds, CURRENT, false, maxf(2.0, cell_size * 0.075))
