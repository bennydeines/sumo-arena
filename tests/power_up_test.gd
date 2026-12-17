extends Node
## Test der Power-ups ohne Grafik.
##
## Prüft jede Sorte einzeln: Einsammeln durch Hineinrollen, Wirkung (Masse, Größe,
## Tempo), Ablauf nach der Wirkungsdauer und die Schockwelle.
##
## Aufruf (im Projektordner):
##   godot --headless --fixed-fps 60 res://tests/power_up_test.tscn
## Exit-Code 0 = bestanden.

var _main: Node
var _p1: SumoPlayer
var _p2: SumoPlayer


func _ready() -> void:
	GameSettings.player_count = 2
	GameSettings.power_ups_enabled = false # Zufalls-Power-ups stören den Test
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	_p1 = _main.players[0]
	_p2 = _main.players[1]
	_run.call_deferred()


func _run() -> void:
	await _seconds(3.3) # Countdown abwarten
	var spawner: PowerUpSpawner = _main._spawner
	var base_mass := _p1.mass

	# Einsammeln: Power-up direkt auf Spieler 1 legen.
	spawner.spawn(PowerUp.Kind.HEAVY, _p1.global_position)
	await _seconds(0.2)
	_check(_p1.power_kind == PowerUp.Kind.HEAVY, "Spieler 1 sollte Schwergewicht haben")
	_check(is_equal_approx(_p1.mass, base_mass * _p1.heavy_mass_factor), "Masse sollte erhöht sein")
	_check(spawner.get_active().is_empty(), "Eingesammeltes Power-up sollte weg sein")

	# Schwere Bälle fliegen bei gleichem Stoß weniger weit.
	_p1.linear_velocity = Vector3.ZERO
	_p1.receive_push(Vector3.RIGHT * 6.0)
	await _seconds(0.05)
	print("Schwergewicht nach Stoß: %.2f m/s" % _p1.linear_velocity.length())
	_check(_p1.linear_velocity.length() < 3.5, "Schwergewicht sollte weniger Tempo bekommen")

	# Riesenwuchs ersetzt Schwergewicht und lässt den Ball wachsen.
	_p1.apply_power_up(PowerUp.Kind.GIANT, 1.0)
	await _seconds(0.5)
	print("Größe mit Riesenwuchs: %.2f" % _p1.size_factor)
	_check(is_equal_approx(_p1.size_factor, _p1.giant_scale), "Ball sollte gewachsen sein")
	_check(is_equal_approx(_p1.mass, base_mass * _p1.giant_mass_factor), "Masse für Riesenwuchs")
	await _seconds(1.2) # Wirkung läuft ab, Ball schrumpft wieder
	_check(_p1.power_kind == PowerUp.Kind.NONE, "Riesenwuchs sollte abgelaufen sein")
	_check(is_equal_approx(_p1.size_factor, 1.0), "Ball sollte wieder normal groß sein")
	_check(is_equal_approx(_p1.mass, base_mass), "Masse sollte wieder normal sein")

	# Turbo: Dash-Abklingzeit kürzer.
	_p1.apply_power_up(PowerUp.Kind.TURBO, 5.0)
	_tap(KEY_SHIFT)
	await _seconds(0.1)
	_check(_p1._dash_cooldown_left < _p1.dash_cooldown * 0.5, "Turbo sollte den Dash schneller aufladen")
	_p1.apply_power_up(PowerUp.Kind.NONE, 0.0)

	# Schockwelle: Spieler 2 steht neben Spieler 1 und muss wegfliegen.
	await _seconds(0.5)
	_p1.linear_velocity = Vector3.ZERO
	_p2.global_position = _p1.global_position + Vector3(3.0, 0.0, 0.0)
	_p2.linear_velocity = Vector3.ZERO
	await _seconds(0.1)
	var before := _p2.global_position.distance_to(_p1.global_position)
	spawner.spawn(PowerUp.Kind.SHOCKWAVE, _p1.global_position)
	await _seconds(0.3)
	var speed := _p2.linear_velocity.length()
	print("Abstand vorher %.1f m, Tempo von Spieler 2 nach Schockwelle: %.1f m/s" % [before, speed])
	_check(_p1.power_kind == PowerUp.Kind.NONE, "Schockwelle ist sofort vorbei")
	_check(speed > 5.0, "Spieler 2 sollte weggestoßen worden sein")

	# Zufällige Power-ups erscheinen, wenn eingeschaltet.
	spawner.enabled = true
	spawner.update(1000.0)
	_check(spawner.get_active().size() == 1, "Spawner sollte ein Power-up erzeugt haben")

	print("BESTANDEN")
	get_tree().quit(0)


func _seconds(time: float) -> Signal:
	return get_tree().create_timer(time, true, false, true).timeout


func _tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		if key == KEY_SHIFT:
			event.location = KEY_LOCATION_LEFT # Dash von Tastatur links
		Input.parse_input_event(event)
		await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("FEHLGESCHLAGEN: " + message)
		print("FEHLGESCHLAGEN: " + message)
		get_tree().quit(1)
