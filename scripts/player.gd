class_name SumoPlayer
extends RigidBody3D
## Ein Sumo-Ringer: läuft, springt, dasht und schubst Gegner von der Plattform.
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

@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _tag: Label3D = $NameTag
@onready var _radius: float = (_collision.shape as SphereShape3D).radius


func _ready() -> void:
	_base_mass = mass
	_base_radius = _radius
	# Die Kugelform ist in der Szene geteilt; jeder Spieler braucht eine eigene,
	# sonst würden bei Riesenwuchs alle Bälle gleichzeitig wachsen.
	_collision.shape = _collision.shape.duplicate()
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	# Das Namensschild soll nicht mitrollen.
	_tag.top_level = true
	_tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func setup(index: int, player_color: Color) -> void:
	player_index = index
	color = player_color
	if _figure:
		_figure.queue_free()
	_figure = SumoFigure.new(player_color)
	# Die Figur rollt nicht mit der Kugel mit; ihre Position setzt _update_figure().
	_figure.top_level = true
	_figure.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_figure)
	_tag.text = "P%d" % (index + 1)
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
	_move_dir = Vector3.ZERO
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


## Siegerjubel bis zur nächsten Runde.
func celebrate() -> void:
	_celebrating = true


func is_dashing() -> bool:
	return _dash_time_left > 0.0


## 0 = Dash gerade benutzt, 1 = Dash bereit.
func get_dash_charge() -> float:
	return 1.0 - clampf(_dash_cooldown_left / _dash_cooldown_total, 0.0, 1.0)


## Wird vom anderen Spieler aufgerufen, wenn er uns rammt.
## velocity_change gilt für einen normal schweren Ball; schwere Bälle fliegen weniger weit.
func receive_push(velocity_change: Vector3) -> void:
	apply_central_impulse(velocity_change * _base_mass)
	if _figure:
		_figure.wobble(velocity_change * _base_mass / mass)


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

	if global_position.y < fall_limit:
		_eliminate()
		return
	if freeze:
		return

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
	if grounded and not is_dashing():
		var horizontal := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		apply_central_force(-horizontal * ground_drag * ground_drag_factor * mass)

	if not input_enabled or controls == null:
		return

	var move_dir := _camera_relative(controls.get_move())
	_move_dir = move_dir
	var accel := move_accel * move_accel_factor * (1.0 if grounded else air_control)
	if power_kind == PowerUp.Kind.TURBO:
		accel *= turbo_accel_factor
	apply_central_force(move_dir * accel * mass)

	var jump_held := controls.is_jump_held()
	if jump_held and not _jump_was_held and grounded:
		linear_velocity.y = jump_velocity
		jumped.emit(self)
	_jump_was_held = jump_held

	var dash_held := controls.is_dash_held()
	if dash_held and not _dash_was_held and _dash_cooldown_left <= 0.0:
		_dash(move_dir)
	_dash_was_held = dash_held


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
	linear_velocity = dir * (forward_speed + dash_speed) + Vector3.UP * velocity.y
	_dash_time_left = dash_duration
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
	var now := Time.get_ticks_msec() / 1000.0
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
	if was_dash:
		strength += dash_push_bonus
		lift = 2.0
		_dash_time_left = 0.0
	other.receive_push(dir * strength + Vector3.UP * lift)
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
	_figure.set_glow(1.2 if is_dashing() else 0.0)
	if _celebrating:
		_figure.pose = SumoFigure.Pose.CHEER
	elif freeze:
		_figure.pose = SumoFigure.Pose.SHIKO
	else:
		_figure.pose = SumoFigure.Pose.PLAY


func _update_tag() -> void:
	_tag.global_position = get_global_transform_interpolated().origin + Vector3.UP * (_radius + 0.9)
