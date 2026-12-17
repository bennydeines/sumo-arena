extends Node
## Test der Sumo-Techniken und Hindernisse ohne Grafik.
##
## Spielt jede Technik mit festen Eingaben durch: Fehlstart und Tachi-ai beim
## Countdown, Wurf (gerade und zur Seite), Stemmen gegen Dash, Konter,
## Doppelsprung, Erschöpfung, dann die Taiko-Trommel im Tempelgarten und den
## Balken der Bambusmühle.
##
## Aufruf (im Projektordner):
##   godot --headless --fixed-fps 60 res://tests/technique_test.tscn
## Exit-Code 0 = bestanden.

const GARDEN := 2
const MILL := 3


## Eingaben per Code. Ohne Kamera gilt: x = +X (rechts), y = -Z (vorwärts).
class ScriptedControls:
	extends PlayerControls
	var move := Vector2.ZERO
	var jump := false
	var dash := false
	var grab := false
	func get_move() -> Vector2:
		return move
	func is_jump_held() -> bool:
		return jump
	func is_dash_held() -> bool:
		return dash
	func is_grab_held() -> bool:
		return grab
	func get_camera_axis() -> float:
		return 0.0


var _main: Node
var _p1: SumoPlayer
var _p2: SumoPlayer
var _c1: ScriptedControls
var _c2: ScriptedControls
var _events: Array[String] = []
var _obstacle_hits := 0


func _ready() -> void:
	GameSettings.player_count = 2
	GameSettings.power_ups_enabled = false
	GameSettings.hitstop = false
	_run.call_deferred()


func _run() -> void:
	await _start_match(0)
	await _test_start()
	await _test_throw()
	await _test_side_throw()
	await _test_block()
	await _test_counter()
	await _test_double_jump()
	await _test_garden()
	await _test_mill()
	print("BESTANDEN")
	get_tree().quit(0)


func _start_match(arena_index: int) -> void:
	if _main:
		_main.queue_free()
		await get_tree().process_frame
	GameSettings.arena_choice = arena_index
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	_main.arena.shrink_delay = 999.0
	_p1 = _main.players[0]
	_p2 = _main.players[1]
	_c1 = ScriptedControls.new()
	_c2 = ScriptedControls.new()
	for player in [_p1, _p2]:
		player.controls = _c1 if player == _p1 else _c2
		player.camera = null
		player.technique.connect(func(p: SumoPlayer, kind: StringName, _other: SumoPlayer) -> void:
			_events.append("P%d:%s" % [p.player_index + 1, kind]))
	_main.arena.obstacle_hit.connect(func(_p: SumoPlayer, _at: Vector3, _s: float) -> void:
		_obstacle_hits += 1)


## Fehlstart (vor "LOS!" gedrückt) und Tachi-ai (direkt danach).
func _test_start() -> void:
	await _seconds(2.65) # 0,35 s vor "LOS!"
	_c2.dash = true
	await _seconds(0.5) # jetzt kurz nach "LOS!"
	_c1.move = Vector2(0, 1)
	_c1.dash = true
	await _seconds(0.1)
	var speed := _horizontal_speed(_p1)
	print("Tachi-ai-Tempo: %.1f m/s (normaler Dash %.1f)" % [speed, _p1.dash_speed])
	_check(_events.has("P2:false_start"), "Spieler 2 sollte einen Fehlstart haben")
	_check(_p2.is_stunned(), "Fehlstart: Spieler 2 benommen")
	_check(_events.has("P1:tachiai"), "Spieler 1 sollte Tachi-ai bekommen")
	_check(speed > _p1.dash_speed * 1.2, "Tachi-ai sollte schneller sein als ein normaler Dash")
	_release()
	await _seconds(1.6)


func _test_throw() -> void:
	_place(_p1, Vector3(-1.2, 0.5, 0))
	_place(_p2, Vector3(0, 0.5, 0))
	_c1.move = Vector2(1, 0) # zu Spieler 2
	_c1.grab = true
	await _seconds(0.4)
	var velocity := _p2.linear_velocity
	print("Wurf: Spieler 2 mit %.1f m/s (x %.1f), Erschöpfung %d %%" % [
		velocity.length(), velocity.x, roundi(_p2.fatigue * 100)])
	_check(_events.has("P1:windup") and _events.has("P1:throw"), "Spieler 1 sollte werfen")
	_check(velocity.x > 6.0, "Wurf sollte Spieler 2 nach +X schleudern")
	_check(_p2.fatigue > 0.1, "Geworfene werden erschöpft")
	_check(_p2._tag.text.contains("+15"), "Namensschild zeigt Erschöpfung")
	_release()
	await _seconds(1.8)


## Während des Ausholens in eine andere Richtung lenken: Wurf zur Seite.
func _test_side_throw() -> void:
	_place(_p1, Vector3(-1.2, 0.5, 0))
	_place(_p2, Vector3(0, 0.5, 0))
	_c1.move = Vector2(1, 0)
	_c1.grab = true
	await _seconds(0.05)
	_c1.move = Vector2(0, 1) # vorwärts = -Z
	await _seconds(0.35)
	var velocity := _p2.linear_velocity
	print("Seitwurf: Spieler 2 (x %.1f, z %.1f)" % [velocity.x, velocity.z])
	_check(velocity.z < -5.0 and absf(velocity.z) > absf(velocity.x), "Seitwurf sollte nach -Z gehen")
	_release()
	await _seconds(1.8)


## Spät gestemmt: Dash prallt ab, Spieler 2 bleibt fast stehen.
func _test_block() -> void:
	_place(_p1, Vector3(-4, 0.5, 0))
	_place(_p2, Vector3(0, 0.5, 0))
	_c2.grab = true
	await _seconds(0.5)
	_check(_p2.is_bracing(), "Spieler 2 sollte sich stemmen")
	_c1.move = Vector2(1, 0)
	_c1.dash = true
	await _seconds(0.45)
	var speed := _horizontal_speed(_p2)
	print("Gestemmt: Spieler 2 nach Dash-Treffer %.1f m/s" % speed)
	_check(_events.has("P2:block"), "Stemmen sollte den Dash abfangen")
	_check(speed < 3.0, "Gestemmt bleibt man fast stehen")
	_release()
	await _seconds(1.8)


## Früh gestemmt (Konter): Der Angreifer fliegt zurück.
func _test_counter() -> void:
	_place(_p1, Vector3(-4, 0.5, 0))
	_place(_p2, Vector3(0, 0.5, 0))
	await _seconds(0.1)
	_c1.move = Vector2(1, 0)
	_c1.dash = true
	await _seconds(0.12)
	_c2.grab = true
	await _seconds(0.3)
	print("Konter: Spieler 1 mit %.1f m/s zurück (x %.1f), Spieler 2 %.1f m/s" % [
		_horizontal_speed(_p1), _p1.linear_velocity.x, _horizontal_speed(_p2)])
	_check(_events.has("P2:counter"), "Spieler 2 sollte kontern")
	_check(_p1.linear_velocity.x < -4.0, "Angreifer sollte zurückfliegen")
	_check(_p1.is_stunned(), "Angreifer sollte benommen sein")
	_check(_horizontal_speed(_p2) < 2.0, "Konterer bleibt stehen")
	_release()
	await _seconds(1.5)


func _test_double_jump() -> void:
	_place(_p1, Vector3(-3, 0.5, 3))
	await _seconds(0.2)
	for i in 3:
		_c1.jump = true
		await _seconds(0.05)
		_c1.jump = false
		await _seconds(0.2)
	var air_jumps := _events.count("P1:air_jump")
	print("Doppelsprünge: %d" % air_jumps)
	_check(air_jumps == 1, "Genau ein Doppelsprung pro Luftphase")
	await _seconds(1.5)


func _test_garden() -> void:
	await _start_match(GARDEN)
	await _seconds(3.3)
	var drum: Node3D = _main.arena.get_node("Drum1")
	var outward := Vector3(drum.global_position.x, 0, drum.global_position.z).normalized()
	_place(_p1, drum.global_position - outward * 3.0 + Vector3.UP * 0.5)
	_p1.linear_velocity = outward * 7.0
	await _seconds(0.6)
	var away := -_p1.linear_velocity.dot(outward)
	print("Trommel: Spieler 1 prallt mit %.1f m/s zurück" % away)
	_check(_obstacle_hits >= 1, "Trommel sollte einen Treffer melden")
	_check(away > 6.0, "Trommel sollte zurückschleudern")


func _test_mill() -> void:
	_obstacle_hits = 0
	await _start_match(MILL)
	await _seconds(3.2)
	# Der Balken startet entlang der Z-Achse; Spieler 1 steht quer dazu im Weg.
	_place(_p1, Vector3(4, 0.5, 0))
	_place(_p2, Vector3(-4, 0.5, 0))
	await _seconds(3.6)
	print("Mühle: %d Treffer" % _obstacle_hits)
	_check(_obstacle_hits >= 1, "Der Balken sollte jemanden treffen")


func _place(player: SumoPlayer, position: Vector3) -> void:
	player.global_position = position
	player.linear_velocity = Vector3.ZERO
	player.angular_velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _release() -> void:
	for c in [_c1, _c2]:
		c.move = Vector2.ZERO
		c.jump = false
		c.dash = false
		c.grab = false
	_events.clear()


func _horizontal_speed(player: SumoPlayer) -> float:
	return Vector2(player.linear_velocity.x, player.linear_velocity.z).length()


func _seconds(time: float) -> Signal:
	return get_tree().create_timer(time, true, false, true).timeout


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("FEHLGESCHLAGEN: " + message)
		print("FEHLGESCHLAGEN: " + message)
		get_tree().quit(1)
