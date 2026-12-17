class_name CpuControls
extends PlayerControls
## Computergegner. Denkt jedes Physikbild (main.gd ruft think() auf) und „drückt“
## dann dieselben Knöpfe wie ein Mensch: bewegen, springen, Dash, Packen.
## Er schummelt nicht: gleiche Abklingzeiten, gleiche Physik, und er reagiert
## erst nach seiner Reaktionszeit auf das, was die Gegner tun.
##
## Taktik, angelehnt an echte Ringer:
## - Er stellt sich zwischen Gegner und Arenamitte, damit jeder Stoß nach außen geht.
## - Er dasht, wenn der Weg frei ist und er sich dabei nicht selbst hinausschießt.
## - Steht der Gegner dicht vor ihm oder stemmt sich, packt er und wirft zum Rand.
## - Kommt ein Dash auf ihn zu, stemmt er sich (rechtzeitig = Konter) oder weicht aus.
## - Holt jemand zum Wurf gegen ihn aus, rammt er ihn mit einem Dash.
## - Am Rand zieht er zur Mitte, über der Kante rettet er sich mit dem Doppelsprung.
## - Er springt über den Balken der Bambusmühle und meidet Laternen und Trommeln.
##
## Die Stärke (Leicht/Mittel/Schwer) steuert Reaktionszeit, Zielgenauigkeit, wie oft
## er angreift und wie gut er Techniken und Gefahren erkennt.

const LEVELS: Array[Dictionary] = [
	{ # Leicht
		"reaction": 0.6, "aim_noise": 0.5, "dash_rate": 0.4, "grab_skill": 0.25,
		"defense": 0.1, "edge_margin": 1.0, "jump_skill": 0.4, "power_ups": false,
		"tachiai": 0.0, "self_check": 0.3, "speed": 0.75,
	},
	{ # Mittel
		"reaction": 0.32, "aim_noise": 0.22, "dash_rate": 0.85, "grab_skill": 0.6,
		"defense": 0.35, "edge_margin": 2.2, "jump_skill": 0.8, "power_ups": true,
		"tachiai": 0.4, "self_check": 0.75, "speed": 0.95,
	},
	{ # Schwer
		"reaction": 0.15, "aim_noise": 0.06, "dash_rate": 2.0, "grab_skill": 1.0,
		"defense": 0.8, "edge_margin": 2.8, "jump_skill": 0.97, "power_ups": true,
		"tachiai": 0.9, "self_check": 1.0, "speed": 1.0,
	},
]

## Pause, bevor der Knopf erneut gedrückt werden darf (der Spieler reagiert nur auf neues Drücken).
const RELEASE_TIME := 0.05

var player: SumoPlayer
var players: Array[SumoPlayer] = []
var arena: Arena
var spawner: PowerUpSpawner
var level: Dictionary = LEVELS[1]
var level_index := 1

var _rng := RandomNumberGenerator.new()
var _move := Vector2.ZERO
# Haltezeiten der Knöpfe: > 0 gedrückt, <= 0 losgelassen.
var _jump_left := 0.0
var _dash_left := 0.0
var _grab_left := 0.0
var _target: SumoPlayer
var _retarget_left := 0.0
var _since_go := 0.0
var _go_dash_at := -1.0
var _was_frozen := true
## Pro Gegner: wie lange er schon gefährlich auf uns zukommt, und ob wir schon entschieden haben.
var _threat_time := {}
var _threat_decided := {}
var _sweep_decided := false
## Frames, in denen die Griff-Taste losgelassen bleibt (für einen neuen Tastendruck).
var _grab_release_frames := 0
## Richtung, in die wir den gepackten Gegner werfen wollen.
var _throw_dir := Vector3.ZERO
## Ausweichschritt zur Seite (Henka), solange > 0.
var _sidestep_left := 0.0
var _sidestep_dir := Vector3.ZERO
## Leichtes Schlingern, damit er nicht wie ein Roboter läuft.
var _wobble_angle := 0.0
var _props: Array[ArenaProp] = []
var _sweeper: Sweeper


func _init(difficulty := 1) -> void:
	level_index = clampi(difficulty, 0, LEVELS.size() - 1)
	level = LEVELS[level_index]
	_rng.randomize()


## Einmal nach dem Erzeugen: wen er steuert und was er sehen darf.
func setup(own: SumoPlayer, all: Array[SumoPlayer], current_arena: Arena, power_ups: PowerUpSpawner) -> void:
	player = own
	players = all
	arena = current_arena
	spawner = power_ups
	_props.clear()
	_sweeper = null
	for node in arena.find_children("*", "", true, false):
		if node is ArenaProp:
			_props.append(node)
		elif node is Sweeper:
			_sweeper = node


func describe() -> String:
	return "Computer · %s" % GameSettings.CPU_DIFFICULTY_NAMES[level_index]


func is_any_input() -> bool:
	return false


func get_move() -> Vector2:
	return _move


func get_camera_axis() -> float:
	return 0.0


func is_jump_held() -> bool:
	return _jump_left > 0.0


func is_dash_held() -> bool:
	return _dash_left > 0.0


func is_grab_held() -> bool:
	return _grab_left > 0.0 and _grab_release_frames <= 0


## Ein Denkschritt. Läuft vor der Physik der Spieler (main.gd, _physics_process).
func think(delta: float) -> void:
	_grab_release_frames = maxi(_grab_release_frames - 1, 0)
	_jump_left -= delta
	_dash_left -= delta
	_grab_left -= delta
	_sidestep_left -= delta
	if player == null or not player.alive:
		_move = Vector2.ZERO
		return
	if player.freeze:
		# Countdown: nichts drücken (kein Fehlstart). Den Tachi-ai schon planen.
		_move = Vector2.ZERO
		if not _was_frozen or _go_dash_at < 0.0:
			_plan_start()
		_was_frozen = true
		_since_go = 0.0
		return
	_was_frozen = false
	_since_go += delta

	var me := _flat(player.global_position)
	var radius := arena.radius
	var from_center := me.length()
	var desired := Vector3.ZERO

	_retarget_left -= delta
	if _target == null or not _target.alive or _retarget_left <= 0.0:
		_target = _pick_target(me)
		_retarget_left = _rng.randf_range(0.8, 1.6)
	if _target == null:
		# Niemand da: in Ruhe auf halbem Weg zur Mitte warten, Gefahren trotzdem meiden.
		var rest := me.normalized() * radius * 0.4 if from_center > 0.1 else Vector3.RIGHT * radius * 0.4
		var wait := (rest - me).limit_length(1.0)
		_jump_over_sweeper()
		_set_move(_avoid_obstacles(me, wait), 0.6)
		return

	var them := _flat(_target.global_position)
	var to_target := them - me
	var distance := to_target.length()
	var toward := to_target / distance if distance > 0.01 else Vector3.FORWARD
	# Wohin der Gegner fallen würde: von der Mitte weg.
	var outward := them.normalized() if them.length() > 0.5 else toward

	# 1. Über der Kante oder am Fallen: zur Mitte, notfalls Doppelsprung.
	var falling := player.global_position.y < 0.35 and not player.is_grounded()
	if from_center > radius - 0.2 or falling:
		desired = -me.normalized()
		if falling and player.linear_velocity.y < 0.0:
			_press_jump()
		_set_move(desired)
		return

	# 2. Gefahr erkennen: Dash auf uns zu, oder jemand holt zum Wurf gegen uns aus.
	if _react_to_threats(me, delta):
		return

	# 3. Angriffsposition: zwischen Gegner und Mitte, dann nach außen drücken.
	var behind := them - outward * 1.6
	if distance < 2.6 or me.length() < them.length() - 0.5 and toward.dot(outward) > 0.4:
		desired = toward
	else:
		desired = (behind - me).normalized()

	# Power-up einsammeln, wenn es näher liegt als der Gegner.
	if level["power_ups"] and spawner != null:
		var best: Vector3 = Vector3.INF
		for power_up in spawner.get_active():
			var spot := _flat(power_up.global_position)
			if spot.length() < radius - 1.0 and spot.distance_to(me) < minf(distance, 7.0) \
					and (best == Vector3.INF or spot.distance_to(me) < best.distance_to(me)):
				best = spot
		if best != Vector3.INF and distance > 2.5:
			desired = (best - me).normalized()

	# 4. Angriff: Tachi-ai, Wurf, Dash.
	if _go_dash_at >= 0.0 and _since_go >= _go_dash_at:
		_go_dash_at = -1.0
		if player.get_dash_charge() >= 1.0:
			_set_move(_aim(toward))
			_press_dash()
			return
	if _try_throw(distance, toward, outward):
		return
	if _target.is_bracing() and level["grab_skill"] > 0.5:
		desired = toward # Gegen Stemmen hilft nur Packen: ran an ihn.
	elif _try_dash(me, distance, toward, outward, delta):
		return

	# 5. Am Rand vorsichtig: Bewegung nach außen streichen, zu viel Schwung abbremsen.
	desired = _edge_caution(me, desired)

	# 6. Laternen, Trommeln und den Pfosten der Mühle umlaufen, über den Balken springen.
	desired = _avoid_obstacles(me, desired)
	_jump_over_sweeper()

	if _sidestep_left > 0.0:
		desired = _sidestep_dir
	_wobble_angle = lerp_angle(_wobble_angle, _rng.randf_range(-0.6, 0.6), delta * 2.0)
	_set_move(desired.rotated(Vector3.UP, _wobble_angle * float(level["aim_noise"])), float(level["speed"]))


# --- Entscheidungen -----------------------------------------------------------

## Je näher an der Kante, desto mehr wird der Anteil nach außen gestrichen und
## in Richtung Mitte gedreht. Rollt er schnell nach außen, bremst er voll.
func _edge_caution(me: Vector3, desired: Vector3) -> Vector3:
	var from_center := me.length()
	if from_center < 0.1:
		return desired
	var margin: float = level["edge_margin"]
	var radius := arena.radius
	var out := me / from_center
	var outward_speed := _flat(player.linear_velocity).dot(out)
	# Bremsweg bei Vollbremsung etwa v² / (2 · 10 m/s²).
	var stop_distance := outward_speed * absf(outward_speed) / 20.0
	if from_center + stop_distance > radius - 0.8 and _rng.randf() < float(level["self_check"]) + 0.3:
		return -out
	var danger := clampf((from_center - (radius - margin)) / margin, 0.0, 1.0)
	if danger <= 0.0:
		return desired
	var outward_part := desired.dot(out)
	if outward_part > 0.0:
		desired -= out * outward_part * (0.5 + danger)
	return (desired - out * danger).normalized()


## Nächster Gegner, bevorzugt einer nah am Rand oder schon erschöpft.
func _pick_target(me: Vector3) -> SumoPlayer:
	var best: SumoPlayer = null
	var best_score := INF
	for other in players:
		if other == player or not other.alive:
			continue
		var spot := _flat(other.global_position)
		var score := spot.distance_to(me) - (spot.length() / maxf(arena.radius, 1.0)) * 3.0 - other.fatigue * 2.0
		if other == _target:
			score -= 1.5 # nicht ständig umentscheiden
		if score < best_score:
			best_score = score
			best = other
	return best


## Reaktion auf Dash-Angriffe und Würfe. true = diese Runde nichts anderes tun.
func _react_to_threats(me: Vector3, delta: float) -> bool:
	var reaction: float = level["reaction"]
	var handled := false
	for other in players:
		if other == player or not other.alive:
			continue
		var key := other.get_instance_id()
		var offset := me - _flat(other.global_position)
		var distance := offset.length()
		var coming := other.is_dashing() and distance < 7.0 and distance > 0.01 \
			and _flat(other.linear_velocity).dot(offset / distance) > 6.0
		var grabbing := other.get_throw_target() == player
		if not coming and not grabbing:
			_threat_time[key] = 0.0
			_threat_decided[key] = false
			continue
		_threat_time[key] = float(_threat_time.get(key, 0.0)) + delta
		if _threat_decided.get(key, false) or _threat_time[key] < reaction:
			continue
		_threat_decided[key] = true
		if _rng.randf() >= float(level["defense"]):
			continue # nicht erkannt
		if grabbing and player.get_dash_charge() >= 1.0:
			# Dash schlägt Ausholen.
			_set_move(-offset.normalized())
			_press_dash()
			handled = true
		elif coming and distance > 0.9 and player.get_grab_charge() >= 1.0:
			# Stemmen; kommt es rechtzeitig, wird daraus ein Konter.
			# Die Taste muss neu gedrückt werden: war sie noch gehalten, kurz loslassen.
			_grab_release_frames = 1 if is_grab_held() else 0
			_grab_left = 0.6
			_move = Vector2.ZERO
			handled = true
		elif coming:
			# Henka: zur Seite ausweichen.
			var side := Vector3.UP.cross(offset).normalized()
			if side.dot(-me) < 0.0:
				side = -side # lieber zur Mitte ausweichen als zum Rand
			_sidestep_dir = side
			_sidestep_left = 0.35
	if _grab_left > 0.0 and player.is_bracing():
		_move = Vector2.ZERO
		return true
	return handled


func _try_throw(distance: float, toward: Vector3, outward: Vector3) -> bool:
	if player.get_throw_target() != null:
		# Während des Ausholens zum Rand lenken (seitlich geht auch, rückwärts nicht).
		var dir := _throw_dir if _throw_dir != Vector3.ZERO else toward
		_set_move(dir)
		return true
	# Wie in player.gd: beide Kugelradien plus Griffweite, etwas Sicherheitsabstand.
	var reach := player.grab_reach + 0.5 * (player.size_factor + _target.size_factor) - 0.1
	if distance > reach or _target.is_dashing() or player.get_grab_charge() < 1.0:
		return false
	var rate: float = level["grab_skill"] * (6.0 if _target.is_bracing() else 2.5)
	if _rng.randf() >= rate * player.get_physics_process_delta_time():
		return false
	# Zum Rand werfen; zeigt der Rand nach hinten, zur Seite.
	_throw_dir = outward
	if _throw_dir.dot(toward) < 0.0:
		_throw_dir = (_throw_dir - toward * _throw_dir.dot(toward)).normalized()
	if _throw_dir == Vector3.ZERO:
		_throw_dir = toward
	_set_move(toward) # zum Gegner schauen, sonst packt man ins Leere
	_grab_left = 0.1
	return true


func _try_dash(me: Vector3, distance: float, toward: Vector3, outward: Vector3, delta: float) -> bool:
	if player.get_dash_charge() < 1.0 or distance < 1.6 or distance > 6.5:
		return false
	if _rng.randf() >= float(level["dash_rate"]) * delta:
		return false
	var dir := _aim(toward)
	# Würde der Gegner nur zur Mitte rutschen? Dann lieber erst in Position gehen.
	if toward.dot(outward) < -0.2 and _rng.randf() < float(level["self_check"]):
		return false
	# Nicht selbst hinausschießen: Wo landen wir, falls wir vorbeirutschen?
	var landing := me + dir * (distance + 2.5)
	if landing.length() > arena.radius - 0.5 and _rng.randf() < float(level["self_check"]):
		return false
	_set_move(dir)
	_press_dash()
	return true


func _jump_over_sweeper() -> void:
	if _sweeper == null or not player.is_grounded():
		return
	var time := _sweeper.time_until_sweep(player.global_position)
	if time > 0.6:
		_sweep_decided = false
	elif time > 0.08 and time < 0.42 and not _sweep_decided:
		_sweep_decided = true
		if _rng.randf() < float(level["jump_skill"]):
			_press_jump()


func _avoid_obstacles(me: Vector3, desired: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for prop in _props:
		if not prop.visible:
			continue
		var offset := me - _flat(prop.global_position)
		var gap := offset.length() - prop.footprint
		if gap < 1.4 and offset.length() > 0.01:
			# Seitlich vorbei statt frontal dagegen.
			var away := offset.normalized()
			var side := Vector3.UP.cross(away)
			if side.dot(desired) < 0.0:
				side = -side
			push += (away + side) * (1.4 - gap)
	if _sweeper != null:
		var offset := me - _flat(_sweeper.global_position)
		if offset.length() < Sweeper.POST_RADIUS + 1.2 and offset.length() > 0.01:
			push += offset.normalized() * 1.5
	return (desired + push).normalized() if push != Vector3.ZERO else desired


func _plan_start() -> void:
	# Mit Wahrscheinlichkeit "tachiai" kommt der Dash schnell genug für den Tachi-ai.
	if _rng.randf() < float(level["tachiai"]):
		_go_dash_at = _rng.randf_range(0.05, 0.3)
	else:
		_go_dash_at = float(level["reaction"]) + _rng.randf_range(0.2, 0.8)


# --- Hilfen -------------------------------------------------------------------

func _press_jump() -> void:
	if _jump_left < -RELEASE_TIME:
		_jump_left = 0.12


func _press_dash() -> void:
	if _dash_left < -RELEASE_TIME:
		_dash_left = 0.08


## Zielfehler je nach Stärke.
func _aim(direction: Vector3) -> Vector3:
	var noise: float = level["aim_noise"]
	return direction.rotated(Vector3.UP, _rng.randf_range(-noise, noise))


## Weltrichtung -> Eingabe. Der Computer hat keine Kamera: x = +X, y = -Z (siehe player.gd).
func _set_move(direction: Vector3, strength := 1.0) -> void:
	_move = Vector2(direction.x, -direction.z).limit_length(1.0) * strength


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
