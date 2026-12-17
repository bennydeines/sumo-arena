class_name Sweeper
extends Node3D
## Bambusmühle: Ein langer Balken dreht sich um einen Pfosten in der Arenamitte
## und fegt alles von der Plattform, was nicht rechtzeitig darüber springt.
## Er wird im Laufe der Runde schneller und dreht jede Runde zufällig links- oder
## rechtsherum.

signal hit(player: SumoPlayer, at: Vector3, strength: float)

## Halbe Balkenlänge (m), also Reichweite ab der Mitte.
@export var arm_length := 10.0
## Drehtempo (rad/s) am Rundenstart und nach ramp_time Sekunden.
@export var speed_start := 0.55
@export var speed_end := 1.25
@export var ramp_time := 60.0
## Schlag beim Treffer: Anteil des Balkentempos an der Trefferstelle (m/s), begrenzt.
@export var whack_factor := 0.8
@export var whack_min := 4.0
@export var whack_max := 11.0

const BEAM_HEIGHT := 0.45
const BEAM_THICKNESS := 0.4
const POST_RADIUS := 0.6

var _beam: AnimatableBody3D
var _angle := 0.0
var _speed := 0.0
var _direction := 1.0
var _running := false
var _last_hit := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var post := StaticBody3D.new()
	var post_shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = POST_RADIUS
	cylinder.height = 1.6
	post_shape.shape = cylinder
	post_shape.position.y = 0.8
	post.add_child(post_shape)
	add_child(post)

	_beam = AnimatableBody3D.new()
	_beam.sync_to_physics = true
	var beam_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(arm_length * 2.0, BEAM_THICKNESS, BEAM_THICKNESS)
	beam_shape.shape = box
	beam_shape.position.y = BEAM_HEIGHT
	_beam.add_child(beam_shape)

	var area := Area3D.new()
	var sensor := CollisionShape3D.new()
	var sensor_box := BoxShape3D.new()
	sensor_box.size = Vector3(arm_length * 2.0, BEAM_THICKNESS + 0.3, BEAM_THICKNESS + 0.5)
	sensor.shape = sensor_box
	sensor.position.y = BEAM_HEIGHT
	area.add_child(sensor)
	area.monitorable = false
	_beam.add_child(area)
	area.body_entered.connect(_on_body_entered)

	var beam_visual := MeshInstance3D.new()
	beam_visual.mesh = _beam_mesh()
	_beam.add_child(beam_visual)
	add_child(_beam)

	var post_visual := MeshInstance3D.new()
	post_visual.mesh = _post_mesh()
	add_child(post_visual)


## Neue Runde: Balken quer zu den Startplätzen, Richtung zufällig, Stillstand bis "LOS!".
func reset_round() -> void:
	var count := get_tree().get_nodes_in_group(&"sumo_players").size() if is_inside_tree() else 0
	# Startplätze liegen bei 0°, 90°, 180° ... (4 Spieler) bzw. 0°/180° oder 0°/120°/240°.
	_angle = PI / 4.0 if count == 4 else PI / 2.0
	_direction = 1.0 if _rng.randf() < 0.5 else -1.0
	_running = false
	_speed = 0.0
	_last_hit.clear()
	if _beam:
		_beam.rotation.y = _angle
		_beam.reset_physics_interpolation()


## Jedes Bild während der Runde (Arena.update_obstacles).
func update_round(round_time: float) -> void:
	_running = true
	_speed = lerpf(speed_start, speed_end, clampf(round_time / ramp_time, 0.0, 1.0))


## In wie vielen Sekunden einer der beiden Balkenarme an dieser Stelle vorbeifegt
## (INF, wenn er dort nie hinkommt oder steht). Für die Computergegner.
func time_until_sweep(world_position: Vector3) -> float:
	if not _running or _speed <= 0.01:
		return INF
	var local := world_position - global_position
	var distance := Vector2(local.x, local.z).length()
	if distance > arm_length + 0.5 or distance < POST_RADIUS:
		return INF
	# Winkel wie rotation.y des Balkens: Ein Punkt auf dem Arm hat genau _angle.
	var point_angle := atan2(-local.z, local.x)
	return wrapf((point_angle - _angle) * _direction, 0.0, PI) / _speed


func _physics_process(delta: float) -> void:
	if not _running:
		return
	_angle = wrapf(_angle + _speed * _direction * delta, 0.0, TAU)
	_beam.rotation.y = _angle


func _on_body_entered(body: Node) -> void:
	var player := body as SumoPlayer
	if player == null or not player.alive or not _running:
		return
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	if now - float(_last_hit.get(player.get_instance_id(), -1.0)) < 1.0:
		return
	_last_hit[player.get_instance_id()] = now
	var offset := player.global_position - global_position
	offset.y = 0.0
	# Tempo des Balkens an der Trefferstelle: senkrecht zum Arm, in Drehrichtung.
	var tangent := Vector3.UP.cross(offset) * _direction
	if tangent.length_squared() < 0.0001:
		return
	var strength := clampf(_speed * offset.length() * whack_factor, whack_min, whack_max)
	player.receive_push(tangent.normalized() * strength + Vector3.UP * 3.0)
	Sfx.play(&"whack", 0.0, 1.0, 0.1)
	hit.emit(player, player.global_position, strength)


func _beam_mesh() -> ArrayMesh:
	var bamboo := Color(0.72, 0.68, 0.3)
	var node_ring := Color(0.5, 0.48, 0.2)
	var parts := []
	var pole := CylinderMesh.new()
	pole.top_radius = BEAM_THICKNESS / 2.0
	pole.bottom_radius = BEAM_THICKNESS / 2.0
	pole.height = arm_length * 2.0
	pole.radial_segments = 12
	pole.rings = 1
	var along_x := Basis(Vector3.FORWARD, PI / 2.0)
	parts.append([bamboo, pole, Transform3D(along_x, Vector3(0, BEAM_HEIGHT, 0))])
	# Knoten im Bambus alle 1,25 m.
	var ring := CylinderMesh.new()
	ring.top_radius = BEAM_THICKNESS / 2.0 + 0.03
	ring.bottom_radius = ring.top_radius
	ring.height = 0.08
	ring.radial_segments = 12
	ring.rings = 1
	var x := -arm_length + 0.6
	while x < arm_length:
		parts.append([node_ring, ring, Transform3D(along_x, Vector3(x, BEAM_HEIGHT, 0))])
		x += 1.25
	return MeshMerge.build_colored(parts, 0.55)


func _post_mesh() -> ArrayMesh:
	var wood := Color(0.42, 0.27, 0.16)
	var rope := Color(0.9, 0.85, 0.7)
	var red := Color(0.75, 0.15, 0.1)
	var post := CylinderMesh.new()
	post.top_radius = POST_RADIUS * 0.85
	post.bottom_radius = POST_RADIUS
	post.height = 1.6
	post.radial_segments = 16
	post.rings = 1
	var band := CylinderMesh.new()
	band.top_radius = POST_RADIUS * 0.93
	band.bottom_radius = POST_RADIUS * 0.93
	band.height = 0.12
	band.radial_segments = 16
	band.rings = 1
	var cap := SphereMesh.new()
	cap.radius = POST_RADIUS * 0.85
	cap.height = POST_RADIUS * 0.9
	cap.is_hemisphere = true
	cap.radial_segments = 16
	cap.rings = 4
	return MeshMerge.build_colored([
		[wood, post, Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0))],
		[rope, band, Transform3D(Basis.IDENTITY, Vector3(0, 1.05, 0))],
		[red, cap, Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))],
	], 0.75)
