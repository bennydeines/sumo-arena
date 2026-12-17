extends Node
## Hauptmenü: Spieleranzahl und Regeln wählen. Im Hintergrund kreist die Kamera um die Arena.

const GAME_SCENE := "res://scenes/main.tscn"
const WIN_OPTIONS: Array[int] = [1, 3, 5]

const CONTROLS_TEXT := """STEUERUNG
Tastatur links
  WASD bewegen · Leertaste springen
  Shift links Dash · F packen · Q / E Kamera
Tastatur rechts
  Pfeile bewegen · Shift rechts springen
  Minus Dash · Enter packen (Ziffernblock: 0 / , / Enter)
Controller
  Stick bewegen · A springen · X / RB Dash
  B / LB packen · rechter Stick Kamera
Esc / Start: Pause · Geräte wählen: Optionen

TECHNIKEN
  Dash genau bei „LOS!“: Tachi-ai, vorher: Fehlstart
  Packen, Gegner vorn: Wurf in Laufrichtung
  Packen, niemand vorn: Stemmen, früh = Konter
  Dash schlägt Wurf · Stemmen schlägt Dash · Wurf schlägt Stemmen
  In der Luft nochmal springen: Doppelsprung

ZIEL
Stoß alle von der Plattform. Wer zuletzt steht, gewinnt.
Harte Treffer machen leichter: bis +100 % Rückstoß.
Power-ups einfach hineinrollen."""

var _camera: Camera3D
var _angle := 0.0
var _split_button: Button
var _wins_button: Button
var _power_ups_button: Button
var _arena_button: Button
var _background_arena: Node3D
var _options_button: Button
var _ui_layer: CanvasLayer
var _pad_label: Label
var _start_buttons: Array[Button] = []
var _cpu_button: Button
var _difficulty_button: Button


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.fov = 60.0
	add_child(_camera)
	_camera.current = true
	_show_arena_background()
	_build_ui()
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void:
		_update_pad_label())
	_update_pad_label()
	Sfx.play_music()


func _process(delta: float) -> void:
	_angle += delta * 0.12
	_camera.position = Vector3(sin(_angle) * 26.0, 12.0, cos(_angle) * 26.0)
	_camera.look_at(Vector3(0, -1, 0))


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_layer = layer

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	layer.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 60)
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 9)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)

	var title := _make_label("SUMO ARENA", 84, Color(1.0, 0.85, 0.55))
	left.add_child(title)
	left.add_child(_make_label("Stoß deine Gegner von der Plattform!", 26, Color.WHITE))
	left.add_child(_spacer(8))

	var first_button: Button
	for count in range(GameSettings.MIN_PLAYERS, GameSettings.MAX_PLAYERS + 1):
		var button := _make_button("")
		button.pressed.connect(_start_game.bind(count))
		left.add_child(button)
		_start_buttons.append(button)
		if first_button == null:
			first_button = button

	# Computergegner: wie viele der Ringer der Computer spielt, und wie stark.
	_cpu_button = _make_button("", true)
	_cpu_button.pressed.connect(_cycle_cpu)
	_difficulty_button = _make_button("", true)
	_difficulty_button.pressed.connect(_cycle_difficulty)
	left.add_child(_row([_cpu_button, _difficulty_button]))

	left.add_child(_spacer(6))
	_arena_button = _make_button("")
	_arena_button.pressed.connect(_cycle_arena)
	left.add_child(_arena_button)
	_split_button = _make_button("")
	_split_button.pressed.connect(_toggle_split)
	left.add_child(_split_button)
	_wins_button = _make_button("", true)
	_wins_button.pressed.connect(_cycle_wins)
	_power_ups_button = _make_button("", true)
	_power_ups_button.pressed.connect(_toggle_power_ups)
	left.add_child(_row([_wins_button, _power_ups_button]))
	_options_button = _make_button("Optionen")
	_options_button.pressed.connect(_open_options)
	left.add_child(_options_button)
	# Im Browser gibt es nichts zu beenden: Tab schließen reicht.
	if not OS.has_feature("web"):
		var quit_button := _make_button("Beenden")
		quit_button.pressed.connect(get_tree().quit)
		left.add_child(quit_button)

	left.add_child(_spacer(2))
	_pad_label = _make_label("", 18, Color(1, 1, 1, 0.85))
	left.add_child(_pad_label)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	columns.add_child(panel)
	var controls_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		controls_margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(controls_margin)
	controls_margin.add_child(_make_label(CONTROLS_TEXT, 17, Color.WHITE))

	_update_option_buttons()
	# Von „4 Spieler“ abwärts immer auf „Computer“ (nicht auf den Stärke-Knopf daneben).
	var last_start := _start_buttons[-1]
	last_start.focus_neighbor_bottom = last_start.get_path_to(_cpu_button)
	first_button.grab_focus()


func _start_game(count: int) -> void:
	GameSettings.player_count = count
	GameSettings.save_settings() # Spielerzahl, Arena usw. fürs nächste Mal merken
	get_tree().change_scene_to_file(GAME_SCENE)


## 0, 1, 2, 3 Computergegner (beim Start auf Spielerzahl - 1 begrenzt).
func _cycle_cpu() -> void:
	GameSettings.cpu_count = (GameSettings.cpu_count + 1) % GameSettings.MAX_PLAYERS
	_update_option_buttons()
	_update_pad_label()


func _cycle_difficulty() -> void:
	GameSettings.cpu_difficulty = (GameSettings.cpu_difficulty + 1) % GameSettings.CPU_DIFFICULTY_NAMES.size()
	_update_option_buttons()


func _toggle_split() -> void:
	GameSettings.split_horizontal = not GameSettings.split_horizontal
	_update_option_buttons()


func _cycle_wins() -> void:
	var index := WIN_OPTIONS.find(GameSettings.rounds_to_win)
	GameSettings.rounds_to_win = WIN_OPTIONS[(index + 1) % WIN_OPTIONS.size()]
	_update_option_buttons()


## Reihum: jede Arena, dann Zufall (-1), dann wieder die erste.
func _cycle_arena() -> void:
	var next := GameSettings.arena_choice + 1
	GameSettings.arena_choice = -1 if next >= GameSettings.ARENAS.size() else next
	_show_arena_background()
	_update_option_buttons()


## Zeigt die gewählte Arena hinter dem Menü (bei Zufall die erste).
func _show_arena_background() -> void:
	if _background_arena:
		_background_arena.queue_free()
	var index := maxi(GameSettings.arena_choice, 0)
	_background_arena = load(GameSettings.ARENAS[index]["scene"]).instantiate()
	add_child(_background_arena)
	# Zwei Ringer machen in der Mitte ihre Shiko-Aufwärmübung.
	for i in 2:
		var figure := SumoFigure.new(GameSettings.PLAYER_COLORS[i])
		var side := -1.0 if i == 0 else 1.0
		figure.position = Vector3(side * 2.2, 0.0, 0.0)
		figure.scale = Vector3.ONE * 2.0
		_background_arena.add_child(figure)
		figure.face_toward(Vector3(-side, 0.0, 0.0))


func _open_options() -> void:
	_ui_layer.visible = false
	var options := OptionsMenu.new()
	options.closed.connect(func() -> void:
		_ui_layer.visible = true
		_update_pad_label() # Geräteauswahl kann sich geändert haben
		_options_button.grab_focus())
	add_child(options)


func _toggle_power_ups() -> void:
	GameSettings.power_ups_enabled = not GameSettings.power_ups_enabled
	_update_option_buttons()


func _update_option_buttons() -> void:
	_arena_button.text = "Arena: %s" % GameSettings.arena_choice_name()
	_split_button.text = "Splitscreen bei 2 Spielern: %s" % (
		"oben / unten" if GameSettings.split_horizontal else "links / rechts")
	_wins_button.text = "Siege: %d" % GameSettings.rounds_to_win
	_power_ups_button.text = "Power-ups: %s" % ("an" if GameSettings.power_ups_enabled else "aus")
	_cpu_button.text = "Computer: %s" % (str(GameSettings.cpu_count) if GameSettings.cpu_count > 0 else "aus")
	_difficulty_button.text = "Stärke: %s" % GameSettings.CPU_DIFFICULTY_NAMES[GameSettings.cpu_difficulty]
	_difficulty_button.disabled = GameSettings.cpu_count == 0
	_difficulty_button.focus_mode = Control.FOCUS_NONE if _difficulty_button.disabled else Control.FOCUS_ALL
	for i in _start_buttons.size():
		var count := GameSettings.MIN_PLAYERS + i
		var cpus := GameSettings.cpu_players_for(count)
		if cpus == 0:
			_start_buttons[i].text = "%d Spieler" % count
		elif count - cpus == 1:
			_start_buttons[i].text = "Allein gegen %d Computer" % cpus
		else:
			_start_buttons[i].text = "%d Spieler + %d Computer" % [count - cpus, cpus]


func _update_pad_label() -> void:
	var count := Input.get_connected_joypads().size()
	# Vorschau der Geräteverteilung für die zuletzt gewählte Spielerzahl.
	var parts := PackedStringArray()
	var humans := GameSettings.player_count - GameSettings.cpu_players_for(GameSettings.player_count)
	var all_controls := PlayerControls.for_players(humans)
	for i in all_controls.size():
		parts.append("P%d: %s" % [i + 1, all_controls[i].describe()])
	for i in range(humans, GameSettings.player_count):
		parts.append("P%d: Computer" % (i + 1))
	_pad_label.text = "Erkannte Controller: %d   ·   Bei %d Spielern:\n%s" % [
		count, GameSettings.player_count, "    ".join(parts)]


## Zwei halbe Knöpfe nebeneinander (spart Platz).
func _row(buttons: Array[Button]) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for button in buttons:
		row.add_child(button)
	return row


func _make_button(text: String, half := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(245 if half else 500, 46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 22 if half else 24)
	button.pressed.connect(Sfx.play.bind(&"tick"))
	button.focus_entered.connect(Sfx.play.bind(&"tick", -16.0, 1.5))
	return button


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", maxi(4, int(font_size / 6.0)))
	return label


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer
