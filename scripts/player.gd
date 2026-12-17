class_name SumoPlayer
extends RigidBody3D
## Ein Sumo-Ball: rollt, springt, dasht und schubst Gegner von der Plattform.
##
## Alle Balancing-Werte sind @export: In der player.tscn im Inspector anpassen.

signal eliminated(player: SumoPlayer)
signal jumped(player: SumoPlayer)
signal dashed(player: SumoPlayer)
## Wir haben einen Gegner gerammt. strength = Stoß in m/s, was_dash = Dash-Treffer.
signal bumped(attacker: SumoPlayer, victim: SumoPlayer, strength: float, was_dash: bool)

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

var player_index := 0
var color := Color.WHITE
var controls: PlayerControls
## Die Kamera dieses Spielers. Bewegung ist relativ zu ihrer Blickrichtung.
var camera: Camera3D
var alive := true
var input_enabled := false

var _dash_time_left := 0.0
var _dash_cooldown_left := 0.0
# Starten mit true, damit ein schon gedrückter Knopf nicht sofort auslöst.
var _jump_was_held := true
var _dash_was_held := true
var _velocity_before_step := Vector3.ZERO
var _last_push_time := {}
var _body_material: StandardMaterial3D
var _dash_trail: CPUParticles3D

@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _body_mesh: MeshInstance3D = $Body
@onready var _tag: Label3D = $NameTag
@onready var _radius: float = (_collision.shape as SphereShape3D).radius


func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	# Das Namensschild soll nicht mitrollen.
	_tag.top_level = true
	_tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func setup(index: int, player_color: Color) -> void:
	player_index = index
	color = player_color
	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = player_color
	_body_material.roughness = 0.35
	_body_material.emission = player_color
	_body_material.emission_enabled = true
	_body_material.emission_energy_multiplier = 0.0
	_body_mesh.material_override = _body_material
	var belt_material := StandardMaterial3D.new()
	belt_material.albedo_color = player_color.darkened(0.6)
	belt_material.roughness = 0.8
	for belt: MeshInstance3D in [$Body/Belt, $Body/Strap]:
		belt.material_override = belt_material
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
	_last_push_time.clear()
	_collision.set_deferred("disabled", false)
	show()
	reset_physics_interpolation()
	_update_tag()


## Gibt Physik und Steuerung frei (nach dem Countdown).
func start() -> void:
	freeze = false
	input_enabled = true


func is_dashing() -> bool:
	return _dash_time_left > 0.0


## 0 = Dash gerade benutzt, 1 = Dash bereit.
func get_dash_charge() -> float:
	return 1.0 - clampf(_dash_cooldown_left / dash_cooldown, 0.0, 1.0)


## Wird vom anderen Spieler aufgerufen, wenn er uns rammt.
func receive_push(velocity_change: Vector3) -> void:
	apply_central_impulse(velocity_change * mass)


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
	_velocity_before_step = linear_velocity

	var grounded := _is_grounded()
	if grounded and not is_dashing():
		var horizontal := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		apply_central_force(-horizontal * ground_drag * mass)

	if not input_enabled or controls == null:
		return

	var move_dir := _camera_relative(controls.get_move())
	var accel := move_accel * (1.0 if grounded else air_control)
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
	if _body_material:
		_body_material.emission_energy_multiplier = 1.2 if is_dashing() else 0.0
	if _dash_trail:
		_dash_trail.emitting = is_dashing() and visible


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


## Leuchtspur hinter dem Ball während des Dashs.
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


func _update_tag() -> void:
	_tag.global_position = get_global_transform_interpolated().origin + Vector3.UP * (_radius + 0.9)
