extends Node
## Test des Optionsmenüs ohne Grafik: Tastenbelegung (mit Tauschen), Lautstärke,
## Speichern und Laden, Bildschirmwackeln aus, Optionen aus der Pause,
## Verteilung der Eingabegeräte und getrennte linke/rechte Shift-Tasten.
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
	_test_device_assignment()
	await _test_shared_keyboard()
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
	_check(GameSettings.get_graphics_preset() == 0, "Standard: Grafik Niedrig")
	_check(GameSettings.shadow_quality == GameSettings.SHADOW_OFF and GameSettings.msaa == 0,
		"Niedrig: keine Schatten, keine Kantenglättung")
	# Schnellwahl Hoch setzt alle drei, eine Einzeländerung macht daraus "Eigene".
	options._quality_option.item_selected.emit(2)
	_check(GameSettings.shadow_quality == GameSettings.SHADOW_FINE and GameSettings.render_scale == 0,
		"Hoch: schöne Schatten, volle Auflösung")
	_check((options._graphics_options["msaa"] as OptionButton).selected == 2, "Anzeige der Kantenglättung folgt")
	(options._graphics_options["msaa"] as OptionButton).item_selected.emit(1)
	_check(options._quality_option.selected == 3, "Nach Einzeländerung: Eigene")
	# Alte Datei (ohne Grafik-Version) mit Hoch: Es bleibt bei Niedrig.
	var old := ConfigFile.new()
	old.set_value("video", "msaa", 2)
	old.set_value("video", "shadows", true)
	old.save(TEST_FILE)
	GameSettings.reset_options()
	GameSettings.load_settings()
	_check(GameSettings.get_graphics_preset() == 0, "Alte Grafikeinstellungen werden durch Niedrig ersetzt")
	GameSettings.reset_options()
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


## Wer bekommt welches Gerät? (Controller werden hier vorgegeben, nicht echt angesteckt.)
func _test_device_assignment() -> void:
	GameSettings.reset_options()
	var k := GameSettings.DEVICE_KEYBOARD_LEFT

	# Beide an der Tastatur.
	var c := PlayerControls.for_players(2, [])
	_check(c[0].keyboard == 0 and c[1].keyboard == 1, "Ohne Controller: links und rechts an der Tastatur")
	_check(c[0].joypad < 0 and c[1].joypad < 0, "Ohne Controller: kein Pad")

	# Tastatur und Controller.
	c = PlayerControls.for_players(2, [0])
	_check(c[0].keyboard == 0 and c[0].joypad < 0, "1 Controller: Spieler 1 an der Tastatur")
	_check(c[1].joypad == 0, "1 Controller: Spieler 2 mit Controller 1")

	# Beide mit Controller (die Tastatur bleibt zusätzlich nutzbar).
	c = PlayerControls.for_players(2, [0, 3])
	_check(c[0].joypad == 0 and c[1].joypad == 3, "2 Controller: jeder einen")

	# 4 Spieler, 1 Controller: zwei an der Tastatur, einer mit Pad, einer ohne.
	c = PlayerControls.for_players(4, [0])
	_check(c[0].keyboard == 0 and c[1].keyboard == 1 and c[2].joypad == 0, "4 Spieler: Tastatur, Tastatur, Pad")
	_check(c[3].joypad < 0 and c[3].keys.is_empty(), "4 Spieler: der vierte braucht einen Controller")

	# Feste Wahl: Spieler 1 nimmt Controller 1, Spieler 2 die rechte Tastaturhälfte.
	GameSettings.set_player_device(0, 0)
	GameSettings.set_player_device(1, k - 1)
	c = PlayerControls.for_players(2, [0, 1])
	_check(c[0].joypad == 0 and c[0].keys.is_empty(), "Feste Wahl: Spieler 1 nur mit Controller 1")
	_check(c[1].keyboard == 1 and c[1].joypad < 0, "Feste Wahl: Spieler 2 nur Tastatur rechts")
	print("Feste Wahl: P1 = %s, P2 = %s" % [c[0].describe(), c[1].describe()])

	# Ein Gerät gehört nur einem Spieler: Wählt Spieler 2 Controller 1, wird Spieler 1 automatisch.
	GameSettings.set_player_device(1, 0)
	_check(GameSettings.get_player_device(0) == GameSettings.DEVICE_AUTO, "Doppelte Wahl wird aufgelöst")

	# Speichern und Laden.
	GameSettings.save_settings()
	GameSettings.reset_options()
	GameSettings.load_settings()
	_check(GameSettings.get_player_device(1) == 0, "Geräteauswahl sollte geladen werden")
	GameSettings.reset_options()


## Zwei Spieler an einer Tastatur: Shift links ist Dash links, Shift rechts Springen rechts.
func _test_shared_keyboard() -> void:
	GameSettings.reset_options()
	var c := PlayerControls.for_players(2, [])
	await _set_sided_key(KEY_SHIFT, KEY_LOCATION_RIGHT, true)
	_check(c[1].is_jump_held() and not c[0].is_dash_held(), "Shift rechts: nur Spieler 2 springt")
	await _set_sided_key(KEY_SHIFT, KEY_LOCATION_LEFT, true)
	_check(c[0].is_dash_held() and c[1].is_jump_held() and not c[1].is_dash_held(),
		"Beide Shift-Tasten: links dasht, rechts springt")
	await _set_sided_key(KEY_SHIFT, KEY_LOCATION_RIGHT, false)
	_check(c[0].is_dash_held() and not c[1].is_jump_held(), "Shift rechts los: Spieler 2 springt nicht mehr")
	await _set_sided_key(KEY_SHIFT, KEY_LOCATION_LEFT, false)
	_check(not c[0].is_dash_held(), "Shift los: niemand dasht")
	# Strg und Alt sind nicht belegt (Strg + W schließt im Browser den Tab).
	for scheme in GameSettings.DEFAULT_KEYS:
		for action: String in scheme:
			for binding: int in scheme[action]:
				var code := PlayerControls.key_code(binding)
				_check(code != KEY_CTRL and code != KEY_ALT and code != KEY_META,
					"Standardbelegung ohne Strg/Alt: %s" % action)
	await _set_sided_key(KEY_F, KEY_LOCATION_UNSPECIFIED, true)
	_check(c[0].is_grab_held() and not c[1].is_grab_held(), "F: Spieler 1 packt")
	await _set_sided_key(KEY_F, KEY_LOCATION_UNSPECIFIED, false)
	await _set_sided_key(KEY_ENTER, KEY_LOCATION_UNSPECIFIED, true)
	_check(c[1].is_grab_held() and not c[0].is_grab_held(), "Enter: Spieler 2 packt")
	await _set_sided_key(KEY_ENTER, KEY_LOCATION_UNSPECIFIED, false)

	# Neu belegen mit Seite: Strg links wird als "Strg links" gespeichert.
	var options := OptionsMenu.new()
	add_child(options)
	await get_tree().process_frame
	await _rebind(options, 0, "dash", KEY_CTRL, KEY_LOCATION_LEFT)
	var binding: int = GameSettings.key_bindings[0]["dash"][0]
	_check(PlayerControls.key_name(binding) == "Strg links", "Belegung sollte 'Strg links' heißen")
	print("Neu belegt: Dash links = %s, Springen rechts = %s" % [
		PlayerControls.key_name(binding),
		PlayerControls.key_name(GameSettings.key_bindings[1]["jump"][0])])
	options.close()
	await get_tree().process_frame
	GameSettings.reset_options()


func _set_sided_key(key: Key, location: KeyLocation, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.location = location
	event.pressed = pressed
	Input.parse_input_event(event)
	await get_tree().process_frame


func _rebind(options: OptionsMenu, player: int, action: String, key: Key,
		location := KEY_LOCATION_UNSPECIFIED) -> void:
	for entry in options._key_buttons:
		if entry[0] == player and entry[1] == action:
			(entry[2] as Button).pressed.emit()
	await get_tree().process_frame
	await _press_key(key, location)


func _press_key(key: Key, location := KEY_LOCATION_UNSPECIFIED) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.location = location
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
