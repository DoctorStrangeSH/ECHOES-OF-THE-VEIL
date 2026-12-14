class_name GreyfordNotice
extends RefCounted
## Three short notes from residents, read at the board rather than pushed
## into the HUD. Use the same live schedules and receipts as the activities.

static func read() -> void:
	DialogueService.show_lines(lines(), "GREYFORD_NOTICE_TITLE")


static func lines() -> PackedStringArray:
	return PackedStringArray([_park_note(), _port_note(), _cafe_note()])


static func _park_note() -> String:
	var dev := String(NpcRegistry.resolve(&"park_keeper").get("scene", ""))
	var kit := String(NpcRegistry.resolve(&"kid_hoops").get("scene", ""))
	if dev == "greyford_park" and kit == "greyford_park":
		return "GREYFORD_NOTICE_BOTH"
	if dev == "greyford_park":
		return "GREYFORD_NOTICE_DEV"
	if kit == "greyford_park":
		return "GREYFORD_NOTICE_KIT"
	if dev == "cafe" and kit == "cafe":
		return "GREYFORD_NOTICE_RAIN_CAFE" if WorldClock.weather == "rain" else "GREYFORD_NOTICE_EVENING_CAFE"
	if WorldClock.weather == "rain" and WorldClock.get_period() == "morning":
		return "GREYFORD_NOTICE_RAIN_MORNING"
	return "GREYFORD_NOTICE_PARK_CLOSED"


static func _port_note() -> String:
	if not Livelihood.port_receipt().is_empty():
		return "GREYFORD_NOTICE_PORT_DONE"
	if Livelihood.port_shift_is_open():
		return "GREYFORD_NOTICE_PORT_NOW"
	return "GREYFORD_NOTICE_PORT_LATER"


static func _cafe_note() -> String:
	if NpcRegistry.resolve(&"lou_ferrante").get("scene", "") != "cafe":
		return "GREYFORD_NOTICE_CAFE_LATER"
	if PostcardWalk.exhibit_open():
		return "GREYFORD_NOTICE_EXHIBIT"
	if not PostcardWalk.exhibit_subject().is_empty():
		return "GREYFORD_NOTICE_PRINT_PENDING"
	if PostcardWalk.album_complete():
		return "GREYFORD_NOTICE_OFFER_PRINT"
	return "GREYFORD_NOTICE_CAFE_NOW"
