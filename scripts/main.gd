extends Node
## Spielablauf: baut den Splitscreen, startet Runden, zählt Siege.
##
## Splitscreen-Prinzip: Jeder Spieler hat einen eigenen SubViewport mit eigener
## Kamera. Alle SubViewports zeigen dieselbe 3D-Welt (world_3d), in der Arena und
## Spieler liegen. So wird dieselbe Szene aus mehreren Blickwinkeln gerendert.

enum State { COUNTDOWN, PLAYING, ROUND_OVER, MATCH_OVER }

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const MENU_SCENE := "res://scenes/menu.tscn"
const COUNTDOWN_TIME := 3.0
const GO_TEXT_TIME := 0.8
const ROUND_OVER_TIME := 3.0
const SHRINK_WARNING_TIME := 2.5
const SCREEN_GAP := 4
## Hitstop: So lange friert das Spiel bei einem Dash-Treffer fast ein (Sekunden).
const HITSTOP_TIME := 0.07
const HITSTOP_SCALE := 0.05
## Fehlstart: So lange vor "LOS!" darf man nicht dashen (Sekunden).
const FALSE_START_WINDOW := 0.6
## Schockwelle: Reichweite (m) und Stoß in der Mitte bzw. am Rand (m/s).
const SHOCKWAVE_RADIUS := 8.0
const SHOCKWAVE_PUSH_NEAR := 15.0
const SHOCKWAVE_PUSH_FAR := 5.0

var players: Array[SumoPlayer] = []
## Eine Kamera pro Mensch (plus Übersicht bei 3 Menschen). Computer haben keine.
var cameras: Array[FollowCamera] = []
## Die ersten human_count Spieler sind Menschen, die übrigen Computergegner.
var human_count := 2
var scores: Array[int] = []

var _state := State.COUNTDOWN
var _state_time := 0.0
var _round_time := 0.0
var _round := 0
var _match_winner: SumoPlayer = null
var _paused := false
var _options: OptionsMenu
var _viewports: Array[SubViewport] = []
var _text_before_pause := ["", "", Color.WHITE]
var _last_countdown_number := 0
var _shrink_announced := false
var _hitstop_active := false

var _score_labels: Array[Label] = []
var _device_labels: Array[Label] = []
var _dash_bars: Array[ProgressBar] = []
var _grab_bars: Array[ProgressBar] = []
var _out_labels: Array[Label] = []
var _power_labels: Array[Label] = []
var _hud_boxes: Array[Control] = []
var _cpu_column: VBoxContainer
var _spawner: PowerUpSpawner
var _center_label: Label
var _hint_label: Label

## Die Arena wird beim Start geladen (Auswahl im Menü, siehe GameSettings.ARENAS).
var arena: Arena


func _ready() -> void:
	# Main läuft auch in der Pause weiter (für das Pausenmenü), Spieler und Arena nicht.
	process_mode = Node.PROCESS_MODE_ALWAYS
	arena = load(GameSettings.pick_arena_scene()).instantiate()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	arena.wind_warning.connect(_on_wind_warning)
	arena.wind_started.connect(_on_wind_started)
	arena.obstacle_hit.connect(_on_obstacle_hit)
	var count := clampi(GameSettings.player_count, GameSettings.MIN_PLAYERS, GameSettings.MAX_PLAYERS)
	human_count = count - GameSettings.cpu_players_for(count)
	_build_screens(human_count)
	_build_overlay(count)
	_spawn_players(count)
	_create_power_up_spawner()
	_create_cpu_controls()
	_assign_controls()
	# Shader jetzt übersetzen statt beim ersten Dash (sonst kurzer Hänger).
	ShaderWarmup.start(self, arena)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	GameSettings.settings_changed.connect(_on_settings_changed)
	Sfx.play_music()
	_start_round()


func _process(delta: float) -> void:
	if _paused:
		return
	_state_time += delta
	match _state:
		State.COUNTDOWN:
			var left := COUNTDOWN_TIME - _state_time
			for player in players:
				player.watch_false_start = left < FALSE_START_WINDOW
			if left > 0.0:
				var number := ceili(left)
				if number != _last_countdown_number:
					_last_countdown_number = number
					_show_text(str(number), "Runde %d" % _round)
					_pop_center_text()
					Sfx.play(&"tick")
			else:
				for player in players:
					player.start()
				_set_state(State.PLAYING)
				_show_text("LOS!", "")
				_pop_center_text()
				Sfx.play(&"go")
		State.PLAYING:
			_round_time += delta
			arena.update_shrink(_round_time)
			arena.update_obstacles(_round_time)
			arena.update_weather(_round_time, delta)
			_spawner.update(_round_time)
			if _state_time > GO_TEXT_TIME:
				var since_shrink := _round_time - arena.shrink_delay
				var warn := since_shrink >= 0.0 and since_shrink < SHRINK_WARNING_TIME
				_show_text("", "Die Arena schrumpft!" if warn else arena.weather_hint())
				if since_shrink >= 0.0 and not _shrink_announced:
					_shrink_announced = true
					Sfx.play(&"rumble")
					for camera in cameras:
						camera.add_trauma(0.45)
			_check_round_end()
		State.ROUND_OVER:
			if _state_time >= ROUND_OVER_TIME:
				if _match_winner != null:
					_show_match_over()
				else:
					_start_round()
	_update_hud()


func _physics_process(delta: float) -> void:
	if _paused:
		return
	# Computergegner denken vor der Physik der Spieler (Eltern laufen vor Kindern).
	for player in players:
		var cpu := player.controls as CpuControls
		if cpu != null:
			cpu.think(delta)
	if arena.wind == Vector3.ZERO:
		return
	for player in players:
		if player.alive and not player.freeze:
			player.apply_wind(arena.wind)


func _unhandled_input(event: InputEvent) -> void:
	if _options != null:
		return # Das Optionsmenü kümmert sich selbst um die Eingaben.
	var start := _key_pressed(event, [KEY_ESCAPE]) or _pad_pressed(event, JOY_BUTTON_START)
	var confirm := _key_pressed(event, [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]) \
		or _pad_pressed(event, JOY_BUTTON_A)
	var back := _key_pressed(event, [KEY_BACKSPACE]) or _pad_pressed(event, JOY_BUTTON_BACK)

	if _state == State.MATCH_OVER:
		# Kurz warten, damit ein Sprung-Knopf nicht aus Versehen die Revanche startet.
		if _state_time < 1.0:
			return
		if confirm:
			_restart_match()
		elif start or back:
			_go_to_menu()
	elif _paused:
		if start or confirm:
			_set_paused(false)
		elif back:
			_go_to_menu()
		elif _key_pressed(event, [KEY_O]) or _pad_pressed(event, JOY_BUTTON_Y):
			_open_options()
	elif start:
		_set_paused(true)


# --- Runden -------------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	arena.reset()
	_spawner.reset()
	var spawns := arena.get_spawn_points(players.size())
	for i in players.size():
		players[i].reset_to(spawns[i])
	for camera in cameras:
		camera.snap()
	_round_time = 0.0
	_last_countdown_number = 0
	_shrink_announced = false
	_set_state(State.COUNTDOWN)


func _check_round_end() -> void:
	var alive: Array[SumoPlayer] = []
	for player in players:
		if player.alive:
			alive.append(player)
	if alive.size() > 1:
		return

	_set_state(State.ROUND_OVER)
	if alive.is_empty():
		_show_text("Unentschieden!", _score_line())
		_pop_center_text()
		Sfx.play(&"draw")
		return
	var winner := alive[0]
	winner.celebrate()
	scores[winner.player_index] += 1
	if scores[winner.player_index] >= GameSettings.rounds_to_win:
		_match_winner = winner
	_show_text("%s gewinnt die Runde!" % _player_name(winner), _score_line(), winner.color)
	_pop_center_text()
	Sfx.play(&"win")


func _show_match_over() -> void:
	_set_state(State.MATCH_OVER)
	_show_text(
		"%s ist Sumo-Champion!" % _player_name(_match_winner),
		"Enter / A: Revanche        Esc / Start: Hauptmenü",
		_match_winner.color)
	_pop_center_text()
	Sfx.play(&"champion")
	if _match_winner.alive:
		Effects.confetti(self, _match_winner.global_position + Vector3.UP)


func _restart_match() -> void:
	for i in scores.size():
		scores[i] = 0
	_match_winner = null
	_round = 0
	_start_round()


func _set_state(state: State) -> void:
	_state = state
	_state_time = 0.0


func _player_name(player: SumoPlayer) -> String:
	if player.player_index >= human_count:
		return "Computer P%d" % (player.player_index + 1)
	return "Spieler %d" % (player.player_index + 1)


func _score_line() -> String:
	var parts := PackedStringArray()
	for i in players.size():
		parts.append("P%d: %d" % [i + 1, scores[i]])
	return "    ".join(parts)


# --- Pause und Menü -----------------------------------------------------------

func _set_paused(paused: bool) -> void:
	_paused = paused
	get_tree().paused = paused
	if paused:
		_text_before_pause = [_center_label.text, _hint_label.text,
			_center_label.get_theme_color("font_color")]
		_show_text("PAUSE", "Esc / Start: weiter     O / Y: Optionen     Rücktaste / Back: Hauptmenü")
	else:
		_show_text(_text_before_pause[0], _text_before_pause[1], _text_before_pause[2])


func _open_options() -> void:
	_options = OptionsMenu.new()
	_options.closed.connect(_on_options_closed)
	add_child(_options)
	_center_label.visible = false
	_hint_label.visible = false


func _on_options_closed() -> void:
	_options = null
	_center_label.visible = true
	_hint_label.visible = true
	_assign_controls() # Tastenbelegung kann sich geändert haben


func _on_settings_changed() -> void:
	for viewport in _viewports:
		viewport.msaa_3d = GameSettings.get_msaa()
		viewport.scaling_3d_scale = GameSettings.get_render_scale()


func _go_to_menu() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(MENU_SCENE)


# --- Spieler und Steuerung ----------------------------------------------------

func _spawn_players(count: int) -> void:
	for i in count:
		var player: SumoPlayer = PLAYER_SCENE.instantiate()
		player.name = "Player%d" % (i + 1)
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(player)
		player.setup(i, GameSettings.PLAYER_COLORS[i], i >= human_count)
		player.ground_drag_factor = arena.ground_drag_factor
		player.move_accel_factor = arena.move_accel_factor
		if i < human_count:
			player.camera = cameras[i]
			cameras[i].target = player
		player.jumped.connect(_on_player_jumped)
		player.dashed.connect(_on_player_dashed)
		player.bumped.connect(_on_player_bumped)
		player.eliminated.connect(_on_player_eliminated)
		player.power_up_ended.connect(_on_power_up_ended)
		player.technique.connect(_on_player_technique)
		players.append(player)
		scores.append(0)


func _create_power_up_spawner() -> void:
	_spawner = PowerUpSpawner.new()
	_spawner.name = "PowerUps"
	_spawner.process_mode = Node.PROCESS_MODE_PAUSABLE
	_spawner.enabled = GameSettings.power_ups_enabled
	_spawner.arena = arena
	_spawner.players = players
	add_child(_spawner)
	_spawner.spawned.connect(_on_power_up_spawned)
	_spawner.collected.connect(_on_power_up_collected)
	_spawner.expired.connect(_on_power_up_expired)


## Computergegner: steuern die letzten Spieler, behalten ihr Gehirn das ganze Match.
func _create_cpu_controls() -> void:
	for i in range(human_count, players.size()):
		var cpu := CpuControls.new(GameSettings.cpu_difficulty)
		cpu.setup(players[i], players, arena, _spawner)
		players[i].controls = cpu
		_device_labels[i].text = cpu.describe()


## Eingabegeräte der Menschen nach der Auswahl in den Optionen verteilen
## (siehe PlayerControls.for_players). Läuft neu, wenn ein Controller ein- oder
## ausgesteckt wird oder die Optionen zugehen.
func _assign_controls() -> void:
	var all_controls := PlayerControls.for_players(human_count)
	for i in human_count:
		players[i].controls = all_controls[i]
		_device_labels[i].text = all_controls[i].describe()


# --- Rückmeldung: Sound, Partikel, Wackeln -----------------------------------

func _on_player_jumped(player: SumoPlayer) -> void:
	Sfx.play(&"jump", -4.0, 1.0, 0.1)
	Effects.dust(self, player.global_position + Vector3.DOWN * 0.9)


func _on_player_dashed(player: SumoPlayer) -> void:
	Sfx.play(&"dash", -2.0, 1.0, 0.1)
	Effects.dust(self, player.global_position + Vector3.DOWN * 0.9)
	_shake(player, 0.12)


func _on_player_bumped(attacker: SumoPlayer, victim: SumoPlayer, strength: float, was_dash: bool) -> void:
	var contact := (attacker.global_position + victim.global_position) / 2.0
	if was_dash:
		Sfx.play(&"hit", 0.0, 1.0, 0.08)
		Effects.impact(self, contact, attacker.color, true)
		_shake(victim, 0.6)
		_shake(attacker, 0.35)
		_hitstop()
	else:
		# Leise bei sanften, laut bei harten Stößen.
		var volume := remap(clampf(strength, 1.0, 5.0), 1.0, 5.0, -14.0, -2.0)
		Sfx.play(&"bump", volume, 1.0, 0.15)
		Effects.impact(self, contact, attacker.color, false)
		_shake(victim, clampf(strength * 0.05, 0.05, 0.25))


## Techniken: Sound, Schriftzug über dem Kopf, Wackeln.
func _on_player_technique(player: SumoPlayer, kind: StringName, other: SumoPlayer) -> void:
	var head := player.global_position + Vector3.UP * 1.6
	match kind:
		&"windup":
			Sfx.play(&"grab", -3.0, 1.0, 0.1)
		&"throw":
			Sfx.play(&"throw", 0.0, 1.0, 0.08)
			Effects.impact(self, other.global_position, player.color, true)
			Effects.popup_text(self, head, "Wurf!", player.color.lightened(0.4), true)
			_shake(other, 0.6)
			_shake(player, 0.3)
			_hitstop()
		&"whiff":
			Effects.popup_text(self, head, "daneben", Color(0.75, 0.75, 0.75))
		&"brace":
			Sfx.play(&"bump", -10.0, 0.7, 0.05)
			Effects.dust(self, player.global_position + Vector3.DOWN * 0.45)
		&"block":
			Sfx.play(&"block", -2.0, 1.0, 0.08)
			Effects.impact(self, (player.global_position + other.global_position) / 2.0, Color.WHITE, false)
			Effects.popup_text(self, head, "Gestemmt!", Color(0.85, 0.9, 1.0))
			_shake(player, 0.2)
		&"counter":
			Sfx.play(&"block", 0.0, 0.8)
			Sfx.play(&"hit", -2.0, 1.1, 0.05)
			Effects.impact(self, (player.global_position + other.global_position) / 2.0, player.color, true)
			Effects.popup_text(self, head, "Konter!", Color(1.0, 0.85, 0.3), true)
			_shake(other, 0.6)
			_shake(player, 0.3)
			_hitstop()
		&"tachiai":
			Sfx.play(&"tachiai")
			Effects.popup_text(self, head, "Tachi-ai!", Color(1.0, 0.85, 0.3))
			_shake(player, 0.25)
		&"false_start":
			Sfx.play(&"foul")
			Effects.popup_text(self, head, "Fehlstart!", Color(1.0, 0.35, 0.3))
		&"air_jump":
			Sfx.play(&"djump", -4.0, 1.0, 0.1)
			Effects.burst(self, player.global_position + Vector3.DOWN * 0.4, Color(0.9, 0.95, 1.0), 10, 2.5, 0.2, 0.35)


## Ein Hindernis (Prallpolster, Balken ...) hat einen Ringer getroffen.
func _on_obstacle_hit(player: SumoPlayer, at: Vector3, strength: float) -> void:
	Effects.impact(self, at, Color(1.0, 0.9, 0.6), strength > 6.0)
	_shake(player, clampf(strength * 0.06, 0.15, 0.55))


func _on_player_eliminated(player: SumoPlayer) -> void:
	var position := player.global_position
	Sfx.play(&"fall")
	Effects.ring_out(self, position, player.color)
	_shake(player, 0.7)
	_schedule_splash(position, player.linear_velocity)


func _on_power_up_spawned(power_up: PowerUp) -> void:
	Sfx.play(&"spawn", -6.0, 1.0, 0.1)
	Effects.sparkle(self, power_up.global_position, PowerUp.kind_color(power_up.kind))


func _on_power_up_expired(at: Vector3) -> void:
	Effects.burst(self, at, Color(0.8, 0.8, 0.8), 10, 2.0, 0.2, 0.4)


func _on_power_up_collected(kind: PowerUp.Kind, player: SumoPlayer, at: Vector3) -> void:
	Sfx.play(&"powerup")
	Effects.sparkle(self, at, PowerUp.kind_color(kind))
	_shake(player, 0.15)
	if kind == PowerUp.Kind.SHOCKWAVE:
		_shockwave(player)
	else:
		player.apply_power_up(kind, PowerUp.kind_duration(kind))


func _on_wind_warning(_direction: Vector3) -> void:
	Sfx.play(&"tick", -4.0, 0.6)


func _on_wind_started(_direction: Vector3) -> void:
	Sfx.play(&"wind")
	for camera in cameras:
		camera.add_trauma(0.2)


func _on_power_up_ended(_player: SumoPlayer) -> void:
	Sfx.play(&"powerdown", -6.0)


## Stößt alle Gegner in Reichweite vom Einsammler weg. Nahe Gegner fliegen weiter.
func _shockwave(source: SumoPlayer) -> void:
	var center := source.global_position
	Sfx.play(&"shockwave")
	Effects.shockwave_ring(self, center, PowerUp.kind_color(PowerUp.Kind.SHOCKWAVE), SHOCKWAVE_RADIUS)
	_shake(source, 0.3)
	for other in players:
		if other == source or not other.alive:
			continue
		var offset := other.global_position - center
		offset.y = 0.0
		var distance := offset.length()
		if distance > SHOCKWAVE_RADIUS:
			continue
		var direction := offset / distance if distance > 0.01 else Vector3.RIGHT
		var strength := lerpf(SHOCKWAVE_PUSH_NEAR, SHOCKWAVE_PUSH_FAR, distance / SHOCKWAVE_RADIUS)
		other.receive_push(direction * strength + Vector3.UP * 3.0)
		_shake(other, 0.55)
	_hitstop()


## Platscher, wenn der Ball unten im Wasser ankommt. Die Flugzeit wird aus Höhe
## und Geschwindigkeit berechnet (freier Fall), der Ball selbst ist schon weg.
func _schedule_splash(position: Vector3, velocity: Vector3) -> void:
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var height := position.y - arena.water_height
	if height <= 0.0:
		return
	var down_speed := maxf(-velocity.y, 0.0)
	var fall_time := (-down_speed + sqrt(down_speed * down_speed + 2.0 * gravity * height)) / gravity
	var landing := position + Vector3(velocity.x, 0.0, velocity.z) * fall_time
	landing.y = arena.water_height
	await get_tree().create_timer(fall_time, false).timeout
	Effects.splash(self, landing)
	Sfx.play(&"splash", -3.0, 1.0, 0.1)


## Hitstop: Das Spiel steht für einen Sekundenbruchteil fast still. Das macht
## Treffer spürbar wuchtiger.
func _hitstop() -> void:
	if _hitstop_active or not GameSettings.hitstop:
		return
	_hitstop_active = true
	Engine.time_scale = HITSTOP_SCALE
	# Der Timer ignoriert die Zeitlupe (letzter Parameter), sonst dauerte er 20-mal länger.
	await get_tree().create_timer(HITSTOP_TIME, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_active = false


## Bildschirmwackeln für diesen Spieler (Computergegner haben keine Kamera).
func _shake(player: SumoPlayer, amount: float) -> void:
	var camera := player.camera as FollowCamera
	if camera != null:
		camera.add_trauma(amount)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_assign_controls()


# --- Oberfläche ---------------------------------------------------------------

func _build_screens(count: int) -> void:
	var background := ColorRect.new()
	background.color = Color(0.04, 0.04, 0.06)
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var grid := GridContainer.new()
	grid.columns = 1 if count == 1 or count == 2 and GameSettings.split_horizontal else 2
	grid.add_theme_constant_override("h_separation", SCREEN_GAP)
	grid.add_theme_constant_override("v_separation", SCREEN_GAP)
	add_child(grid)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Bei 3 Spielern zeigt das vierte Feld eine Übersicht der Arena.
	var cells := 4 if count == 3 else count
	for i in cells:
		var cell := Control.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)

		var container := SubViewportContainer.new()
		container.stretch = true
		cell.add_child(container)
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var viewport := SubViewport.new()
		viewport.world_3d = arena.get_world_3d()
		viewport.msaa_3d = GameSettings.get_msaa()
		viewport.scaling_3d_scale = GameSettings.get_render_scale()
		_viewports.append(viewport)
		container.add_child(viewport)

		var camera := FollowCamera.new()
		viewport.add_child(camera)
		camera.current = true
		cameras.append(camera)

		if i < count:
			_add_player_hud(cell, i, false)


## Anzeige oben links im eigenen Bild. Computergegner (is_cpu) bekommen eine
## kleinere Anzeige in der Spalte oben rechts und kein großes "AUSGESCHIEDEN".
func _add_player_hud(parent: Control, index: int, is_cpu: bool) -> void:
	var color: Color = GameSettings.PLAYER_COLORS[index]
	var box := VBoxContainer.new()
	if is_cpu:
		box.add_theme_constant_override("separation", 0)
	else:
		box.position = Vector2(16, 10)
	parent.add_child(box)
	_hud_boxes.append(box)

	var score_label := _make_label(22 if is_cpu else 30, color)
	box.add_child(score_label)
	_score_labels.append(score_label)

	var device_label := _make_label(14 if is_cpu else 16, Color(1, 1, 1, 0.75))
	box.add_child(device_label)
	_device_labels.append(device_label)

	var dash_bar := ProgressBar.new()
	dash_bar.custom_minimum_size = Vector2(160, 10)
	dash_bar.max_value = 1.0
	dash_bar.show_percentage = false
	dash_bar.modulate = color
	box.add_child(dash_bar)
	_dash_bars.append(dash_bar)

	# Zweiter Balken: Kraft zum Packen/Stemmen.
	var grab_bar := ProgressBar.new()
	grab_bar.custom_minimum_size = Vector2(160, 6)
	grab_bar.max_value = 1.0
	grab_bar.show_percentage = false
	grab_bar.modulate = Color(0.9, 0.9, 0.85)
	box.add_child(grab_bar)
	_grab_bars.append(grab_bar)

	if is_cpu:
		_out_labels.append(null)
	else:
		var out_label := _make_label(44, Color.WHITE)
		out_label.text = "AUSGESCHIEDEN"
		out_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		out_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		out_label.visible = false
		parent.add_child(out_label)
		out_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_out_labels.append(out_label)

	var power_label := _make_label(18 if is_cpu else 22, Color.WHITE)
	box.add_child(power_label)
	_power_labels.append(power_label)


func _build_overlay(count: int) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	if count > human_count:
		_cpu_column = VBoxContainer.new()
		_cpu_column.add_theme_constant_override("separation", 10)
		layer.add_child(_cpu_column)
		_cpu_column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_cpu_column.offset_left = -230
		_cpu_column.offset_top = 10
		_cpu_column.offset_right = -16
		_cpu_column.grow_horizontal = Control.GROW_DIRECTION_BEGIN # wird breiter nach links, nicht aus dem Bild
		for i in range(human_count, count):
			_add_player_hud(_cpu_column, i, true)

	_center_label = _make_label(64, Color.WHITE)
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	layer.add_child(_center_label)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_hint_label = _make_label(26, Color.WHITE)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	layer.add_child(_hint_label)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint_label.offset_top = 90
	_hint_label.offset_bottom = 90


func _update_hud() -> void:
	for i in players.size():
		var player := players[i]
		var score_text := "%s%d   Siege %d/%d" % [
			"CPU " if i >= human_count else "P", i + 1, scores[i], GameSettings.rounds_to_win]
		if player.fatigue > 0.001:
			score_text += "   +%d %%" % roundi(player.fatigue * 100.0)
		_score_labels[i].text = score_text
		_dash_bars[i].value = player.get_dash_charge()
		_grab_bars[i].value = player.get_grab_charge()
		if _out_labels[i] != null:
			_out_labels[i].visible = not player.alive
		else:
			_hud_boxes[i].modulate.a = 1.0 if player.alive else 0.35
		var power_label := _power_labels[i]
		if player.alive and player.power_kind != PowerUp.Kind.NONE:
			power_label.text = "%s  %d s" % [PowerUp.kind_name(player.power_kind), ceili(player.power_time_left)]
			power_label.add_theme_color_override("font_color", PowerUp.kind_color(player.power_kind))
		else:
			power_label.text = ""


## Lässt den großen Text kurz aufploppen.
func _pop_center_text() -> void:
	_center_label.pivot_offset = _center_label.size / 2.0
	_center_label.scale = Vector2.ONE * 1.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_center_label, "scale", Vector2.ONE, 0.3)


func _show_text(center: String, hint: String, color: Color = Color.WHITE) -> void:
	_center_label.text = center
	_center_label.add_theme_color_override("font_color", color)
	_hint_label.text = hint


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", maxi(4, int(font_size / 5.0)))
	return label


static func _key_pressed(event: InputEvent, keys: Array[Key]) -> bool:
	var key_event := event as InputEventKey
	return key_event != null and key_event.pressed and not key_event.echo \
		and keys.has(key_event.physical_keycode)


static func _pad_pressed(event: InputEvent, button: JoyButton) -> bool:
	var pad_event := event as InputEventJoypadButton
	return pad_event != null and pad_event.pressed and pad_event.button_index == button
