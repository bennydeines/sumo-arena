extends Node
## Macht ein Bildschirmfoto vom Menü oder vom laufenden Spiel (braucht Grafik, kein --headless).
##
## Umgebungsvariablen:
##   SHOT_SCENE   = menu | game (Standard: game)
##   SHOT_PLAYERS = 2..4 (Standard: 2)
##   SHOT_PATH    = Zieldatei (Standard: user://screenshot.png)
##   SHOT_TIME    = Sekunden bis zum Foto (Standard: 5)
##   SHOT_DASH    = 1: Spieler 1 dasht nach 3,6 s
##   SHOT_ARENA   = Index in GameSettings.ARENAS (Standard: 0)
##   SHOT_OPTIONS = 1: im Menü die Optionen öffnen (mit SHOT_SCENE=menu)

var _time := 0.0
var _shot_time := 5.0
var _path := "user://screenshot.png"
var _main: Node


func _ready() -> void:
	var players := OS.get_environment("SHOT_PLAYERS")
	GameSettings.player_count = int(players) if players.is_valid_int() else 2
	var arena := OS.get_environment("SHOT_ARENA")
	GameSettings.arena_choice = int(arena) if arena.is_valid_int() else 0
	var cpus := OS.get_environment("SHOT_CPUS")
	GameSettings.cpu_count = int(cpus) if cpus.is_valid_int() else 0
	var path := OS.get_environment("SHOT_PATH")
	if not path.is_empty():
		_path = path
	var shot_time := OS.get_environment("SHOT_TIME")
	if shot_time.is_valid_float():
		_shot_time = float(shot_time)
	var scene := "res://scenes/menu.tscn" if OS.get_environment("SHOT_SCENE") == "menu" \
		else "res://scenes/main.tscn"
	_main = load(scene).instantiate()
	add_child(_main)
	if OS.get_environment("SHOT_OPTIONS") == "1" and _main.has_method("_open_options"):
		_main._open_options.call_deferred()


func _process(delta: float) -> void:
	_time += delta
	# Im Spiel nach dem Countdown Spieler 1 nach vorn rollen lassen.
	if _time > 3.2 and "players" in _main:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_W
		event.pressed = _time < 4.2
		Input.parse_input_event(event)
		# SHOT_DASH=1: Spieler 1 dasht kurz nach dem Losrollen.
		if OS.get_environment("SHOT_DASH") == "1":
			var dash := InputEventKey.new()
			dash.physical_keycode = KEY_SHIFT
			dash.location = KEY_LOCATION_LEFT
			dash.pressed = _time > 3.6 and _time < 3.7
			Input.parse_input_event(dash)
	if _time >= _shot_time:
		set_process(false)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_path)
		print("Bild gespeichert: ", _path)
		get_tree().quit()
