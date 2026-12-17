extends Node
## Automatischer Rauchtest ohne Grafik.
##
## Startet ein Match und lässt Spieler 1 per simulierter Tastatur (W + Shift) auf
## Spieler 2 zurollen und dashen. Erwartet: Die Runde wird entschieden (notfalls durch
## die schrumpfende Arena), der Letzte auf der Plattform bekommt den Punkt, danach
## beginnt Runde 2. Prüft nebenbei die Pause.
##
## Aufruf (im Projektordner):
##   godot --headless --fixed-fps 60 res://tests/smoke_test.tscn
## Umgebungsvariablen: SMOKE_PLAYERS=2..4 wählt die Spielerzahl,
## SMOKE_ARENA=0..3 die Arena (Index in GameSettings.ARENAS). Exit-Code 0 = bestanden.

const TIMEOUT := 90.0
const STATE_COUNTDOWN := 0
const STATE_ROUND_OVER := 2

var _main: Node
var _time := 0.0
var _next_dash := 4.0
var _dash_release_time := -1.0
var _next_log := 0.0
var _round_won := false
var _paused_once := false
var _pause_checked := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var players := OS.get_environment("SMOKE_PLAYERS")
	GameSettings.player_count = int(players) if players.is_valid_int() else 2
	var arena := OS.get_environment("SMOKE_ARENA")
	GameSettings.arena_choice = int(arena) if arena.is_valid_int() else 0
	var cpus := OS.get_environment("SMOKE_CPUS")
	GameSettings.cpu_count = int(cpus) if cpus.is_valid_int() else 0
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	print("Smoke-Test: %d Spieler, %d Kameras" % [_main.players.size(), _main.cameras.size()])


func _process(delta: float) -> void:
	_time += delta
	var p1: SumoPlayer = _main.players[0]
	var p2: SumoPlayer = _main.players[1]

	# Pause während des Countdowns kurz an- und wieder ausschalten.
	if not _paused_once and _time > 1.0:
		_tap_key(KEY_ESCAPE)
		_paused_once = true
	elif _paused_once and not _pause_checked and _time > 1.2:
		_check(get_tree().paused, "Spiel sollte pausiert sein")
		_tap_key(KEY_ESCAPE)
		_pause_checked = true

	if _pause_checked and _time > 1.4 and not _round_won:
		_check(not get_tree().paused, "Pause sollte beendet sein")
		_set_key(KEY_W, true)
		if _time >= _next_dash:
			_set_key(KEY_SHIFT, true)
			_dash_release_time = _time + 0.05
			_next_dash = _time + 1.6
	if _dash_release_time > 0.0 and _time >= _dash_release_time:
		_set_key(KEY_SHIFT, false)
		_dash_release_time = -1.0

	if _time >= _next_log:
		_next_log += 1.0
		print("t=%4.1f  P1 %s  P2 %s  Arena-Radius %.1f" % [
			_time, _fmt(p1), _fmt(p2), _main.arena.radius])

	if not _round_won and _main._state == STATE_ROUND_OVER:
		_round_won = true
		_set_key(KEY_W, false)
		print("Runde vorbei nach %.1f s, Punkte: %s" % [_time, str(_main.scores)])
		var total := 0
		for score: int in _main.scores:
			total += score
		_check(total <= 1, "Höchstens ein Rundensieg pro Runde")
		if p1.alive:
			_check(_main.scores[0] == 1, "Spieler 1 steht als Letzter und sollte gewonnen haben")

	if _round_won and _main._state == STATE_COUNTDOWN:
		_check(_main._round == 2, "Runde 2 sollte begonnen haben")
		_check(p2.alive and p2.global_position.y > 0.0, "Spieler 2 sollte wieder auf der Plattform stehen")
		print("BESTANDEN")
		get_tree().quit(0)

	if _time > TIMEOUT:
		_fail("Zeitüberschreitung: keine Entscheidung nach %d s" % TIMEOUT)


func _fmt(player: SumoPlayer) -> String:
	var p := player.global_position
	return "(%5.1f %5.1f %5.1f)%s" % [p.x, p.y, p.z, "" if player.alive else " RAUS"]


func _set_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	if key == KEY_SHIFT:
		event.location = KEY_LOCATION_LEFT # Dash von Tastatur links
	Input.parse_input_event(event)


func _tap_key(key: Key) -> void:
	_set_key(key, true)
	_set_key(key, false)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _fail(message: String) -> void:
	push_error("FEHLGESCHLAGEN: " + message)
	print("FEHLGESCHLAGEN: " + message)
	get_tree().quit(1)
