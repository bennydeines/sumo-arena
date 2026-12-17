class_name PlayerControls
extends RefCounted
## Eingaben eines Spielers: ein Tastaturschema und/oder ein Gamepad.
##
## Die Eingaben werden direkt abgefragt statt über die InputMap. So gehört jedes
## Gamepad eindeutig einem Spieler, egal wie viele angeschlossen sind.
##
## Gamepad (Xbox-Bezeichnungen, PlayStation entsprechend):
##   linker Stick / Steuerkreuz = bewegen, rechter Stick = Kamera,
##   A = springen, X oder RB oder RT = Dash.

const STICK_DEADZONE := 0.2
const TRIGGER_THRESHOLD := 0.5

## Aktion -> Liste physischer Tasten. Leer heißt: keine Tastatur.
var keys: Dictionary = {}
## Gerätenummer des Gamepads, -1 heißt: kein Gamepad.
var joypad := -1


## Tastaturbelegung für Spieler 1 und 2. Spieler 3 und 4 brauchen ein Gamepad.
## Physische Tasten: die Position zählt, nicht die Beschriftung (QWERTZ passt).
static func keyboard_scheme(index: int) -> Dictionary:
	match index:
		0:
			return {
				"up": [KEY_W], "down": [KEY_S], "left": [KEY_A], "right": [KEY_D],
				"cam_left": [KEY_Q], "cam_right": [KEY_E],
				"jump": [KEY_SPACE], "dash": [KEY_SHIFT],
			}
		1:
			return {
				"up": [KEY_UP], "down": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT],
				"cam_left": [KEY_COMMA], "cam_right": [KEY_PERIOD],
				"jump": [KEY_ENTER, KEY_KP_ENTER], "dash": [KEY_CTRL],
			}
	return {}


func describe() -> String:
	var parts := PackedStringArray()
	if not keys.is_empty():
		parts.append("WASD" if keys["up"].has(KEY_W) else "Pfeiltasten")
	if joypad >= 0:
		parts.append("Controller %d" % (joypad + 1))
	if parts.is_empty():
		return "Kein Eingabegerät - Controller anschließen!"
	return " + ".join(parts)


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


func _key(action: String) -> bool:
	for key: Key in keys.get(action, []):
		if Input.is_physical_key_pressed(key):
			return true
	return false


func _key_axis(negative: String, positive: String) -> float:
	return float(_key(positive)) - float(_key(negative))


func _button(button: JoyButton) -> float:
	return 1.0 if Input.is_joy_button_pressed(joypad, button) else 0.0
