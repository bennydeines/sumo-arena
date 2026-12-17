extends Node
## Test des Optionsmenüs ohne Grafik: Tastenbelegung (mit Tauschen), Lautstärke,
## Speichern und Laden, Bildschirmwackeln aus, Optionen aus der Pause.
## Benutzt eine eigene Einstellungsdatei, die echten Einstellungen bleiben unberührt.
##
## Aufruf (im Projektordner):
##   godot --headless --fixed-fps 60 res://tests/options_test.tscn
## Exit-Code 0 = bestanden.

const TEST_FILE := "user://test_settings.cfg"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameSettings.save_path = TEST_FILE
	DirAccess.remove_absolute(TEST_FILE)
	GameSettings.reset_options()
	_run.call_deferred()


func _run() -> void:
	await _test_rebinding_and_saving()
	await _test_screen_shake_off()
	await _test_options_from_pause()
	DirAccess.remove_absolute(TEST_FILE)
	print("BESTANDEN")
	get_tree().quit(0)


func _test_rebinding_and_saving() -> void:
	var options := OptionsMenu.new()
	add_child(options)
	await get_tree().process_frame

	# Springen von Spieler 1 auf J legen: Knopf drücken, dann Taste drücken.
	await _rebind(options, 0, "jump", KEY_J)
	_check(GameSettings.key_bindings[0]["jump"] == [KEY_J], "Springen sollte auf J liegen")
	_check(PlayerControls.keyboard_scheme(0)["jump"] == [KEY_J], "Steuerung sollte J benutzen")

	# Pfeil hoch gehört Spieler 2: Die beiden Belegungen tauschen.
	await _rebind(options, 0, "jump", KEY_UP)
	_check(GameSettings.key_bindings[0]["jump"] == [KEY_UP], "Springen sollte auf Pfeil hoch liegen")
	_check(GameSettings.key_bindings[1]["up"] == [KEY_J], "Spieler 2 sollte J für vorwärts bekommen")
	print("Tausch: P1 Springen = %s, P2 Vorwärts = %s" % [
		PlayerControls.key_name(KEY_UP), PlayerControls.key_name(KEY_J)])

	# Lautstärke wirkt sofort auf den Audio-Bus.
	GameSettings.music_volume = 0.5
	GameSettings.apply_settings()
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))
	print("Musik bei 50 %%: %.1f dB" % music_db)
	_check(absf(music_db - (GameSettings.MUSIC_BASE_DB - 6.02)) < 0.1, "Musik sollte 6 dB leiser sein")

	# Schließen speichert. Werte verstellen, laden: alles wieder da.
	options.close()
	await get_tree().process_frame
	_check(FileAccess.file_exists(TEST_FILE), "Einstellungen sollten gespeichert sein")
	GameSettings.reset_options()
	GameSettings.load_settings()
	_check(is_equal_approx(GameSettings.music_volume, 0.5), "Musiklautstärke sollte geladen werden")
	_check(GameSettings.key_bindings[0]["jump"] == [KEY_UP], "Tastenbelegung sollte geladen werden")

	# Standard wiederherstellen.
	options = OptionsMenu.new()
	add_child(options)
	await get_tree().process_frame
	options._reset_to_defaults()
	_check(GameSettings.key_bindings[0]["jump"] == [KEY_SPACE], "Standard: Springen auf Leertaste")
	_check(is_equal_approx(GameSettings.music_volume, 0.8), "Standard: Musik 80 %")
	options.close()
	await get_tree().process_frame


func _test_screen_shake_off() -> void:
	GameSettings.screen_shake = 0.0
	var camera := FollowCamera.new()
	add_child(camera)
	camera.add_trauma(1.0)
	_check(camera._trauma == 0.0, "Ohne Bildschirmwackeln darf die Kamera nicht wackeln")
	camera.queue_free()
	GameSettings.screen_shake = 1.0


func _test_options_from_pause() -> void:
	GameSettings.player_count = 2
	GameSettings.arena_choice = 0
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _seconds(0.5)
	await _press_key(KEY_ESCAPE)
	_check(get_tree().paused, "Spiel sollte pausiert sein")
	await _press_key(KEY_O)
	_check(main._options != null, "Optionen sollten aus der Pause aufgehen")
	await _press_key(KEY_ESCAPE)
	_check(main._options == null, "Esc sollte die Optionen schließen")
	_check(get_tree().paused, "Nach den Optionen sollte das Spiel noch pausiert sein")
	await _press_key(KEY_ESCAPE)
	_check(not get_tree().paused, "Esc sollte die Pause beenden")
	main.queue_free()
	await get_tree().process_frame


func _rebind(options: OptionsMenu, player: int, action: String, key: Key) -> void:
	for entry in options._key_buttons:
		if entry[0] == player and entry[1] == action:
			(entry[2] as Button).pressed.emit()
	await get_tree().process_frame
	await _press_key(key)


func _press_key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func _seconds(time: float) -> Signal:
	return get_tree().create_timer(time, true, false, true).timeout


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("FEHLGESCHLAGEN: " + message)
		print("FEHLGESCHLAGEN: " + message)
		get_tree().quit(1)
