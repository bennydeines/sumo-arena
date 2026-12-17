extends Node
## Leistungsmessung: Ein echtes Match läuft automatisch (alle laufen zur Mitte,
## dashen regelmäßig, Ring-outs, Power-ups, neue Runden). Gemessen wird pro Bild:
## Zeit, Zeichenbefehle (Draw Calls) und Hänger mit dem Ereignis davor.
##
## Braucht Grafik (nicht --headless), z. B.:
##   godot --rendering-method gl_compatibility --fixed-fps 60 res://tests/benchmark.tscn
## Umgebungsvariablen: BENCH_PLAYERS=2..4, BENCH_ARENA=0/1, BENCH_TIME=Sekunden (Standard 40),
## Grafik wie in den Optionen: BENCH_SHADOW=0/1/2 (Aus/Schnell/Schön), BENCH_MSAA=0..3,
## BENCH_SCALE=0..3 (3D-Auflösung 100/85/70/50 %), BENCH_SHOT=datei.png (Foto nach 3 s).
## --fixed-fps hält die Spielzeit gleich, egal wie schnell der Rechner ist,
## damit jeder Lauf dasselbe Match zeigt.

## Ein Spieler, der vom Skript gesteuert wird: immer nach vorn, ab und zu Dash.
class ScriptedControls:
	extends PlayerControls
	var dash := false
	func get_move() -> Vector2:
		return Vector2(0.0, 1.0)
	func is_dash_held() -> bool:
		return dash
	func is_jump_held() -> bool:
		return false

var _main: Node
var _controls: Array[ScriptedControls] = []
var _duration := 40.0
var _time := 0.0
var _last_usec := 0
var _frame_ms: PackedFloat64Array = []
var _draw_calls: PackedInt32Array = []
var _objects: PackedInt32Array = []
var _events: Array[String] = []
var _spikes: Array[String] = []
var _avg := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(12345)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var players := OS.get_environment("BENCH_PLAYERS")
	GameSettings.player_count = int(players) if players.is_valid_int() else 2
	var arena := OS.get_environment("BENCH_ARENA")
	GameSettings.arena_choice = int(arena) if arena.is_valid_int() else 0
	var duration := OS.get_environment("BENCH_TIME")
	if duration.is_valid_float():
		_duration = float(duration)
	# Nur zum Aufteilen der Kosten: einzelne Dinge abschalten.
	if OS.get_environment("BENCH_SHADOW").is_valid_int():
		GameSettings.shadow_quality = int(OS.get_environment("BENCH_SHADOW"))
	if OS.get_environment("BENCH_MSAA").is_valid_int():
		GameSettings.msaa = int(OS.get_environment("BENCH_MSAA"))
	if OS.get_environment("BENCH_SCALE").is_valid_int():
		GameSettings.render_scale = int(OS.get_environment("BENCH_SCALE"))
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	for player: SumoPlayer in _main.players:
		var controls := ScriptedControls.new()
		player.controls = controls
		_controls.append(controls)
		player.dashed.connect(func(_p: SumoPlayer) -> void: _event("Dash"))
		player.bumped.connect(func(_a: SumoPlayer, _v: SumoPlayer, _s: float, d: bool) -> void:
			_event("Treffer" + (" (Dash)" if d else "")))
		player.eliminated.connect(func(_p: SumoPlayer) -> void: _event("Ring-out"))
	_main._spawner.spawned.connect(func(_p: Node) -> void: _event("Power-up erscheint"))
	_last_usec = Time.get_ticks_usec()


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0
	_last_usec = now
	_time += delta
	# Alle 1,7 s dashen alle kurz.
	var dash := fmod(_time, 1.7) < 0.1
	for controls in _controls:
		controls.dash = dash
	if _time < 1.0:
		return # Laden zählt nicht mit
	_frame_ms.append(ms)
	_draw_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_objects.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	# Hänger: mehr als dreimal so lang wie der gleitende Schnitt.
	_avg = ms if _avg == 0.0 else lerpf(_avg, ms, 0.05)
	if ms > _avg * 3.0 and ms > 8.0 and _spikes.size() < 25:
		_spikes.append("%5.1f s: %6.1f ms  nach: %s" % [_time, ms, ", ".join(_events.slice(-3))])
	if OS.get_environment("BENCH_SHOT") != "" and is_equal_approx(snappedf(_time, 1.0 / 60.0), 3.0):
		get_viewport().get_texture().get_image().save_png(OS.get_environment("BENCH_SHOT"))
	if _time >= _duration:
		_report()
		get_tree().quit()


func _event(name: String) -> void:
	_events.append("%s@%.1f" % [name, _time])


func _report() -> void:
	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in sorted:
		total += ms
	var count := sorted.size()
	var over := func(limit: float) -> int:
		var n := 0
		for ms in sorted:
			if ms > limit:
				n += 1
		return n
	var calls_total := 0
	var calls_max := 0
	for calls in _draw_calls:
		calls_total += calls
		calls_max = maxi(calls_max, calls)
	var objects_total := 0
	for objects in _objects:
		objects_total += objects
	var median := sorted[count / 2]
	print("BENCH %d Spieler | Bilder %d | Schnitt %.1f ms | Median %.1f | p95 %.1f | schlimmstes %.1f | >3x Median: %d | Draw Calls Schnitt %d, max %d | Objekte Schnitt %d" % [
		GameSettings.player_count, count, total / count, median, sorted[int(count * 0.95)], sorted[-1],
		over.call(median * 3.0), calls_total / count, calls_max, objects_total / count])
	for spike in _spikes:
		print("  Hänger ", spike)
