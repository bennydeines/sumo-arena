class_name SumoPlayer
extends RigidBody3D
## Ein Sumo-Ringer: läuft, springt, dasht und schubst Gegner von der Plattform.
##
## Techniken (angelehnt an echtes Sumo):
## - Tachi-ai: Wer direkt nach "LOS!" dasht, startet mit einem stärkeren Dash.
##   Wer schon vorher drückt, macht einen Fehlstart und steht kurz benommen da.
## - Packen (Uwatenage): Steht ein Gegner direkt vor einem (und dasht nicht gerade
##   auf einen zu), packt man ihn und wirft
##   ihn nach kurzem Ausholen in die gedrückte Richtung (nach vorn oder zur Seite).
## - Stemmen: Ohne Gegner vor sich stemmt man sich in den Boden: kaum zu schieben,
##   aber langsam, und die Kraft reicht nur kurz. Kommt ein Dash ganz am Anfang des
##   Stemmens, gibt es einen Konter (Hatakikomi): Der Angreifer fliegt selbst.
##   Schere-Stein-Papier: Dash schlägt Ausholen, Stemmen schlägt Dash, Wurf schlägt Stemmen.
## - Doppelsprung: einmal pro Luftphase, um sich an den Rand zurückzuretten.
## - Erschöpfung: Jeder harte Treffer macht etwas leichter wegzustoßen (bis zur Runde).
##
## Physikalisch ist der Ringer eine Kugel. Sichtbar ist nur die Figur
## (sumo_figure.gd), die immer aufrecht obendrauf sitzt.
##
## Alle Balancing-Werte sind @export: In der player.tscn im Inspector anpassen.

signal eliminated(player: SumoPlayer)
signal jumped(player: SumoPlayer)
signal dashed(player: SumoPlayer)
## Wir haben einen Gegner gerammt. strength = Stoß in m/s, was_dash = Dash-Treffer.
signal bumped(attacker: SumoPlayer, victim: SumoPlayer, strength: float, was_dash: bool)
## Die Wirkung eines Power-ups ist abgelaufen.
signal power_up_ended(player: SumoPlayer)
## Eine Technik: kind = &"windup", &"throw", &"whiff", &"brace", &"block",
## &"counter", &"tachiai", &"false_start" oder &"air_jump". other = Gegner oder null.
signal technique(player: SumoPlayer, kind: StringName, other: SumoPlayer)

@export_group("Bewegung")
## Beschleunigung am Boden (m/s²).
@export var move_accel := 30.0
## Anteil der Beschleunigung in der Luft.
@export_range(0.0, 1.0) var air_control := 0.35
## Bremst am Boden. Höchsttempo ≈ move_accel / ground_drag.
@export var ground_drag := 2.6
@export var jump_velocity := 7.5

@export_group("Dash")
## Tempo-Schub beim Dash (m/s).
@export var dash_speed := 13.0
## So lange zählt ein Treffer als Dash-Treffer (Sekunden).
@export var dash_duration := 0.35
@export var dash_cooldown := 1.4

@export_group("Schubsen")
## Grundstoß bei jeder Berührung (m/s).
@export var push_base := 1.0
## Zusätzlicher Stoß pro m/s, mit dem man auf den Gegner zurollt.
@export var push_speed_factor := 0.3
## Extrastoß bei einem Treffer während des Dashs (m/s).
@export var dash_push_bonus := 5.0
## Unter dieser Höhe ist man ausgeschieden.
@export var fall_limit := -8.0

@export_group("Packen und Werfen")
## So weit darf der Gegner zwischen den Körpern entfernt sein (m).
@export var grab_reach := 0.8
## Ausholen vor dem Wurf (s). In der Zeit kann ein Dash den Wurf abbrechen.
@export var throw_windup := 0.22
## Wurfstoß (m/s) waagrecht und nach oben.
@export var throw_push := 10.0
@export var throw_lift := 4.5
@export var throw_cooldown := 1.5
## So lange ist der Geworfene ohne Kontrolle (s).
@export var throw_stun := 0.35

@export_group("Stemmen und Konter")
## So lange reicht die Kraft zum Stemmen (s). Lädt sich danach wieder auf.
@export var brace_max_time := 1.5
@export var brace_recharge := 0.75
@export var brace_cooldown := 0.5
## Anteil der Stöße, der beim Stemmen noch ankommt.
@export_range(0.0, 1.0) var brace_push_factor := 0.2
## Anteil der Laufbeschleunigung beim Stemmen.
@export_range(0.0, 1.0) var brace_move_factor := 0.25
## So viel stärker bremst der Boden beim Stemmen.
@export var brace_drag_factor := 3.0
## Ein Dash in dieser Zeit nach Beginn des Stemmens wird gekontert (s).
@export var counter_window := 0.3
@export var counter_push := 9.0
@export var counter_stun := 0.8

@export_group("Start, Sprünge, Erschöpfung")
## So lange nach "LOS!" zählt ein Dash als Tachi-ai (s).
@export var tachiai_window := 0.35
@export var tachiai_factor := 1.4
@export var false_start_stun := 0.8
@export var air_jump_velocity := 6.5
## So viel leichter wird man pro Wurf oder Konter wegzustoßen (0.15 = 15 %) ...
@export var fatigue_per_hit := 0.15
## ... und pro Dash-Treffer.
@export var fatigue_per_dash := 0.1
@export var fatigue_max := 1.0

@export_group("Power-ups")
## Schwergewicht: so viel mal schwerer.
@export var heavy_mass_factor := 3.0
## Riesenwuchs: so viel mal größer ...
@export var giant_scale := 1.6
## ... und so viel mal schwerer.
@export var giant_mass_factor := 2.0
## Turbo: so viel mal mehr Beschleunigung (und damit Höchsttempo).
@export var turbo_accel_factor := 1.6
## Turbo: Anteil der normalen Dash-Abklingzeit.
@export var turbo_cooldown_factor := 0.35

## Bodeneigenschaften der Arena (1 = normal, kleiner = rutschiger). Setzt main.gd.
var ground_drag_factor := 1.0
var move_accel_factor := 1.0

var player_index := 0
var color := Color.WHITE
var controls: PlayerControls
## Die Kamera dieses Spielers. Bewegung ist relativ zu ihrer Blickrichtung.
var camera: Camera3D
var alive := true
var input_enabled := false
## Aktives Power-up mit Dauer (Schockwelle wirkt sofort und taucht hier nicht auf).
var power_kind := PowerUp.Kind.NONE
var power_time_left := 0.0
## Aktuelle Größe: 1 = normal, wächst und schrumpft weich.
var size_factor := 1.0
## Erschöpfung: 0 = frisch, 1 = man fliegt doppelt so weit.
var fatigue := 0.0
## Setzt main.gd kurz vor "LOS!": Wer jetzt dasht, macht einen Fehlstart.
var watch_false_start := false

var _dash_time_left := 0.0
var _dash_cooldown_left := 0.0
var _dash_cooldown_total := 1.0
# Starten mit true, damit ein schon gedrückter Knopf nicht sofort auslöst.
var _jump_was_held := true
var _dash_was_held := true
var _velocity_before_step := Vector3.ZERO
var _last_push_time := {}
var _figure: SumoFigure
var _grounded := false
var _move_dir := Vector3.ZERO
var _celebrating := false
var _dash_trail: CPUParticles3D
var _base_mass := 0.0
var _base_radius := 0.0
var _target_size := 1.0
var _grab_was_held := true
var _stun_left := 0.0
var _since_start := 0.0
var _false_started := false
var _air_jumps_left := 1
var _bracing := false
var _brace_elapsed := 0.0
var _brace_stamina := 0.0
var _grab_cooldown_left := 0.0
var _grab_cooldown_total := 1.0
var _windup_left := 0.0
var _throw_target: SumoPlayer
var _throw_flash := 0.0
var _tag_name := "P1"

@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _tag: Label3D = $NameTag
@onready var _radius: float = (_collision.shape as SphereShape3D).radius


func _ready() -> void:
	_base_mass = mass
	_base_radius = _radius
	# Die Kugelform ist in der Szene geteilt; jeder Spieler braucht eine eigene,
	# sonst würden bei Riesenwuchs alle Bälle gleichzeitig wachsen.
	_collision.shape = _collision.shape.duplicate()
	add_to_group(&"sumo_players")
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	# Das Namensschild soll nicht mitrollen.
	_tag.top_level = true
	_tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func setup(index: int, player_color: Color, is_cpu := false) -> void:
	player_index = index
	color = player_color
	if _figure:
		_figure.queue_free()
	_figure = SumoFigure.new(player_color)
	# Die Figur rollt nicht mit der Kugel mit; ihre Position setzt _update_figure().
	_figure.top_level = true
	_figure.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_figure)
	_tag_name = ("CPU %d" if is_cpu else "P%d") % (index + 1)
	_tag.text = _tag_name
	_tag.modulate = player_color.lightened(0.35)
	_create_dash_trail(player_color)


## Setzt den Spieler eingefroren an den Startpunkt.
func reset_to(spawn: Vector3) -> void:
	alive = true
	input_enabled = false
	freeze = true
	global_transform = Transform3D(Basis.IDENTITY, spawn)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_dash_time_left = 0.0
	_dash_cooldown_left = 0.0
	_jump_was_held = true
	_dash_was_held = true
	_grab_was_held = true
	_move_dir = Vector3.ZERO
	fatigue = 0.0
	watch_false_start = false
	_false_started = false
	_stun_left = 0.0
	_since_start = 0.0
	_air_jumps_left = 1
	_bracing = false
	_brace_stamina = brace_max_time
	_grab_cooldown_left = 0.0
	_windup_left = 0.0
	_throw_target = null
	_celebrating = false
	_last_push_time.clear()
	_clear_power_up()
	_set_size(1.0)
	_collision.set_deferred("disabled", false)
	show()
	reset_physics_interpolation()
	if _figure:
		_figure.face_toward(-spawn) # zur Arenamitte
	_update_tag()
	_update_figure()


## Gibt Physik und Steuerung frei (nach dem Countdown).
func start() -> void:
	freeze = false
	input_enabled = true
	watch_false_start = false
	_since_start = 0.0
	if _false_started:
		_stun_left = false_start_stun


## Siegerjubel bis zur nächsten Runde.
func celebrate() -> void:
	_celebrating = true


func is_dashing() -> bool:
	return _dash_time_left > 0.0


## 0 = Dash gerade benutzt, 1 = Dash bereit.
func get_dash_charge() -> float:
	return 1.0 - clampf(_dash_cooldown_left / _dash_cooldown_total, 0.0, 1.0)


## Kraft für Packen/Stemmen: 0 = leer oder Abklingzeit, 1 = voll.
func get_grab_charge() -> float:
	if _grab_cooldown_left > 0.0:
		return 1.0 - clampf(_grab_cooldown_left / _grab_cooldown_total, 0.0, 1.0)
	return clampf(_brace_stamina / brace_max_time, 0.0, 1.0)


func is_bracing() -> bool:
	return _bracing


func is_grounded() -> bool:
	return _grounded


## Wen wir gerade zum Wurf packen (während des Ausholens), sonst null.
func get_throw_target() -> SumoPlayer:
	return _throw_target if _windup_left > 0.0 else null


func is_stunned() -> bool:
	return _stun_left > 0.0


## Wird vom anderen Spieler aufgerufen, wenn er uns rammt.
## velocity_change gilt für einen normal schweren Ball; schwere Bälle fliegen weniger weit.
## Erschöpfung verstärkt den Stoß; fatigue_gain kommt danach dazu (harte Treffer).
func receive_push(velocity_change: Vector3, fatigue_gain := 0.0) -> void:
	velocity_change *= 1.0 + fatigue
	fatigue = minf(fatigue + fatigue_gain, fatigue_max)
	apply_central_impulse(velocity_change * _base_mass)
	if _figure:
		_figure.wobble(velocity_change * _base_mass / mass)
	# Ein harter Treffer reißt aus dem Ausholen.
	if velocity_change.length() > 3.0 and _windup_left > 0.0:
		_windup_left = 0.0
		_throw_target = null
		_start_grab_cooldown(brace_cooldown)


## Kurz ohne Kontrolle (geworfen, gekontert, Fehlstart).
func stun(seconds: float) -> void:
	_stun_left = maxf(_stun_left, seconds)
	_end_brace()
	_windup_left = 0.0
	_throw_target = null


## Wind schiebt den Ball. Schwere Bälle (Schwergewicht) trotzen ihm besser.
func apply_wind(acceleration: Vector3) -> void:
	apply_central_force(acceleration * _base_mass)


## Startet die Wirkung eines Power-ups. Ein neues ersetzt ein altes.
func apply_power_up(kind: PowerUp.Kind, duration: float) -> void:
	_clear_power_up()
	power_kind = kind
	power_time_left = duration
	match kind:
		PowerUp.Kind.HEAVY:
			mass = _base_mass * heavy_mass_factor
			if _figure:
				_figure.set_heavy(true)
		PowerUp.Kind.GIANT:
			mass = _base_mass * giant_mass_factor
			_target_size = giant_scale


func _clear_power_up() -> void:
	power_kind = PowerUp.Kind.NONE
	power_time_left = 0.0
	if _base_mass > 0.0:
		mass = _base_mass
	_target_size = 1.0
	if _figure:
		_figure.set_heavy(false)


func _set_size(factor: float) -> void:
	size_factor = factor
	_radius = _base_radius * factor
	(_collision.shape as SphereShape3D).radius = _radius


func _physics_process(delta: float) -> void:
	if not alive:
		return
	_dash_time_left = maxf(_dash_time_left - delta, 0.0)
	_dash_cooldown_left = maxf(_dash_cooldown_left - delta, 0.0)

	_grab_cooldown_left = maxf(_grab_cooldown_left - delta, 0.0)
	_throw_flash = maxf(_throw_flash - delta, 0.0)

	if global_position.y < fall_limit:
		_eliminate()
		return
	if freeze:
		_check_false_start()
		return
	_since_start += delta
	_stun_left = maxf(_stun_left - delta, 0.0)

	if power_kind != PowerUp.Kind.NONE:
		power_time_left -= delta
		if power_time_left <= 0.0:
			_clear_power_up()
			power_up_ended.emit(self)
	if not is_equal_approx(size_factor, _target_size):
		_set_size(move_toward(size_factor, _target_size, delta * 3.0))
	_velocity_before_step = linear_velocity

	var grounded := _is_grounded()
	_grounded = grounded
	if grounded:
		_air_jumps_left = 1
	if grounded and not is_dashing():
		var horizontal := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		var drag := ground_drag * ground_drag_factor * (brace_drag_factor if _bracing else 1.0)
		apply_central_force(-horizontal * drag * mass)

	if _bracing:
		_brace_elapsed += delta
		_brace_stamina = maxf(_brace_stamina - delta, 0.0)
	else:
		_brace_stamina = minf(_brace_stamina + delta * brace_recharge, brace_max_time)

	if not input_enabled or controls == null or _stun_left > 0.0:
		_move_dir = Vector3.ZERO
		_end_brace()
		_remember_buttons()
		return

	var move_dir := _camera_relative(controls.get_move())
	_move_dir = move_dir
	var accel := move_accel * move_accel_factor * (1.0 if grounded else air_control)
	if power_kind == PowerUp.Kind.TURBO:
		accel *= turbo_accel_factor
	if _bracing:
		accel *= brace_move_factor
	elif _windup_left > 0.0:
		accel *= 0.5
	apply_central_force(move_dir * accel * mass)

	if _windup_left > 0.0:
		_windup_left -= delta
		if _windup_left <= 0.0:
			_throw(move_dir)

	var grab_held := controls.is_grab_held()
	if grab_held and not _grab_was_held and _grab_cooldown_left <= 0.0 \
			and _windup_left <= 0.0 and not is_dashing():
		var target := _find_grab_target()
		# Dasht der Gegner gerade auf uns zu, wird aus Packen immer Stemmen (sonst
		# würde der Dash das Ausholen ohnehin unterbrechen).
		if target != null and not target.is_dashing():
			_throw_target = target
			_windup_left = throw_windup
			technique.emit(self, &"windup", target)
		elif grounded and _brace_stamina > brace_max_time * 0.2:
			_bracing = true
			_brace_elapsed = 0.0
			technique.emit(self, &"brace", null)
	if _bracing and (not grab_held or _brace_stamina <= 0.0 or not grounded):
		_end_brace()

	var jump_held := controls.is_jump_held()
	if jump_held and not _jump_was_held and not _bracing:
		if grounded:
			linear_velocity.y = jump_velocity
			jumped.emit(self)
		elif _air_jumps_left > 0:
			_air_jumps_left -= 1
			linear_velocity.y = air_jump_velocity
			technique.emit(self, &"air_jump", null)

	var dash_held := controls.is_dash_held()
	if dash_held and not _dash_was_held and _dash_cooldown_left <= 0.0 and _windup_left <= 0.0:
		_end_brace()
		_dash(move_dir)
	_remember_buttons()


func _remember_buttons() -> void:
	if controls == null:
		return
	_jump_was_held = controls.is_jump_held()
	_dash_was_held = controls.is_dash_held()
	_grab_was_held = controls.is_grab_held()


## Dash vor "LOS!" = Fehlstart (Strafe beim Start, siehe start()).
func _check_false_start() -> void:
	if controls == null:
		return
	var dash_held := controls.is_dash_held()
	if watch_false_start and dash_held and not _dash_was_held and not _false_started:
		_false_started = true
		technique.emit(self, &"false_start", null)
	_remember_buttons()


func _end_brace() -> void:
	if _bracing:
		_bracing = false
		_start_grab_cooldown(brace_cooldown)


func _start_grab_cooldown(seconds: float) -> void:
	_grab_cooldown_left = seconds
	_grab_cooldown_total = seconds


## Nächster Gegner direkt vor uns, oder null.
func _find_grab_target() -> SumoPlayer:
	var forward := _facing()
	var best: SumoPlayer = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(&"sumo_players"):
		var other := node as SumoPlayer
		if other == self or not other.alive or other.freeze:
			continue
		var offset := other.global_position - global_position
		if absf(offset.y) > 1.0:
			continue
		offset.y = 0.0
		var distance := offset.length()
		if distance > _radius + other._radius + grab_reach or distance < 0.01:
			continue
		if offset.dot(forward) / distance < 0.35: # nur vor uns (etwa ±70°)
			continue
		if distance < best_distance:
			best = other
			best_distance = distance
	return best


## Wurf nach dem Ausholen. Richtung: Eingabe (nach vorn oder zur Seite), sonst geradeaus.
func _throw(move_dir: Vector3) -> void:
	var target := _throw_target
	_throw_target = null
	_start_grab_cooldown(throw_cooldown)
	var offset := Vector3.ZERO
	if target != null and target.alive:
		offset = target.global_position - global_position
	offset.y = 0.0
	var reach := _radius + target._radius + grab_reach + 0.5 if target != null else 0.0
	if target == null or not target.alive or offset.length() > reach or offset.length() < 0.01:
		technique.emit(self, &"whiff", null)
		return
	var toward := offset.normalized()
	var dir := move_dir
	if dir.length_squared() < 0.04:
		dir = toward
	elif dir.dot(toward) < 0.0:
		# Nicht durch sich selbst hindurch werfen: nur den Anteil zur Seite behalten.
		dir -= toward * dir.dot(toward)
		if dir.length_squared() < 0.01:
			dir = toward
	dir = (dir.normalized() + toward * 0.3).normalized()
	var strength := throw_push * sqrt(mass / _base_mass)
	target.stun(throw_stun)
	target.receive_push(dir * strength + Vector3.UP * throw_lift, fatigue_per_hit)
	# Wir selbst bleiben stehen (Rückstoß abfangen), die Figur dreht sich mit.
	linear_velocity = Vector3(linear_velocity.x * 0.3, linear_velocity.y, linear_velocity.z * 0.3)
	_throw_flash = 0.3
	technique.emit(self, &"throw", target)


## Konter beim frühen Stemmen: Der Angreifer prallt ab und ist kurz benommen.
func _counter(attacker: SumoPlayer, direction: Vector3) -> void:
	# Wir stehen wie ein Fels: Der Schwung aus dem Zusammenprall verpufft.
	linear_velocity = Vector3(0.0, linear_velocity.y, 0.0)
	attacker.stun(counter_stun)
	var v := attacker.linear_velocity
	attacker.linear_velocity = Vector3(0.0, v.y, 0.0)
	attacker.receive_push(direction * counter_push + Vector3.UP * 2.5, fatigue_per_hit)
	_end_brace()
	_grab_cooldown_left = 0.0
	_brace_stamina = brace_max_time
	technique.emit(self, &"counter", attacker)


func _process(_delta: float) -> void:
	_update_tag()
	_update_figure()
	if _dash_trail:
		var turbo_rolling := power_kind == PowerUp.Kind.TURBO and linear_velocity.length() > 4.0
		_dash_trail.emitting = (is_dashing() or turbo_rolling) and visible


func _dash(move_dir: Vector3) -> void:
	var dir := move_dir
	if dir.length_squared() < 0.01:
		dir = _camera_forward()
	dir = dir.normalized()
	# Seitliches Tempo verwerfen, damit der Dash genau in Blickrichtung geht.
	var velocity := linear_velocity
	var forward_speed := maxf(velocity.dot(dir), 0.0)
	var speed := dash_speed
	_dash_time_left = dash_duration
	if _since_start <= tachiai_window:
		speed *= tachiai_factor
		_dash_time_left *= 1.5
		technique.emit(self, &"tachiai", null)
	linear_velocity = dir * (forward_speed + speed) + Vector3.UP * velocity.y
	_dash_cooldown_left = dash_cooldown
	if power_kind == PowerUp.Kind.TURBO:
		_dash_cooldown_left *= turbo_cooldown_factor
	_dash_cooldown_total = _dash_cooldown_left
	dashed.emit(self)


func _on_body_entered(body: Node) -> void:
	var other := body as SumoPlayer
	if other == null or not alive or not other.alive:
		return
	# Ein Zusammenstoß soll nur einmal zählen, nicht in jedem Physik-Schritt.
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	var key := other.get_instance_id()
	if now - float(_last_push_time.get(key, -1.0)) < 0.25:
		return
	_last_push_time[key] = now

	var dir := other.global_position - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	# Tempo vor dem Aufprall: Danach hat die Physik es schon abgebremst.
	var closing_speed := maxf(_velocity_before_step.dot(dir), 0.0)
	var strength := push_base + closing_speed * push_speed_factor
	# Schwere (oder große) Bälle stoßen kräftiger. Die Wurzel dämpft den Effekt.
	strength *= sqrt(mass / _base_mass)
	var lift := 0.0
	var was_dash := is_dashing()
	var gain := 0.0
	if was_dash:
		_dash_time_left = 0.0
		if other.is_bracing() and other._brace_elapsed <= counter_window:
			other._counter(self, -dir)
			return
		strength += dash_push_bonus
		lift = 2.0
		gain = fatigue_per_dash
	if other.is_bracing():
		strength *= brace_push_factor
		lift = 0.0
		gain = 0.0
		# Den Stoß aus dem Zusammenprall selbst (Physik) fängt das Stemmen auch ab.
		var v := other.linear_velocity
		other.linear_velocity = Vector3(v.x * brace_push_factor, v.y, v.z * brace_push_factor)
		if was_dash:
			# Abgeprallt: Der Angreifer federt ein Stück zurück.
			receive_push(-dir * 3.0)
			technique.emit(other, &"block", self)
	other.receive_push(dir * strength + Vector3.UP * lift, gain)
	# Nur melden, wenn wir aktiv zugestoßen haben, nicht bei bloßem Anlehnen.
	if was_dash or closing_speed > 1.5:
		bumped.emit(self, other, strength, was_dash)


func _eliminate() -> void:
	alive = false
	input_enabled = false
	set_deferred("freeze", true)
	_collision.set_deferred("disabled", true)
	hide()
	eliminated.emit(self)


func _is_grounded() -> bool:
	var from := global_position
	var to := from + Vector3.DOWN * (_radius + 0.15)
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Blickrichtung: Eingabe, sonst wohin die Figur schaut.
func _facing() -> Vector3:
	if _move_dir.length_squared() > 0.04:
		return _move_dir.normalized()
	if _figure:
		return _figure.get_forward()
	return _camera_forward()


func _camera_forward() -> Vector3:
	if camera == null:
		return Vector3.FORWARD
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return Vector3.FORWARD
	return forward.normalized()


func _camera_relative(input: Vector2) -> Vector3:
	var forward := _camera_forward()
	var right := forward.cross(Vector3.UP)
	return right * input.x + forward * input.y


## Leuchtspur hinter dem Ringer während des Dashs.
func _create_dash_trail(trail_color: Color) -> void:
	_dash_trail = CPUParticles3D.new()
	_dash_trail.amount = 48
	_dash_trail.lifetime = 0.4
	_dash_trail.local_coords = false # Partikel bleiben in der Welt liegen
	_dash_trail.emitting = false
	_dash_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dash_trail.emission_sphere_radius = _radius * 0.6
	_dash_trail.gravity = Vector3.ZERO
	_dash_trail.initial_velocity_max = 0.5
	_dash_trail.scale_amount_min = 0.3
	_dash_trail.scale_amount_max = 0.6
	_dash_trail.scale_amount_curve = Effects.shrink_curve()
	_dash_trail.mesh = Effects.particle_mesh(trail_color, true, 0.6)
	add_child(_dash_trail)


func _update_figure() -> void:
	if _figure == null:
		return
	# Füße unten an der Kugel, Größe folgt Riesenwuchs.
	_figure.global_position = get_global_transform_interpolated().origin + Vector3.DOWN * _radius
	_figure.scale = Vector3.ONE * size_factor
	_figure.velocity = linear_velocity
	_figure.grounded = _grounded or freeze
	_figure.dashing = is_dashing()
	_figure.facing_hint = _move_dir if input_enabled else Vector3.ZERO
	_figure.set_glow(1.2 if is_dashing() or _throw_flash > 0.0 else 0.0)
	if _stun_left > 0.0:
		_figure.stance = SumoFigure.Stance.STUN
	elif _bracing:
		_figure.stance = SumoFigure.Stance.BRACE
	elif _windup_left > 0.0:
		_figure.stance = SumoFigure.Stance.GRAB
	elif _throw_flash > 0.0:
		_figure.stance = SumoFigure.Stance.THROW
	else:
		_figure.stance = SumoFigure.Stance.NONE
	if _celebrating:
		_figure.pose = SumoFigure.Pose.CHEER
	elif freeze:
		_figure.pose = SumoFigure.Pose.SHIKO
	else:
		_figure.pose = SumoFigure.Pose.PLAY


func _update_tag() -> void:
	var text := _tag_name
	if fatigue > 0.001:
		text += "  +%d%%" % roundi(fatigue * 100.0)
	if _tag.text != text:
		_tag.text = text
	_tag.global_position = get_global_transform_interpolated().origin + Vector3.UP * (_radius + 0.9)
