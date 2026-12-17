class_name OptionsMenu
extends CanvasLayer
## Optionsmenü: Lautstärke, Grafik, Spielgefühl und Tastenbelegung.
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


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_first_control.grab_focus.call_deferred()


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
		var key := key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
		assign_key(_listening[0], _listening[1], key)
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
## (auch beim anderen Spieler), bekommt diese die alte Taste: Die beiden tauschen.
func assign_key(player: int, action: String, key: Key) -> void:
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
	_choice_row("Kantenglättung", "msaa", ["Aus", "2x", "4x", "8x"])
	_check_row("Schatten", "shadows")

	_section("Spielgefühl")
	_slider_row("Bildschirmwackeln", "screen_shake")
	_check_row("Hitstop bei harten Treffern", "hitstop")

	for player in GameSettings.key_bindings.size():
		_section("Tastatur Spieler %d" % (player + 1))
		for action in GameSettings.KEY_ACTIONS:
			_key_row(player, action)
	_rows.add_child(_label(
		"Taste anklicken, dann neue Taste drücken (Esc bricht ab).\n" +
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


func _choice_row(title: String, setting: String, choices: Array[String]) -> OptionButton:
	var row := _row(title)
	var option := OptionButton.new()
	for choice in choices:
		option.add_item(choice)
	option.selected = GameSettings.get(setting)
	option.custom_minimum_size.x = 160
	option.item_selected.connect(func(index: int) -> void:
		GameSettings.set(setting, index)
		GameSettings.apply_settings())
	row.add_child(option)
	return option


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
		for key: Key in GameSettings.key_bindings[entry[0]][entry[1]]:
			names.append(PlayerControls.key_name(key))
		(entry[2] as Button).text = " / ".join(names)


func _reset_to_defaults() -> void:
	GameSettings.reset_options()
	GameSettings.apply_settings()
	# Am einfachsten: Menü mit den neuen Werten neu aufbauen.
	for child in get_children():
		child.queue_free()
	_key_buttons.clear()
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
