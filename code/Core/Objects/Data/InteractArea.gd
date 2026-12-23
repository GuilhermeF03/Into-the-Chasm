extends Area2D
class_name InteractArea

#region Signals
@export_category("Signals")
## Called when player interacts with this interactable
signal _on_interaction_enter
## Called when player ends interaction with the interactable
signal _on_interaction_exit
signal selection_changed(selected: bool)
## An handler for handling continuos interaction beetween player and interactable
signal _on_interaction
#endregion

#region Data
@export_category("Data")
@export var toggle_only : bool
var _overlap_count := 0
#endregion

#region interact
func _exit_tree() -> void:
	_overlap_count = 0
	InteractionManager.unregister_interaction(self)


## Signals player entered interaction
func interact(): _on_interaction_enter.emit()


## Signals interaction termination
func exit_interaction(): _on_interaction_exit.emit()
	
	
## Signals the interaction handler to be called
func handle_interaction(): _on_interaction.emit()
	
	
## The player's collection and trigger areas can overlap at the same time.
func _on_interaction_zone_entered(_area: Area2D) -> void:
	_overlap_count += 1
	if _overlap_count == 1:
		InteractionManager.register_interaction(self)


func _on_interaction_zone_exited(_area: Area2D) -> void:
	if _overlap_count > 0:
		_overlap_count -= 1
		if _overlap_count == 0:
			InteractionManager.unregister_interaction(self)
#endregion
