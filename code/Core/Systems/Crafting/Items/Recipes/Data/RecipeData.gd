class_name RecipeData extends ItemData

@export var crafted_item: ItemData

@export_group("Ingredients")
@export_range(0, 100) var minerals_cost: int
@export_range(0, 100) var organics_cost: int
@export_range(0, 100) var cristals_cost: int

func can_craft() -> bool:
	return (
		crafted_item != null
		and InventoryManager.minerals >= minerals_cost
		and InventoryManager.organics >= organics_cost
		and InventoryManager.cristals >= cristals_cost
	)


func craft() -> void:
	var player := EntityManager.player
	if not can_craft() or not is_instance_valid(player) or not player.is_inside_tree():
		return

	InventoryManager.set_resource(InventoryManager.ResourceType.MINERAL, -minerals_cost)
	InventoryManager.set_resource(InventoryManager.ResourceType.ORGANIC, -organics_cost)
	InventoryManager.set_resource(InventoryManager.ResourceType.CRISTAL, -cristals_cost)
	InventoryManager.spawn_pickup(player, crafted_item)
