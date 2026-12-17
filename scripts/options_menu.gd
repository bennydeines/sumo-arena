class_name OptionsMenu
extends CanvasLayer
## Optionsmenü: Lautstärke, Grafik, Spielgefühl, Eingabegeräte und Tastenbelegung.
##
## Wird über Hauptmenü und Pause geöffnet (OptionsMenu.new() als Kind hinzufügen).
## Änderungen wirken sofort; beim Schließen wird gespeichert und closed gesendet.
## Bedienbar mit Maus, Tastatur und Controller (B / Esc = zurück).

signal closed

const LABEL_WIDTH := 330.0

var _first_control: Control
var _back_button: Button
## Tastenknöpfe: [Spieler, Aktion, Button]
var _key_buttons: Array[Array] = []
## Wartet gerade auf einen Tastendruck: [Spieler, Aktion, Button] oder leer.
var _listening: Array = []
var _rows: VBoxContainer
## Grafik-Schnellwahl und die drei Einzeloptionen, die sie setzt (Einstellung -> OptionButton).
var _quality_option: OptionButton
var _graphics_options := {}
## Geräteauswahl pro Spieler: [OptionButton, Status-Label]
var _device_rows: Array[Array] = []
## Aktuelle Geräteverteilung, damit die Anzeige zeigt, wer gerade drückt.
var _device_controls: Array[PlayerControls] = []


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_first_control.grab_focus.call_deferred()
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void:
		_refresh_devices())


func _process(_delta: float) -> void:
	# Leuchtpunkt neben dem Spieler, dessen Gerät gerade benutzt wird.
	for player in _device_rows.size():
		var status: Label = _device_rows[player][1]
		var active := player < _device_controls.size() and _device_controls[player].is_any_input()
		status.modulate.a = 1.0 if active else 0.55


func _input(event: InputEvent) -> void:
	if _listening.is_empty():
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	get_viewport().set_input_as_handled()
	var button: Button = _listening[2]
	if key_event.physical_keycode == KEY_ESCAPE:
		_listening = []
		_refresh_key_buttons()
	else:
		var code := key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
		# Bei Shift, Strg und Alt merken wir uns auch die Seite (links/rechts).
		assign_key(_listening[0], _listening[1], PlayerControls.make_key(code, key_event.location))
		_listening = []
		Sfx.play(&"tick")
	button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	GameSettings.save_settings()
	closed.emit()
	queue_free()


## Weist einer Aktion eine Taste zu. Gehört die Taste schon einer anderen Aktion
## (auch im anderen Schema), bekommt diese die alte Taste: Die beiden tauschen.
## scheme: 0 = Tastatur links, 1 = Tastatur rechts.
func assign_key(scheme: int, action: String, key: int) -> void:
	var player := scheme
	var bindings := GameSettings.key_bindings
	var old_keys: Array = bindings[player][action]
	for other_player in bindings.size():
		for other_action: String in bindings[other_player]:
			if other_player == player and other_action == action:
				continue
			if bindings[other_player][other_action].has(key):
				bindings[other_player][other_action] = old_keys.duplicate()
	bindings[player][action] = [key]
	_refresh_key_buttons()
	_refresh_devices()


# --- Aufbau -------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 220)
	margin.add_theme_constant_override("margin_right", 220)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	margin.add_child(panel)
	var inner := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(inner)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	inner.add_child(layout)

	layout.add_child(_label("OPTIONEN", 40, Color(1.0, 0.85, 0.55)))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true # mit Controller durchscrollen
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)

	_section("Audio")
	_first_control = _slider_row("Gesamtlautstärke", "master_volume")
	_slider_row("Effekte", "sfx_volume")
	_slider_row("Musik", "music_volume")

	_section("Grafik")
	_check_row("Vollbild", "fullscreen")
	_check_row("VSync (gegen Bildreißen)", "vsync")
	_quality_row()
	_graphics_options["msaa"] = _choice_row("Kantenglättung", "msaa", ["Aus", "2x", "4x", "8x"])
	_graphics_options["shadow_quality"] = _choice_row("Schatten", "shadow_quality", ["Aus", "Schnell", "Schön"])
	_graphics_options["render_scale"] = _choice_row("3D-Auflösung", "render_scale", ["100 %", "85 %", "70 %", "50 %"])
	_rows.add_child(_label(
		"Das Spiel startet mit \"Niedrig\", damit es überall flüssig läuft.\n" +
		"Läuft es gut, probier \"Mittel\" oder \"Hoch\" (die Anzeigen am Bildrand bleiben immer scharf).",
		16, Color(1, 1, 1, 0.7)))

	_section("Spielgefühl")
	_slider_row("Bildschirmwackeln", "screen_shake")
	_check_row("Hitstop bei harten Treffern", "hitstop")

	_section("Eingabegeräte")
	_rows.add_child(_label(
		"Wer spielt womit? Zwei Spieler können sich eine Tastatur teilen (links/rechts).\n" +
		"Drück etwas auf deinem Gerät: Der Punkt bei deinem Spieler leuchtet auf.",
		16, Color(1, 1, 1, 0.7)))
	for player in GameSettings.MAX_PLAYERS:
		_device_row(player)
	_refresh_devices()

	for scheme in GameSettings.key_bindings.size():
		_section("Tastenbelegung: " + GameSettings.KEYBOARD_NAMES[scheme])
		for action in GameSettings.KEY_ACTIONS:
			_key_row(scheme, action)
	_rows.add_child(_label(
		"Taste anklicken, dann neue Taste drücken (Esc bricht ab).\n" +
		"Shift, Strg und Alt: linke und rechte Taste zählen getrennt.\n" +
		"Controller: Stick bewegen, A springen, X/RB/RT Dash, rechter Stick Kamera.",
		16, Color(1, 1, 1, 0.7)))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(buttons)
	var reset := _button("Standard wiederherstellen")
	reset.pressed.connect(_reset_to_defaults)
	buttons.add_child(reset)
	_back_button = _button("Zurück")
	_back_button.pressed.connect(close)
	buttons.add_child(_back_button)


func _section(title: String) -> void:
	var label := _label(title, 24, Color(1.0, 0.85, 0.55))
	label.custom_minimum_size.y = 44
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_rows.add_child(label)


func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := _label(title, 20, Color.WHITE)
	label.custom_minimum_size.x = LABEL_WIDTH
	row.add_child(label)
	_rows.add_child(row)
	return row


## Schieberegler 0–100 % für eine Einstellung zwischen 0 und 1.
func _slider_row(title: String, setting: String) -> HSlider:
	var row := _row(title)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(320, 32)
	slider.value = GameSettings.get(setting)
	row.add_child(slider)
	var value_label := _label("", 20, Color.WHITE)
	row.add_child(value_label)
	var update := func(value: float) -> void:
		value_label.text = "%d %%" % roundi(value * 100.0)
		GameSettings.set(setting, value)
		GameSettings.apply_settings()
	update.call(slider.value)
	slider.value_changed.connect(update)
	# Kurzer Ton zum Probehören der neuen Lautstärke.
	slider.drag_ended.connect(func(_changed: bool) -> void: Sfx.play(&"tick"))
	return slider


func _check_row(title: String, setting: String) -> CheckButton:
	var row := _row(title)
	var check := CheckButton.new()
	check.button_pressed = GameSettings.get(setting)
	check.toggled.connect(func(on: bool) -> void:
		GameSettings.set(setting, on)
		GameSettings.apply_settings())
	row.add_child(check)
	return check


## Schnellwahl Niedrig/Mittel/Hoch. Stellt man eine der drei Einzeloptionen
## anders ein, steht hier "Eigene".
func _quality_row() -> void:
	var row := _row("Qualität")
	_quality_option = OptionButton.new()
	for preset in GameSettings.GRAPHICS_PRESETS:
		_quality_option.add_item(preset["name"])
	_quality_option.add_item("Eigene")
	_quality_option.set_item_disabled(GameSettings.GRAPHICS_PRESETS.size(), true)
	_quality_option.custom_minimum_size.x = 160
	_quality_option.item_selected.connect(func(index: int) -> void:
		GameSettings.apply_graphics_preset(index)
		for setting: String in _graphics_options:
			(_graphics_options[setting] as OptionButton).selected = GameSettings.get(setting)
		GameSettings.apply_settings())
	row.add_child(_quality_option)
	_update_quality_option()


func _update_quality_option() -> void:
	if _quality_option == null:
		return
	var preset := GameSettings.get_graphics_preset()
	_quality_option.selected = preset if preset >= 0 else GameSettings.GRAPHICS_PRESETS.size()


func _choice_row(title: String, setting: String, choices: Array[String]) -> OptionButton:
	var row := _row(title)
	var option := OptionButton.new()
	for choice in choices:
		option.add_item(choice)
	option.selected = GameSettings.get(setting)
	option.custom_minimum_size.x = 160
	option.item_selected.connect(func(index: int) -> void:
		GameSettings.set(setting, index)
		GameSettings.apply_settings()
		_update_quality_option())
	row.add_child(option)
	return option


func _device_row(player: int) -> void:
	var row := _row("Spieler %d" % (player + 1))
	var option := OptionButton.new()
	option.custom_minimum_size.x = 330
	option.add_theme_font_size_override("font_size", 20)
	option.item_selected.connect(func(index: int) -> void:
		GameSettings.set_player_device(player, option.get_item_metadata(index))
		Sfx.play(&"tick")
		_refresh_devices())
	row.add_child(option)
	var status := _label("", 20, GameSettings.PLAYER_COLORS[player].lightened(0.3))
	row.add_child(status)
	_device_rows.append([option, status])


## Auswahllisten und Statusanzeige neu füllen (nach Änderungen oder Ein-/Ausstecken).
func _refresh_devices() -> void:
	var pads := Input.get_connected_joypads()
	var pad_count := 4
	for pad in pads:
		pad_count = maxi(pad_count, pad + 1)
	var devices: Array[int] = [GameSettings.DEVICE_AUTO,
		GameSettings.DEVICE_KEYBOARD_LEFT, GameSettings.DEVICE_KEYBOARD_RIGHT]
	devices.append_array(range(pad_count))

	var count := GameSettings.player_count
	_device_controls = PlayerControls.for_players(count)
	for player in _device_rows.size():
		var option: OptionButton = _device_rows[player][0]
		var status: Label = _device_rows[player][1]
		option.clear()
		var chosen := GameSettings.get_player_device(player)
		if not devices.has(chosen):
			devices.append(chosen)
		# Geräte stehen in den Metadaten: IDs dürfen bei OptionButton nicht negativ sein.
		for device in devices:
			option.add_item(GameSettings.device_name(device))
			option.set_item_metadata(option.item_count - 1, device)
			if device == chosen:
				option.select(option.item_count - 1)
		if player >= count:
			status.text = "spielt bei %d Spielern nicht mit" % count
		elif chosen == GameSettings.DEVICE_AUTO:
			status.text = "●  " + _device_controls[player].describe()
		else:
			status.text = "●"


func _key_row(player: int, action: String) -> void:
	var row := _row(GameSettings.KEY_ACTION_NAMES[action])
	var button := _button("")
	button.custom_minimum_size.x = 260
	button.pressed.connect(func() -> void:
		_refresh_key_buttons()
		_listening = [player, action, button]
		button.text = "Taste drücken …")
	row.add_child(button)
	_key_buttons.append([player, action, button])
	_refresh_key_buttons()


func _refresh_key_buttons() -> void:
	for entry in _key_buttons:
		var names := PackedStringArray()
		for key: int in GameSettings.key_bindings[entry[0]][entry[1]]:
			names.append(PlayerControls.key_name(key))
		(entry[2] as Button).text = " / ".join(names)


func _reset_to_defaults() -> void:
	GameSettings.reset_options()
	GameSettings.apply_settings()
	# Am einfachsten: Menü mit den neuen Werten neu aufbauen.
	for child in get_children():
		child.queue_free()
	_key_buttons.clear()
	_device_rows.clear()
	_graphics_options.clear()
	_listening = []
	_build()
	_back_button.grab_focus.call_deferred()


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 20)
	button.custom_minimum_size.y = 40
	button.pressed.connect(Sfx.play.bind(&"tick"))
	return button


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
