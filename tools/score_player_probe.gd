extends SceneTree
## Runs both against the checkout and an exported pack.
const LENGTHS := {
	"title": 116.364, "day": 89.302, "night": 132.414, "interior": 73.846,
	"veil": 142.222, "combat": 69.818, "boss": 92.530, "epilogue": 123.871,
	"farm": 72.911, "harbour": 122.553, "village": 93.659, "abbey": 96.000,
	"tunnels": 118.154, "jonah": 99.740, "mara": 83.478, "hester": 106.667
}
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	failures += int(not ok)
	print(("SCORE OK: " if ok else "SCORE FAIL: ") + label)

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func run() -> void:
	var music := root.get_node("Music")
	music.set_process(false)
	for id: String in music.TRACKS:
		var stream: AudioStreamOggVorbis = music.stream_for(id)
		check(stream != null and stream.loop and absf(stream.get_length() - float(LENGTHS[id])) < .08, id + " is the new looping cue")
	music.play("title")
	await wait(.35)
	var title_slot: int = music._active
	music.play("harbour")
	await wait(.15)
	music.play("title")
	check(music._active == title_slot, "quick return reuses title audio stream")
	await wait(1.65)
	check(music._players[title_slot].playing and not music._players[1 - title_slot].playing, "no stale tween can stop title")
	music.play("combat")
	await wait(.72)
	var combat_slot: int = music._active
	check(music._players[combat_slot].playing and absf(music._players[combat_slot].volume_db - music.VOLUME_DB) < .02, "combat comes in promptly")
	music.play("")
	await wait(1.65)
	check(not music._players[0].playing and not music._players[1].playing, "silence stops both players")
	print("SCORE: %d failed" % failures)
	quit(failures)
