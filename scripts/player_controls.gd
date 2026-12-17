class_name PlayerControls
extends RefCounted
## Eingaben eines Spielers: ein Tastaturschema und/oder ein Gamepad.
##
## Die Eingaben werden direkt abgefragt statt über die InputMap. So gehört jedes
## Gamepad eindeutig einem Spieler, egal wie viele angeschlossen sind.
## Wer welches Gerät bekommt, entscheidet for_players() anhand der Auswahl in den
## Optionen (GameSettings.player_devices).
##
## Gamepad (Xbox-Bezeichnungen, PlayStation entsprechend):
##   linker Stick / Steuerkreuz = bewegen, rechter Stick = Kamera,
##   A = springen, X oder RB oder RT = Dash, B oder LB oder LT = Packen/Stemmen.

const STICK_DEADZONE := 0.2
const TRIGGER_THRESHOLD := 0.5
## Tasten, bei denen links und rechts getrennt belegt werden können.
const SIDED_KEYS: Array[int] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
## Ab diesem Bit steht in einer Belegung die Tastenseite (links/rechts).
const LOCATION_SHIFT := 32

## Deutsche Namen für Tasten, die Godot englisch benennt.
const KEY_NAMES := {
	KEY_SPACE: "Leertaste", KEY_SHIFT: "Shift", KEY_CTRL: "Strg", KEY_ALT: "Alt",
	KEY_ENTER: "Enter", KEY_KP_ENTER: "Num Enter", KEY_BACKSPACE: "Rücktaste",
	KEY_TAB: "Tab", KEY_DELETE: "Entf", KEY_INSERT: "Einfg", KEY_HOME: "Pos1",
	KEY_END: "Ende", KEY_PAGEUP: "Bild auf", KEY_PAGEDOWN: "Bild ab",
	KEY_UP: "Pfeil hoch", KEY_DOWN: "Pfeil runter", KEY_LEFT: "Pfeil links",
	KEY_RIGHT: "Pfeil rechts", KEY_CAPSLOCK: "Feststell",
	KEY_KP_0: "Num 0", KEY_KP_1: "Num 1", KEY_KP_2: "Num 2", KEY_KP_3: "Num 3",
	KEY_KP_4: "Num 4", KEY_KP_5: "Num 5", KEY_KP_6: "Num 6", KEY_KP_7: "Num 7",
	KEY_KP_8: "Num 8", KEY_KP_9: "Num 9", KEY_KP_PERIOD: "Num ,", KEY_KP_ADD: "Num +",
	KEY_KP_SUBTRACT: "Num -", KEY_KP_MULTIPLY: "Num *", KEY_KP_DIVIDE: "Num /",
}

## Aktion -> Liste von Tastenbelegungen. Leer heißt: keine Tastatur.
var keys: Dictionary = {}
## Welches Tastaturschema (0 = links, 1 = rechts), -1 = keins.
var keyboard := -1
## Gerätenummer des Gamepads, -1 heißt: kein Gamepad.
var joypad := -1


## Eingaben für alle Spieler eines Matches, nach der Geräteauswahl in den Optionen.
##
## Feste Auswahl gilt genau so. Bei "Automatisch" gilt: Gibt es genug freie
## Controller, bekommt jeder einen; sonst spielen die ersten Spieler an der
## Tastatur (erst links, dann rechts), die übrigen mit Controller. Übrige freie
## Tastaturschemata bekommen automatische Controller-Spieler zusätzlich.
## pads: angeschlossene Controller (Tests geben hier eigene vor).
static func for_players(count: int, pads: Array = Input.get_connected_joypads()) -> Array[PlayerControls]:
	var result: Array[PlayerControls] = []
	var free_pads: Array[int] = []
	free_pads.assign(pads)
	var free_keyboards: Array[int] = [0, 1]
	var auto_players: Array[int] = []

	for i in count:
		var controls := PlayerControls.new()
		var device := GameSettings.get_player_device(i)
		if device == GameSettings.DEVICE_AUTO:
			auto_players.append(i)
		elif device <= GameSettings.DEVICE_KEYBOARD_LEFT:
			controls.set_keyboard(GameSettings.DEVICE_KEYBOARD_LEFT - device)
			free_keyboards.erase(controls.keyboard)
		else:
			# Auch ein (noch) nicht verbundener Controller: Steckt man ihn ein, geht's los.
			controls.joypad = device
			free_pads.erase(device)
		result.append(controls)

	var keyboard_count := clampi(auto_players.size() - free_pads.size(), 0, free_keyboards.size())
	for j in auto_players.size():
		var controls := result[auto_players[j]]
		if j < keyboard_count:
			controls.set_keyboard(free_keyboards[j])
		elif j - keyboard_count < free_pads.size():
			controls.joypad = free_pads[j - keyboard_count]
	var spare_keyboards := free_keyboards.slice(keyboard_count)
	for j in range(keyboard_count, auto_players.size()):
		if spare_keyboards.is_empty():
			break
		result[auto_players[j]].set_keyboard(spare_keyboards.pop_front())
	return result


## Tastaturbelegung "links" (0) oder "rechts" (1) aus den Optionen.
## Physische Tasten: die Position zählt, nicht die Beschriftung (QWERTZ passt).
static func keyboard_scheme(index: int) -> Dictionary:
	if index < 0 or index >= GameSettings.key_bindings.size():
		return {}
	return GameSettings.key_bindings[index].duplicate(true)


## Belegung aus Tastencode und Seite (KEY_LOCATION_LEFT/RIGHT, sonst beide Seiten).
static func make_key(code: int, location := KEY_LOCATION_UNSPECIFIED) -> int:
	if not SIDED_KEYS.has(code):
		location = KEY_LOCATION_UNSPECIFIED
	return code | (int(location) << LOCATION_SHIFT)


static func key_code(binding: int) -> int:
	return binding & ((1 << LOCATION_SHIFT) - 1)


static func key_location(binding: int) -> KeyLocation:
	return (binding >> LOCATION_SHIFT) as KeyLocation


## Lesbarer Name einer Belegung, passend zum eigenen Tastaturlayout.
static func key_name(binding: int) -> String:
	var code := key_code(binding)
	var name: String
	if KEY_NAMES.has(code):
		name = KEY_NAMES[code]
	elif DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		# Ohne Fenster (Tests mit --headless) und im Browser kann Godot das
		# Tastaturlayout nicht nachschlagen: Dann gilt die US-Beschriftung.
		# Ausnahme: Die Taste "/" (US) ist auf deutschen Tastaturen das Minus.
		name = "- (US: /)" if code == KEY_SLASH else OS.get_keycode_string(code)
	else:
		var label := DisplayServer.keyboard_get_label_from_physical(code as Key)
		name = OS.get_keycode_string(label if label != KEY_NONE else code)
	match key_location(binding):
		KEY_LOCATION_LEFT:
			name += " links"
		KEY_LOCATION_RIGHT:
			name += " rechts"
	return name


## Kurzer Name der Bewegungstasten eines Schemas, z. B. "WASD" oder "Pfeiltasten".
static func move_keys_name(scheme: Dictionary) -> String:
	var codes: Array[int] = []
	for action in ["up", "left", "down", "right"]:
		codes.append(key_code(scheme[action][0]))
	if codes == [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]:
		return "Pfeiltasten"
	var names := PackedStringArray()
	var all_single := true
	for code in codes:
		var name := key_name(code)
		names.append(name)
		all_single = all_single and name.length() == 1
	return ("" if all_single else "/").join(names)


static func joypad_name(device: int) -> String:
	return "Controller %d" % (device + 1)


func set_keyboard(index: int) -> void:
	keyboard = index
	keys = keyboard_scheme(index)


func describe() -> String:
	var parts := PackedStringArray()
	if not keys.is_empty():
		parts.append(move_keys_name(keys))
	if joypad >= 0:
		var name := joypad_name(joypad)
		if not Input.get_connected_joypads().has(joypad):
			name += " (nicht verbunden)"
		parts.append(name)
	if parts.is_empty():
		return "Kein Eingabegerät - Controller anschließen!"
	return " + ".join(parts)


## Drückt der Spieler gerade irgendetwas? (Für die Geräte-Anzeige in den Optionen.)
func is_any_input() -> bool:
	return get_move().length() > 0.3 or absf(get_camera_axis()) > 0.3 \
		or is_jump_held() or is_dash_held()


## Bewegung: x = rechts, y = vorwärts. Die Länge ist höchstens 1.
func get_move() -> Vector2:
	var move := Vector2(_key_axis("left", "right"), _key_axis("down", "up"))
	if joypad >= 0:
		var stick := Vector2(
			Input.get_joy_axis(joypad, JOY_AXIS_LEFT_X),
			-Input.get_joy_axis(joypad, JOY_AXIS_LEFT_Y))
		if stick.length() > STICK_DEADZONE:
			move += stick
		move += Vector2(
			_button(JOY_BUTTON_DPAD_RIGHT) - _button(JOY_BUTTON_DPAD_LEFT),
			_button(JOY_BUTTON_DPAD_UP) - _button(JOY_BUTTON_DPAD_DOWN))
	return move.limit_length(1.0)


## Kamera drehen: -1 = links, +1 = rechts.
func get_camera_axis() -> float:
	var axis := _key_axis("cam_left", "cam_right")
	if joypad >= 0:
		var stick := Input.get_joy_axis(joypad, JOY_AXIS_RIGHT_X)
		if absf(stick) > STICK_DEADZONE:
			axis += stick
	return clampf(axis, -1.0, 1.0)


func is_jump_held() -> bool:
	return _key("jump") or (joypad >= 0 and Input.is_joy_button_pressed(joypad, JOY_BUTTON_A))


func is_dash_held() -> bool:
	if _key("dash"):
		return true
	if joypad < 0:
		return false
	return (Input.is_joy_button_pressed(joypad, JOY_BUTTON_X)
		or Input.is_joy_button_pressed(joypad, JOY_BUTTON_RIGHT_SHOULDER)
		or Input.get_joy_axis(joypad, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_THRESHOLD)


## Packen/Stemmen: B, LB oder LT am Controller.
func is_grab_held() -> bool:
	if _key("grab"):
		return true
	if joypad < 0:
		return false
	return (Input.is_joy_button_pressed(joypad, JOY_BUTTON_B)
		or Input.is_joy_button_pressed(joypad, JOY_BUTTON_LEFT_SHOULDER)
		or Input.get_joy_axis(joypad, JOY_AXIS_TRIGGER_LEFT) > TRIGGER_THRESHOLD)


func _key(action: String) -> bool:
	for binding: int in keys.get(action, []):
		if KeyState.is_pressed(binding):
			return true
	return false


func _key_axis(negative: String, positive: String) -> float:
	return float(_key(positive)) - float(_key(negative))


func _button(button: JoyButton) -> float:
	return 1.0 if Input.is_joy_button_pressed(joypad, button) else 0.0
