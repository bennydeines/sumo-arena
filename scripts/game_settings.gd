extends Node
## Globale Einstellungen (Autoload "GameSettings").
##
## Hält Match-Regeln (Spielerzahl, Arena ...) und Optionen (Lautstärke, Grafik,
## Tastenbelegung). Alles wird in user://settings.cfg gespeichert und beim Start
## geladen. Unter Windows liegt die Datei in
## %APPDATA%\Godot\app_userdata\Sumo Arena\settings.cfg.

## Wird nach apply_settings() gesendet, damit offene Szenen Grafik nachziehen.
signal settings_changed

const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const CPU_DIFFICULTY_NAMES: Array[String] = ["Leicht", "Mittel", "Schwer"]

const PLAYER_COLORS: Array[Color] = [
	Color(0.92, 0.26, 0.21), # Rot
	Color(0.22, 0.47, 0.96), # Blau
	Color(0.30, 0.78, 0.32), # Grün
	Color(0.98, 0.78, 0.18), # Gelb
]

## Alle Arenen. Neue Arena: Szene mit arena.gd bauen und hier eintragen.
const ARENAS: Array[Dictionary] = [
	{"name": "Dohyō", "scene": "res://scenes/arena.tscn"},
	{"name": "Eisscholle", "scene": "res://scenes/arena_ice.tscn"},
	{"name": "Tempelgarten", "scene": "res://scenes/arena_garden.tscn"},
	{"name": "Bambusmühle", "scene": "res://scenes/arena_mill.tscn"},
]

## Tastenaktionen in der Reihenfolge, wie sie im Optionsmenü erscheinen.
const KEY_ACTIONS: Array[String] = ["up", "down", "left", "right", "jump", "dash", "grab", "cam_left", "cam_right"]
const KEY_ACTION_NAMES := {
	"up": "Vorwärts", "down": "Rückwärts", "left": "Links", "right": "Rechts",
	"jump": "Springen", "dash": "Dash", "grab": "Packen / Stemmen",
	"cam_left": "Kamera links", "cam_right": "Kamera rechts",
}
## Die zwei Tastaturschemata. Teilen sich zwei Spieler eine Tastatur, nimmt
## einer die linke, der andere die rechte Hälfte.
const KEYBOARD_NAMES: Array[String] = ["Tastatur links", "Tastatur rechts"]
## Standardbelegung (physische Tasten, also unabhängig von QWERTZ/QWERTY).
## Gedacht für zwei Spieler an einer Tastatur, jeder mit einer Hand:
## - Links: WASD laufen, Daumen auf der Leertaste, kleiner Finger auf Shift links.
##   Packen mit F (Zeigefinger).
## - Rechts: Pfeiltasten laufen. Auf dem Laptop liegen Shift rechts (Springen),
##   die Minus-Taste (Dash) und Enter (Packen) direkt über den Pfeilen; mit
##   Ziffernblock sind es Num 0, Num , und Num Enter neben den Pfeilen.
## Strg und Alt sind absichtlich nicht belegt: Im Browser schließt Strg + W
## (W drückt ja der linke Spieler) sonst den Tab, und das lässt sich nicht abfangen.
## Shift ist eine Sondertaste mit eigener Leitung: Sie "verschluckt" sich nicht,
## auch wenn viele Tasten gleichzeitig gedrückt sind (kein Ghosting).
## Bei Shift/Strg/Alt steht ab Bit 32 die Seite (siehe PlayerControls.make_key).
const DEFAULT_KEYS: Array[Dictionary] = [
	{
		"up": [KEY_W], "down": [KEY_S], "left": [KEY_A], "right": [KEY_D],
		"cam_left": [KEY_Q], "cam_right": [KEY_E],
		"jump": [KEY_SPACE], "dash": [KEY_SHIFT | (KEY_LOCATION_LEFT << 32)], "grab": [KEY_F],
	},
	{
		"up": [KEY_UP], "down": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT],
		"cam_left": [KEY_DELETE, KEY_COMMA], "cam_right": [KEY_PAGEDOWN, KEY_PERIOD],
		"jump": [KEY_SHIFT | (KEY_LOCATION_RIGHT << 32), KEY_KP_0],
		"dash": [KEY_SLASH, KEY_KP_PERIOD],
		"grab": [KEY_ENTER, KEY_KP_ENTER],
	},
]
## Erhöhen, wenn sich die Standardbelegung grundlegend ändert: Ältere gespeicherte
## Belegungen werden dann verworfen.
const KEYS_VERSION := 3

## Eingabegerät pro Spieler (Optionen). Werte ab 0 sind Controller-Nummern.
const DEVICE_AUTO := -1
const DEVICE_KEYBOARD_LEFT := -2
const DEVICE_KEYBOARD_RIGHT := -3
## Lautstärke des Music-Busses bei 100 % (Musik soll hinter den Effekten bleiben).
const MUSIC_BASE_DB := -8.0
## Schattenqualität: Aus, Schnell (eine Stufe, nur so weit wie die Arena), Schön (vier Stufen).
const SHADOW_OFF := 0
const SHADOW_FAST := 1
const SHADOW_FINE := 2
## 3D-Auflösung: Index -> Anteil der Bildschirmauflösung (Schrift bleibt immer scharf).
const RENDER_SCALES: Array[float] = [1.0, 0.85, 0.7, 0.5]
## Schnellwahl der Grafikqualität: setzt Schatten, Kantenglättung und 3D-Auflösung.
## Gestartet wird mit "Niedrig": Läuft es flüssig, dreht man selbst hoch. Umgekehrt
## wäre es schwerer, weil sich ein ruckelndes Menü schlecht bedienen lässt.
const GRAPHICS_PRESETS: Array[Dictionary] = [
	{"name": "Niedrig", "shadow_quality": SHADOW_OFF, "msaa": 0, "render_scale": 3},
	{"name": "Mittel", "shadow_quality": SHADOW_FAST, "msaa": 1, "render_scale": 1},
	{"name": "Hoch", "shadow_quality": SHADOW_FINE, "msaa": 2, "render_scale": 0},
]
const DEFAULT_GRAPHICS_PRESET := 0
## Erhöhen, wenn sich die Grafik-Standardwerte ändern: Ältere gespeicherte
## Grafikeinstellungen werden dann durch die neuen Standardwerte ersetzt.
const GRAPHICS_VERSION := 2
## Kantenglättung: Index -> Viewport.MSAA-Wert.
const MSAA_LEVELS: Array[int] = [
	Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]

# --- Match-Regeln (im Hauptmenü) ---
var player_count := 2
## Wie viele Rundensiege man für den Turniersieg braucht.
var rounds_to_win := 3
## Nur bei 2 Spielern: true = Bildschirm oben/unten geteilt, false = links/rechts.
var split_horizontal := true
var power_ups_enabled := true
## Index in ARENAS, oder -1 für eine zufällige Arena pro Match.
var arena_choice := 0
## Wie viele der Ringer der Computer steuert (immer die letzten, mindestens ein Mensch bleibt).
var cpu_count := 0
## Index in CPU_DIFFICULTY_NAMES (Werte dazu in cpu_controls.gd).
var cpu_difficulty := 1

# --- Optionen (im Optionsmenü), Lautstärken 0..1 ---
var master_volume := 1.0
var sfx_volume := 1.0
var music_volume := 0.8
var fullscreen := false
var vsync := true
## Index in MSAA_LEVELS.
var msaa := 0
var shadow_quality := SHADOW_OFF
## Index in RENDER_SCALES.
var render_scale := 3
## 0 = kein Bildschirmwackeln, 1 = volle Stärke.
var screen_shake := 1.0
var hitstop := true
## Pro Tastaturschema (links, rechts): Aktion -> Liste von Tasten.
var key_bindings: Array[Dictionary] = []
## Pro Spieler: DEVICE_AUTO, DEVICE_KEYBOARD_LEFT/RIGHT oder Controller-Nummer.
var player_devices: Array[int] = [DEVICE_AUTO, DEVICE_AUTO, DEVICE_AUTO, DEVICE_AUTO]

## Speicherort. Tests setzen hier eine eigene Datei, um echte Einstellungen nicht anzutasten.
var save_path := "user://settings.cfg"


func _ready() -> void:
	reset_key_bindings()
	load_settings()
	apply_settings()


## Computergegner bei dieser Spielerzahl (mindestens ein Mensch spielt mit).
func cpu_players_for(count: int) -> int:
	return clampi(cpu_count, 0, count - 1)


func arena_choice_name() -> String:
	return "Zufall" if arena_choice < 0 else ARENAS[arena_choice]["name"]


## Szenenpfad der Arena für ein neues Match (Zufall wird hier ausgewürfelt).
func pick_arena_scene() -> String:
	var index := arena_choice if arena_choice >= 0 else randi() % ARENAS.size()
	return ARENAS[index]["scene"]


func get_player_device(player: int) -> int:
	if player < 0 or player >= player_devices.size():
		return DEVICE_AUTO
	return player_devices[player]


## Setzt das Gerät eines Spielers. Hatte ein anderer Spieler dieses Gerät fest
## gewählt, wird dieser auf Automatisch gestellt (ein Gerät, ein Spieler).
func set_player_device(player: int, device: int) -> void:
	if device != DEVICE_AUTO:
		for other in player_devices.size():
			if other != player and player_devices[other] == device:
				player_devices[other] = DEVICE_AUTO
	player_devices[player] = device


func device_name(device: int) -> String:
	if device == DEVICE_AUTO:
		return "Automatisch"
	if device <= DEVICE_KEYBOARD_LEFT:
		var index := DEVICE_KEYBOARD_LEFT - device
		return "%s (%s)" % [KEYBOARD_NAMES[index], PlayerControls.move_keys_name(key_bindings[index])]
	var name := PlayerControls.joypad_name(device)
	if not Input.get_connected_joypads().has(device):
		name += " (nicht verbunden)"
	return name


func reset_key_bindings() -> void:
	key_bindings.clear()
	for scheme in DEFAULT_KEYS:
		key_bindings.append(scheme.duplicate(true))


## Setzt alle Optionen (nicht die Match-Regeln) auf Standard.
func reset_options() -> void:
	master_volume = 1.0
	sfx_volume = 1.0
	music_volume = 0.8
	fullscreen = false
	vsync = true
	apply_graphics_preset(DEFAULT_GRAPHICS_PRESET)
	screen_shake = 1.0
	hitstop = true
	reset_key_bindings()
	player_devices = [DEVICE_AUTO, DEVICE_AUTO, DEVICE_AUTO, DEVICE_AUTO]


## Lautstärke, Fenster und VSync anwenden. Grafik in Szenen über settings_changed.
func apply_settings() -> void:
	_set_bus_volume(&"Master", master_volume, 0.0)
	_set_bus_volume(&"SFX", sfx_volume, 0.0)
	_set_bus_volume(&"Music", music_volume, MUSIC_BASE_DB)
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	settings_changed.emit()


## Setzt Schatten, Kantenglättung und 3D-Auflösung auf eine Stufe aus GRAPHICS_PRESETS.
## (Anwenden mit apply_settings().)
func apply_graphics_preset(index: int) -> void:
	var preset: Dictionary = GRAPHICS_PRESETS[index]
	shadow_quality = preset["shadow_quality"]
	msaa = preset["msaa"]
	render_scale = preset["render_scale"]


## Welche Schnellwahl-Stufe gerade eingestellt ist, -1 = eigene Mischung.
func get_graphics_preset() -> int:
	for i in GRAPHICS_PRESETS.size():
		var preset: Dictionary = GRAPHICS_PRESETS[i]
		if preset["shadow_quality"] == shadow_quality and preset["msaa"] == msaa \
				and preset["render_scale"] == render_scale:
			return i
	return -1


func get_render_scale() -> float:
	return RENDER_SCALES[clampi(render_scale, 0, RENDER_SCALES.size() - 1)]


func get_msaa() -> Viewport.MSAA:
	return MSAA_LEVELS[clampi(msaa, 0, MSAA_LEVELS.size() - 1)] as Viewport.MSAA


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("match", "player_count", player_count)
	config.set_value("match", "rounds_to_win", rounds_to_win)
	config.set_value("match", "split_horizontal", split_horizontal)
	config.set_value("match", "power_ups_enabled", power_ups_enabled)
	config.set_value("match", "arena_choice", arena_choice)
	config.set_value("match", "cpu_count", cpu_count)
	config.set_value("match", "cpu_difficulty", cpu_difficulty)
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "vsync", vsync)
	config.set_value("video", "version", GRAPHICS_VERSION)
	config.set_value("video", "msaa", msaa)
	config.set_value("video", "shadow_quality", shadow_quality)
	config.set_value("video", "render_scale", render_scale)
	config.set_value("game", "screen_shake", screen_shake)
	config.set_value("game", "hitstop", hitstop)
	config.set_value("keys", "version", KEYS_VERSION)
	for i in key_bindings.size():
		config.set_value("keys", "player%d" % (i + 1), key_bindings[i])
	for i in player_devices.size():
		config.set_value("devices", "player%d" % (i + 1), player_devices[i])
	var error := config.save(save_path)
	if error != OK:
		push_warning("Einstellungen konnten nicht gespeichert werden (Fehler %d)" % error)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return # Noch nie gespeichert: Standardwerte bleiben.
	player_count = clampi(config.get_value("match", "player_count", player_count), MIN_PLAYERS, MAX_PLAYERS)
	rounds_to_win = config.get_value("match", "rounds_to_win", rounds_to_win)
	split_horizontal = config.get_value("match", "split_horizontal", split_horizontal)
	power_ups_enabled = config.get_value("match", "power_ups_enabled", power_ups_enabled)
	arena_choice = clampi(config.get_value("match", "arena_choice", arena_choice), -1, ARENAS.size() - 1)
	cpu_count = clampi(config.get_value("match", "cpu_count", cpu_count), 0, MAX_PLAYERS - 1)
	cpu_difficulty = clampi(config.get_value("match", "cpu_difficulty", cpu_difficulty), 0, CPU_DIFFICULTY_NAMES.size() - 1)
	master_volume = config.get_value("audio", "master_volume", master_volume)
	sfx_volume = config.get_value("audio", "sfx_volume", sfx_volume)
	music_volume = config.get_value("audio", "music_volume", music_volume)
	fullscreen = config.get_value("video", "fullscreen", fullscreen)
	vsync = config.get_value("video", "vsync", vsync)
	# Grafik aus älteren Versionen nicht übernehmen: Dort war "Hoch" Standard,
	# und das ruckelte im Browser. Neu gilt die Standardstufe (Niedrig).
	if config.get_value("video", "version", 1) == GRAPHICS_VERSION:
		msaa = clampi(config.get_value("video", "msaa", msaa), 0, MSAA_LEVELS.size() - 1)
		shadow_quality = clampi(config.get_value("video", "shadow_quality", shadow_quality), SHADOW_OFF, SHADOW_FINE)
		render_scale = clampi(config.get_value("video", "render_scale", render_scale), 0, RENDER_SCALES.size() - 1)
	screen_shake = clampf(config.get_value("game", "screen_shake", screen_shake), 0.0, 1.0)
	hitstop = config.get_value("game", "hitstop", hitstop)
	if config.get_value("keys", "version", 1) == KEYS_VERSION:
		for i in key_bindings.size():
			var saved: Variant = config.get_value("keys", "player%d" % (i + 1), null)
			if _is_valid_scheme(saved):
				key_bindings[i] = saved
	for i in player_devices.size():
		var device: Variant = config.get_value("devices", "player%d" % (i + 1), DEVICE_AUTO)
		player_devices[i] = clampi(device, DEVICE_KEYBOARD_RIGHT, 15) if device is int else DEVICE_AUTO


## Gespeicherte Belegung nur übernehmen, wenn alle Aktionen eine Taste haben.
func _is_valid_scheme(scheme: Variant) -> bool:
	if not scheme is Dictionary:
		return false
	for action in KEY_ACTIONS:
		var keys: Variant = scheme.get(action)
		if not keys is Array or keys.is_empty():
			return false
	return true


func _set_bus_volume(bus: StringName, volume: float, base_db: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, volume <= 0.001)
	AudioServer.set_bus_volume_db(index, base_db + linear_to_db(maxf(volume, 0.001)))
