extends Node
## Autoload "KeyState": merkt sich, welche Tasten gerade gedrückt sind,
## auch getrennt nach links und rechts (Shift, Strg, Alt).
##
## Godot kann zwar fragen "ist Shift gedrückt?", aber nicht "ist die RECHTE
## Shift-Taste gedrückt?". Teilen sich zwei Spieler eine Tastatur, braucht man
## genau das: Spieler 1 dasht mit Shift links, Spieler 2 mit Shift rechts.
## Darum lesen wir hier die Tasten-Ereignisse mit.
##
## Eine Tastenbelegung ist eine Zahl: der physische Tastencode, bei Seiten-Tasten
## zusätzlich die Seite (siehe PlayerControls.make_key).

## Belegung (mit Seite) -> true, solange gedrückt.
var _pressed := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or key_event.echo or key_event.location == KEY_LOCATION_UNSPECIFIED:
		return
	var code := key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	var binding := PlayerControls.make_key(code, key_event.location)
	if key_event.pressed:
		_pressed[binding] = true
	else:
		_pressed.erase(binding)


func _notification(what: int) -> void:
	# Wechselt man das Fenster, kommt das Loslassen nie an: lieber alles vergessen.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pressed.clear()


func is_pressed(binding: int) -> bool:
	if PlayerControls.key_location(binding) == KEY_LOCATION_UNSPECIFIED:
		return Input.is_physical_key_pressed(PlayerControls.key_code(binding))
	return _pressed.has(binding)
