class_name ItemData extends Resource

#region Data
@export_group("Data")
enum ItemType{
	Item,
	Recipe,
	Tool,
	Weapon,
	Trinket
}

@export var name : String
@export var type : ItemType
@export_multiline var description : String
@export var texture : Texture2D
@export_range(0.1, 10.0, 0.1) var pickup_scale := 4.0
#endregion
