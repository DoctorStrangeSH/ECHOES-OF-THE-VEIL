extends SceneTree
## Runs both against the checkout and an exported pack.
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
	var f := FileAccess.open("res://data/audio/score.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var tracks: Dictionary = data["tracks"]
	var cues: Dictionary = data["cues"]
	check(cues.size() == music.TRACKS.size() and tracks.size() == 11, "complete release cue map")
	for id: String in music.TRACKS:
		var stream: AudioStreamOggVorbis = music.stream_for(id)
		var recording := String(cues.get(id, ""))
		check(stream != null and stream.loop and stream.resource_path.ends_with("/release/" + recording + ".ogg")
			and absf(stream.get_length() - float(tracks.get(recording, {}).get("duration", -1.0))) < .18,
			id + " resolves to the full release recording")
	check(music.stream_for("day") == music.stream_for("farm"), "shared colour palette uses the same stream")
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
