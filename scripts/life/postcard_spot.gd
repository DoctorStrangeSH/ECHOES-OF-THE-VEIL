@tool
class_name PostcardSpot
extends ScreenInteractable
## Only the new photo interaction disappears; existing story and shop
## interactions at the landmark stay in place.
func can_interact(actor: Node) -> bool:
	if not super.can_interact(actor):
		return false
	var id := screen.trim_prefix("photo:")
	if id == "board":
		return true
	if not GameState.has_flag(PostcardWalk.STARTED):
		return false
	var album: Dictionary = GameState.get_flag(PostcardWalk.ALBUM, {})
	return not album.has(id)

func get_prompt() -> String:
	if screen == "photo:board":
		var album: Dictionary = GameState.get_flag(PostcardWalk.ALBUM, {})
		if album.size() == PostcardWalk.ORDER.size():
			return tr("PHOTO_REVIEW")
	return super.get_prompt()
