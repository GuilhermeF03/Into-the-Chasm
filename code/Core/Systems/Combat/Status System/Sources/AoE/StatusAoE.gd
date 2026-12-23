class_name StatusAoE extends AoE

#region Data
@export_group("Data")

@export_subgroup("Status")
@export var status_data : StatusData
@export var reapply_while_inside := false

@export_subgroup("Spread")
## Number of quarter-second ticks over which the area spreads.
@export_range(0, 12, 1) var spread_ticks := 0
## Total growth as a fraction of the starting size.
@export_range(0.0, 0.3, 0.01) var spread_amount := 0.15
@export_flags_2d_physics var blocker_mask := 0
@export var visual_mask: Polygon2D

@export_subgroup("Puddle Spread")
## Includes the first puddle. Each later puddle grows from an existing one.
@export_range(1, 16, 1) var max_puddles := 1
@export_range(4.0, 120.0, 1.0, "or_greater") var puddle_spacing := 34.0
## Variation in the distance and direction of each new puddle.
@export_range(0.0, 1.0, 0.05) var puddle_randomness := 0.2
@export_range(0.05, 2.0, 0.05, "or_greater") var puddle_spawn_interval := 0.25

@export_subgroup("Expiry")
@export_range(0.0, 2.0, 0.05) var fade_out_time := 0.0
#endregion

var _starting_scale: Vector2
var _spread_tick := 0
var _tick_timer: Timer
var _blocker_ray := PhysicsRayQueryParameters2D.new()
var _visual_bounds: PackedVector2Array
var _puddle_seed := randi()


func _ready() -> void:
	super._ready()
	if max_puddles > 1 and not scene_file_path.is_empty():
		_spread_puddles.call_deferred()

	if visual_mask and blocker_mask:
		_visual_bounds = visual_mask.polygon
		visual_mask.hide()
	else:
		set_physics_process(false)

	if not reapply_while_inside and spread_ticks == 0:
		return

	_starting_scale = scale
	_tick_timer = Timer.new()
	_tick_timer.wait_time = 0.25
	_tick_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_tick_timer.timeout.connect(_on_pool_tick)
	add_child(_tick_timer)
	_tick_timer.start()


func _physics_process(_delta: float) -> void:
	_update_visual_mask()
	set_physics_process(false)


func _on_pool_tick() -> void:
	if _spread_tick < spread_ticks:
		_spread_tick += 1
		var progress := float(_spread_tick) / spread_ticks
		scale = _starting_scale * (1.0 + spread_amount * progress)

	if visual_mask and blocker_mask:
		_update_visual_mask()

	if not reapply_while_inside:
		if _spread_tick >= spread_ticks:
			_tick_timer.stop()
		return

	for area in get_overlapping_areas():
		on_area_entered(area)
	for body in get_overlapping_bodies():
		on_body_entered(body)


func preview_footprints(space: PhysicsDirectSpaceState2D, landing: Vector2, parent_transform: Transform2D) -> Array[PackedVector2Array]:
	var centers := PackedVector2Array([landing])
	var offsets := _puddle_offsets()
	var branches := mini(3, offsets.size())
	for offset in offsets:
		centers.append(_next_puddle(space, centers, branches, offset))

	var footprints: Array[PackedVector2Array] = []
	for center in centers:
		if center != Vector2.INF:
			var footprint := _preview_footprint(space, center, parent_transform)
			if not footprint.is_empty():
				footprints.append(footprint)
	return footprints


func _puddle_offsets() -> PackedVector2Array:
	var offsets := PackedVector2Array()
	var count := mini(max_puddles - 1, ceili(lifetime_time / puddle_spawn_interval) - 1)
	var branches := mini(3, count)
	var rng := RandomNumberGenerator.new()
	rng.seed = _puddle_seed
	var rotation_offset := rng.randf_range(-PI, PI) * puddle_randomness
	for index in range(count):
		var angle := rotation_offset + TAU * float(index % branches) / branches
		angle += rng.randf_range(-0.7, 0.7) * puddle_randomness
		var distance := puddle_spacing * (1.0 + rng.randf_range(-0.35, 0.35) * puddle_randomness)
		offsets.append(Vector2.from_angle(angle) * distance)
	return offsets


func _next_puddle(space: PhysicsDirectSpaceState2D, centers: PackedVector2Array, branches: int, offset: Vector2) -> Vector2:
	var source := centers[maxi(0, centers.size() - branches)]
	if source == Vector2.INF:
		return Vector2.INF
	var target := source + offset
	if blocker_mask and not _find_blocker(space, source, target).is_empty():
		return Vector2.INF
	return target


func _spread_puddles() -> void:
	var scene := load(scene_file_path) as PackedScene
	var centers := PackedVector2Array([global_position])
	var offsets := _puddle_offsets()
	var branches := mini(3, offsets.size())
	for offset in offsets:
		await get_tree().create_timer(puddle_spawn_interval, false, true).timeout
		if not monitoring or is_queued_for_deletion():
			return
		var center := _next_puddle(get_world_2d().direct_space_state, centers, branches, offset)
		centers.append(center)
		if center == Vector2.INF:
			continue
		var puddle := scene.instantiate() as StatusAoE
		puddle.max_puddles = 1
		get_parent().add_child(puddle)
		puddle.global_position = center
		puddle.reset_physics_interpolation()


func _preview_footprint(space: PhysicsDirectSpaceState2D, landing: Vector2, parent_transform: Transform2D) -> PackedVector2Array:
	var spread := 1.0 + spread_amount if spread_ticks > 0 else 1.0
	var placement := parent_transform * transform.scaled_local(Vector2.ONE * spread)
	placement.origin = landing
	var collision := $"CollisionShape2D" as CollisionPolygon2D
	var footprint := placement * collision.transform * collision.polygon
	if not visual_mask or not blocker_mask:
		return footprint

	var mask_transform := placement * visual_mask.transform
	var clipped := _clip_mask(space, landing, mask_transform, visual_mask.polygon)
	if clipped.is_empty():
		return PackedVector2Array()
	var ground := Geometry2D.intersect_polygons(footprint, mask_transform * clipped)
	return PackedVector2Array() if ground.is_empty() else ground[0]


func _find_blocker(space: PhysicsDirectSpaceState2D, origin: Vector2, target: Vector2) -> Dictionary:
	_blocker_ray.from = origin
	_blocker_ray.to = target
	_blocker_ray.collision_mask = blocker_mask
	_blocker_ray.hit_from_inside = true
	var ignored: Array[RID] = []
	_blocker_ray.exclude = ignored
	var hit := space.intersect_ray(_blocker_ray)
	while hit.get("collider") is CombatEntity:
		ignored.append(hit.rid)
		_blocker_ray.exclude = ignored
		hit = space.intersect_ray(_blocker_ray)
	return hit


func _update_visual_mask() -> void:
	var clipped := _clip_mask(get_world_2d().direct_space_state, global_position, visual_mask.global_transform, _visual_bounds)
	if not clipped.is_empty():
		visual_mask.polygon = clipped
	visual_mask.visible = not clipped.is_empty()


func _clip_mask(space: PhysicsDirectSpaceState2D, origin: Vector2, mask_transform: Transform2D, bounds: PackedVector2Array) -> PackedVector2Array:
	var visible_polygon := bounds
	var world_to_mask := mask_transform.affine_inverse()
	var reach := 0.0
	for point in bounds:
		reach = maxf(reach, origin.distance_to(mask_transform * point) * 3.0)

	# Check along each edge and trim the mask to the near side of any wall it reaches.
	for edge in range(bounds.size()):
		var start := bounds[edge]
		var end := bounds[(edge + 1) % bounds.size()]
		for step in range(4):
			var hit := _find_blocker(space, origin, mask_transform * start.lerp(end, step / 4.0))
			if hit.is_empty():
				continue
			var normal: Vector2 = hit.normal
			var wall_edge: Vector2 = hit.position
			var along_wall := normal.orthogonal() * reach
			var inward := normal * reach
			var near_side := PackedVector2Array([
				world_to_mask * (wall_edge - along_wall),
				world_to_mask * (wall_edge + along_wall),
				world_to_mask * (wall_edge + along_wall + inward),
				world_to_mask * (wall_edge - along_wall + inward),
			])
			var clipped := Geometry2D.intersect_polygons(visible_polygon, near_side)
			if clipped.is_empty():
				return PackedVector2Array()
			visible_polygon = clipped[0]
	return visible_polygon


#region signal handlers
func on_end_lifetime() -> void:
	if _tick_timer:
		_tick_timer.stop()
	if fade_out_time <= 0.0:
		super.on_end_lifetime()
		return

	lifetime_timer.stop()
	monitoring = false
	var fade := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	fade.tween_property(self, "scale", scale * 0.4, fade_out_time)
	fade.tween_property(self, "modulate:a", 0.0, fade_out_time)
	fade.chain().tween_callback(queue_free)


func on_area_entered(area: Area2D) -> void:
	if area is Hurtbox:
		_apply_status(area.combat_entity)


func on_body_entered(body: Node2D) -> void:
	_apply_status(body as CombatEntity)


func _apply_status(entity: CombatEntity) -> void:
	if not is_instance_valid(entity) or entity.is_queued_for_deletion() or not entity.status_controller or not status_data:
		return
	var controller := entity.status_controller
	if reapply_while_inside and controller.statuses.has(status_data.status_name):
		return
	if blocker_mask and not _find_blocker(get_world_2d().direct_space_state, global_position, entity.global_position).is_empty():
		return
	controller.add_status(status_data)
#endregion
