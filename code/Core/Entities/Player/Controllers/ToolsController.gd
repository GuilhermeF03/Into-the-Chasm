class_name ToolsController extends Node2D

@onready var player: Player = get_parent()

var _effect_scene: PackedScene
var _selected_effect: ToolEffect
var _landing_preview := Vector2.INF
var _spread_preview: Array[PackedVector2Array] = []


func _physics_process(_delta: float) -> void:
	var tool := InventoryManager.curr_tool
	var effect := _get_effect(tool.data.effect if tool else null)
	var landing := Vector2.INF
	var spread: Array[PackedVector2Array] = []
	if effect and not player.inventory.handling_input and InputManager.can_receive_input():
		landing = effect.preview_landing(player)
		if landing != Vector2.INF:
			spread = effect.preview_spread(player, landing)
	_set_landing_preview(landing, spread)


func _draw() -> void:
	if _landing_preview == Vector2.INF:
		return
	for footprint in _spread_preview:
		draw_colored_polygon(footprint, Color(0.4, 0.9, 0.3, 0.13))
		var outline := footprint.duplicate()
		outline.append(outline[0])
		draw_polyline(outline, Color(0.55, 1.0, 0.45, 0.7), 1.5, true)
	draw_line(Vector2.ZERO, _landing_preview, Color(0.55, 1.0, 0.45, 0.45), 2.0, true)
	draw_circle(_landing_preview, 3.75, Color(0.08, 0.2, 0.05), true, -1.0, true)
	draw_circle(_landing_preview, 2.5, Color(0.65, 1.0, 0.55), true, -1.0, true)


func _exit_tree() -> void:
	if _selected_effect:
		_selected_effect.free()
		_selected_effect = null
	_effect_scene = null


func _set_landing_preview(landing: Vector2, spread: Array[PackedVector2Array] = []) -> void:
	var point := to_local(landing) if landing != Vector2.INF else Vector2.INF
	var local_spread: Array[PackedVector2Array] = []
	var world_to_local := global_transform.affine_inverse()
	for footprint in spread:
		local_spread.append(world_to_local * footprint)
	if point != _landing_preview or local_spread != _spread_preview:
		_landing_preview = point
		_spread_preview = local_spread
		queue_redraw()


func _get_effect(scene: PackedScene) -> ToolEffect:
	if scene == _effect_scene:
		return _selected_effect
	if _selected_effect:
		_selected_effect.free()
		_selected_effect = null
	_effect_scene = scene
	if scene:
		var effect := scene.instantiate()
		if effect is ToolEffect:
			_selected_effect = effect
		elif effect:
			effect.free()
	return _selected_effect


func _input(event: InputEvent) -> void:
	if not player.inventory.handling_input and InputManager.can_receive_input() and event.is_action_pressed("throw_consumable"):
		try_use_tool()


func handle_tool_selection(event: InputEvent) -> void:
	if event.is_action_pressed("next_consumable"):
		InventoryManager.cycle_tool(1)
	elif event.is_action_pressed("prev_consumable"):
		InventoryManager.cycle_tool(-1)


func try_use_tool() -> bool:
	var tool := InventoryManager.curr_tool
	if not tool:
		return false

	var effect := _get_effect(tool.data.effect)
	if not effect:
		return false
	_selected_effect = null
	_effect_scene = null
	var used := effect.apply(player)
	if not effect.is_inside_tree():
		effect.free()

	if used:
		InventoryManager.consume_tool(tool)
		_set_landing_preview(Vector2.INF)
	return used
