extends Node
## Test der Computergegner ohne Grafik.
##
## 1. Ein Computer (Schwer) gegen einen Menschen, der nichts drückt: Der Computer
##    muss die Runden gewinnen, ohne selbst herunterzufallen, und zwar bevor die
##    schrumpfende Arena es für ihn erledigt.
## 2. Drei Computer (Mittel) gegeneinander: Runden werden entschieden, das Match läuft.
## 3. Bambusmühle: Der Computer springt über den Balken, statt weggefegt zu werden.
## 4. Ein Mensch dasht mehrmals aus mittlerer Distanz: "Schwer" stemmt sich oder kontert.
##
## Aufruf (im Projektordner):
##   godot --headless --fixed-fps 60 res://tests/cpu_test.tscn
## Exit-Code 0 = bestanden.

const MILL := 3


class DashControls:
	extends PlayerControls
	var move := Vector2.ZERO
	var dash := false
	func get_move() -> Vector2:
		return move
	func is_dash_held() -> bool:
		return dash

var _main: Node
var _failed := false


func _ready() -> void:
	GameSettings.power_ups_enabled = false
	GameSettings.hitstop = false
	GameSettings.rounds_to_win = 3
	_run.call_deferred()


func _run() -> void:
	await _test_beats_idle_human()
	await _test_cpu_free_for_all()
	await _test_mill_jumping()
	await _test_defends_against_dash()
	print("FEHLGESCHLAGEN" if _failed else "BESTANDEN")
	get_tree().quit(1 if _failed else 0)


func _test_beats_idle_human() -> void:
	await _start(2, 1, 2, 0)
	_check(_main.human_count == 1, "Ein Mensch, ein Computer")
	_check(_main.cameras.size() == 1, "Nur der Mensch bekommt ein Bild")
	_check(_main.players[1].controls is CpuControls, "Spieler 2 ist ein Computer")
	var times: Array[float] = []
	var cpu_wins := 0
	for round_index in 3:
		var result: Array = await _play_round()
		times.append(result[1])
		if result[0] == 1:
			cpu_wins += 1
	print("Schwer gegen stehenden Menschen: %d von 3 Runden, Zeiten %s s" % [cpu_wins, times])
	_check(cpu_wins == 3, "Der Computer sollte gegen einen stehenden Gegner jede Runde gewinnen")
	for time in times:
		_check(time < 20.0, "Er sollte selbst angreifen, nicht auf das Schrumpfen warten")


func _test_cpu_free_for_all() -> void:
	await _start(4, 3, 1, 0)
	var self_outs := 0
	var decided := 0
	for round_index in 3:
		var result: Array = await _play_round()
		if result[0] >= 0:
			decided += 1
		self_outs += result[2]
	print("Drei Computer (Mittel) + stehender Mensch: %d Runden entschieden, %d Selbst-Abstürze" % [decided, self_outs])
	_check(decided >= 2, "Runden unter Computern sollten entschieden werden")


func _test_mill_jumping() -> void:
	await _start(2, 1, 2, MILL)
	await _seconds(3.3)
	var human: SumoPlayer = _main.players[0]
	var cpu: SumoPlayer = _main.players[1]
	(cpu.controls as CpuControls).players = [cpu] as Array[SumoPlayer] # niemand zum Angreifen
	var hits := [0]
	_main.arena.obstacle_hit.connect(func(p: SumoPlayer, _at: Vector3, _s: float) -> void:
		if p == cpu:
			hits[0] += 1)
	var sweeper: Sweeper = _main.arena.get_node("Sweeper")
	var turned := 0.0
	var last_angle: float = sweeper._angle
	for i in 20 * 60:
		# Der Mensch schwebt außer Reichweite, damit die Runde weiterläuft.
		human.global_position = Vector3(0, 6, 9)
		human.linear_velocity = Vector3.ZERO
		await get_tree().physics_frame
		turned += absf(angle_difference(last_angle, sweeper._angle))
		last_angle = sweeper._angle
	# Zwei Arme: Alle 180° fegt einer an jeder Stelle vorbei.
	var passes := floori(turned / PI)
	print("Mühle: Balken kam %d-mal vorbei, Computer %d-mal getroffen, noch drauf: %s" % [
		passes, hits[0], cpu.alive])
	_check(cpu.alive, "Der Computer sollte nicht von der Mühle fliegen")
	_check(passes >= 4, "Der Balken sollte mehrmals vorbeikommen")
	_check(hits[0] <= passes / 3, "Meistens sollte er rechtzeitig springen")


func _test_defends_against_dash() -> void:
	await _start(2, 1, 2, 0)
	_main.arena.shrink_delay = 999.0
	await _seconds(3.3)
	var human: SumoPlayer = _main.players[0]
	var cpu: SumoPlayer = _main.players[1]
	var controls := DashControls.new()
	human.controls = controls
	human.camera = null
	# Nur die Verteidigung prüfen: Dieser Computer greift nicht selbst mit Dash an.
	var brain: CpuControls = cpu.controls
	brain.level = brain.level.duplicate()
	brain.level["dash_rate"] = 0.0
	brain.level["tachiai"] = 0.0
	brain.level["grab_skill"] = 0.0 # und wirft nicht zwischendurch (Abklingzeit)
	var answers := {}
	cpu.technique.connect(func(_p: SumoPlayer, kind: StringName, _o: SumoPlayer) -> void:
		answers[kind] = answers.get(kind, 0) + 1)
	for i in 6:
		# Abstand 6,5 m, der Mensch dasht sofort auf den Computer zu (+X).
		# (Viel näher schafft es auch ein Mensch nicht: Der Dash trifft nach 0,2 s.)
		_place(human, Vector3(-3.5, 0.5, 0))
		_place(cpu, Vector3(3.0, 0.5, 0))
		controls.move = Vector2(1, 0)
		controls.dash = true
		await _seconds(0.6)
		controls.dash = false
		controls.move = Vector2.ZERO
		await _seconds(2.6) # Abklingzeiten (auch die des Computers) ablaufen lassen
		if not human.alive or not cpu.alive:
			break
	print("Schwer gegen Dash-Angriffe: %s" % answers)
	var defended := int(answers.get(&"counter", 0)) + int(answers.get(&"block", 0))
	_check(defended >= 2, "Schwer sollte Dash-Angriffe öfter abfangen oder kontern")


func _place(player: SumoPlayer, position: Vector3) -> void:
	player.global_position = position
	player.linear_velocity = Vector3.ZERO
	player.angular_velocity = Vector3.ZERO
	player.reset_physics_interpolation()


## Spielt bis zum Rundenende. Gibt [Sieger-Index oder -1, Dauer, Selbst-Abstürze] zurück.
## Selbst-Absturz: Ein Computer verlässt die Plattform, ohne dass in der Sekunde davor
## ein Gegner näher als 2,5 m war (also nicht gestoßen, sondern selbst hinausgerollt).
func _play_round() -> Array:
	while _main._state != 1: # PLAYING
		await get_tree().physics_frame
	var frames := 0
	var last_contact := {}
	var last_on_platform := {}
	var self_outs := 0
	var alive_before := {}
	for p: SumoPlayer in _main.players:
		alive_before[p] = p.alive
	while _main._state == 1 and frames < 90 * 60:
		await get_tree().physics_frame
		frames += 1
		for p: SumoPlayer in _main.players:
			if not p.alive:
				continue
			for q: SumoPlayer in _main.players:
				if p != q and q.alive and p.global_position.distance_to(q.global_position) < 2.5:
					last_contact[p] = frames
			var flat := Vector2(p.global_position.x, p.global_position.z)
			if flat.length() < _main.arena.radius and p.global_position.y > 0.0:
				last_on_platform[p] = frames
		for p: SumoPlayer in _main.players:
			if alive_before[p] and not p.alive:
				alive_before[p] = false
				var left: int = last_on_platform.get(p, 0)
				if left - int(last_contact.get(p, -1000)) > 60 and p.controls is CpuControls:
					self_outs += 1
	var winner := -1
	for p: SumoPlayer in _main.players:
		if p.alive:
			winner = p.player_index
	if _count_alive() != 1:
		winner = -1
	var seconds := frames / 60.0
	# Rundenpause abwarten.
	while _main._state == 2:
		await get_tree().physics_frame
	return [winner, snappedf(seconds, 0.1), self_outs]


func _count_alive() -> int:
	var n := 0
	for p: SumoPlayer in _main.players:
		if p.alive:
			n += 1
	return n


func _start(count: int, cpus: int, difficulty: int, arena: int) -> void:
	if _main:
		_main.queue_free()
		await get_tree().process_frame
	GameSettings.player_count = count
	GameSettings.cpu_count = cpus
	GameSettings.cpu_difficulty = difficulty
	GameSettings.arena_choice = arena
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	# Der Mensch drückt nichts: eigene leere Steuerung statt Tastatur.
	_main.players[0].controls = PlayerControls.new()
	# Feste Zufallszahlen: Der Test soll jedes Mal gleich ablaufen.
	for p: SumoPlayer in _main.players:
		if p.controls is CpuControls:
			(p.controls as CpuControls)._rng.seed = 1000 + p.player_index


func _seconds(time: float) -> Signal:
	return get_tree().create_timer(time, true, false, true).timeout


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("FEHLGESCHLAGEN: " + message)
		print("FEHLGESCHLAGEN: " + message)
		_failed = true
