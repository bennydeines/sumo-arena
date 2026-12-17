extends Node
## Test der Eisscholle ohne Grafik: rutschiger Boden, Windböe, Arena-Auswahl im Menü.
##
## Aufruf (im Projektordner):
##   godot --headless --fixed-fps 60 res://tests/arena_test.tscn
## Exit-Code 0 = bestanden.

const ICE := 1


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_menu_cycles_arenas()
	await _test_ice_arena()
	print("BESTANDEN")
	get_tree().quit(0)


func _test_menu_cycles_arenas() -> void:
	GameSettings.arena_choice = 0
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	var seen: Array[String] = []
	for i in GameSettings.ARENAS.size() + 1:
		menu._cycle_arena()
		await get_tree().process_frame
		seen.append(GameSettings.arena_choice_name())
	print("Menü-Reihenfolge: ", seen)
	_check(seen == ["Eisscholle", "Tempelgarten", "Bambusmühle", "Zufall", "Dohyō"],
		"Arena-Knopf sollte alle Arenen, dann Zufall, dann wieder Dohyō durchlaufen")
	menu.queue_free()
	await get_tree().process_frame


func _test_ice_arena() -> void:
	GameSettings.player_count = 2
	GameSettings.arena_choice = ICE
	GameSettings.power_ups_enabled = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var arena: Arena = main.arena
	var p1: SumoPlayer = main.players[0]
	var p2: SumoPlayer = main.players[1]
	_check(arena.display_name == "Eisscholle", "Die Eisscholle sollte geladen sein")
	_check(p1.ground_drag_factor < 1.0 and p1.move_accel_factor < 1.0, "Spieler sollten rutschen")

	await _seconds(3.3) # Countdown
	# Windböe sofort auslösen statt 10 Sekunden zu warten.
	arena._next_wind_time = 0.0
	await _seconds(0.1)
	_check(arena.wind_phase == Arena.WindPhase.WARNING, "Sturm sollte angekündigt sein")
	_check(arena.wind == Vector3.ZERO, "Während der Ankündigung weht noch kein Wind")
	var start1 := p1.global_position
	var start2 := p2.global_position

	await _seconds(arena.wind_warning_time + arena.wind_duration * 0.5)
	_check(arena.wind_phase == Arena.WindPhase.BLOWING, "Wind sollte wehen")
	var direction := arena.wind.normalized()
	var moved1 := (p1.global_position - start1).dot(direction)
	var moved2 := (p2.global_position - start2).dot(direction)
	print("Windböe: Spieler 1 %.1f m, Spieler 2 %.1f m in Windrichtung verschoben" % [moved1, moved2])
	_check(moved1 > 0.5 and moved2 > 0.5, "Wind sollte beide Spieler verschieben")

	await _seconds(arena.wind_duration * 0.6)
	_check(arena.wind_phase == Arena.WindPhase.CALM and arena.wind == Vector3.ZERO, "Böe sollte vorbei sein")
	main.queue_free()


func _seconds(time: float) -> Signal:
	return get_tree().create_timer(time, true, false, true).timeout


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("FEHLGESCHLAGEN: " + message)
		print("FEHLGESCHLAGEN: " + message)
		get_tree().quit(1)
