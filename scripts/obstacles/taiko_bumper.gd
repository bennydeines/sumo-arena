class_name TaikoBumper
extends ArenaProp
## Taiko-Trommel als Prallpolster: Wer dagegen rollt (oder geschubst wird),
## wird mit einem lauten "Boing" zurückgeschleudert. Je schneller man kommt,
## desto weiter fliegt man. Steht im Tempelgarten nahe am Rand: Wer einen Gegner
## geschickt dagegen stößt, schießt ihn über die Kante.

signal hit(player: SumoPlayer, at: Vector3, strength: float)

const RADIUS := 0.75
const HEIGHT := 1.0
## Grundstoß (m/s) plus Anteil des Aufpralltempos.
@export var bounce_push := 9.0
@export var speed_factor := 0.6
@export var lift := 2.5

static var _mesh: ArrayMesh

var _visual: MeshInstance3D
var _last_hit := {}
var _squash := 0.0
var _squash_velocity := 0.0


func _ready() -> void:
	super()
	footprint = RADIUS
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = RADIUS
	cylinder.height = HEIGHT
	shape.shape = cylinder
	shape.position.y = HEIGHT / 2.0
	add_child(shape)

	# Etwas größerer Fühler: Der Stoß kommt, bevor die Kugel an der Trommel klebt.
	var area := Area3D.new()
	var sensor := CollisionShape3D.new()
	var sensor_shape := CylinderShape3D.new()
	sensor_shape.radius = RADIUS + 0.3
	sensor_shape.height = HEIGHT + 0.6
	sensor.shape = sensor_shape
	sensor.position.y = HEIGHT / 2.0
	area.add_child(sensor)
	area.monitorable = false
	add_child(area)
	area.body_entered.connect(_on_body_entered)

	_visual = MeshInstance3D.new()
	_visual.mesh = _shared_mesh()
	add_child(_visual)


func reset_round() -> void:
	super()
	_last_hit.clear()


func _process(delta: float) -> void:
	# Feder: Die Trommel federt nach einem Treffer nach.
	_squash_velocity += (-_squash * 260.0 - _squash_velocity * 10.0) * delta
	_squash += _squash_velocity * delta
	var s := clampf(_squash, -0.3, 0.3)
	_visual.scale = Vector3(1.0 + s * 0.6, 1.0 - s, 1.0 + s * 0.6)


func _on_body_entered(body: Node) -> void:
	var player := body as SumoPlayer
	if player == null or not player.alive or not visible:
		return
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	if now - float(_last_hit.get(player.get_instance_id(), -1.0)) < 0.3:
		return
	_last_hit[player.get_instance_id()] = now
	var outward := player.global_position - global_position
	outward.y = 0.0
	outward = outward.normalized() if outward.length_squared() > 0.0001 else Vector3.FORWARD
	# Tempo auf die Trommel zu wird umgedreht statt nur gebremst.
	var incoming := maxf(-player.linear_velocity.dot(outward), 0.0)
	player.linear_velocity += outward * incoming
	var strength := bounce_push + incoming * speed_factor
	player.receive_push(outward * strength + Vector3.UP * lift)
	_squash_velocity += 3.0 + incoming * 0.3
	Sfx.play(&"boing", -1.0, 1.0, 0.12)
	hit.emit(player, global_position + outward * RADIUS + Vector3.UP * 0.6, strength)


static func _shared_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var wood := Color(0.55, 0.16, 0.1)
	var skin := Color(0.93, 0.86, 0.7)
	var metal := Color(0.25, 0.2, 0.15)
	var paint := Color(0.78, 0.18, 0.12)
	var parts := [
		# Bauchiger Korpus aus zwei Kegelstümpfen.
		[wood, _cylinder(RADIUS + 0.08, RADIUS - 0.05, HEIGHT * 0.5, 24), Transform3D(Basis.IDENTITY, Vector3(0, HEIGHT * 0.25, 0))],
		[wood, _cylinder(RADIUS - 0.05, RADIUS + 0.08, HEIGHT * 0.5, 24), Transform3D(Basis.IDENTITY, Vector3(0, HEIGHT * 0.75, 0))],
		[skin, _cylinder(RADIUS, RADIUS, 0.04, 24), Transform3D(Basis.IDENTITY, Vector3(0, HEIGHT + 0.01, 0))],
		[metal, _cylinder(RADIUS + 0.03, RADIUS + 0.03, 0.06, 24), Transform3D(Basis.IDENTITY, Vector3(0, HEIGHT - 0.04, 0))],
		[metal, _cylinder(RADIUS + 0.03, RADIUS + 0.03, 0.06, 24), Transform3D(Basis.IDENTITY, Vector3(0, 0.04, 0))],
		# Einfaches Symbol auf dem Fell.
		[paint, _cylinder(0.22, 0.22, 0.01, 16), Transform3D(Basis.IDENTITY, Vector3(0, HEIGHT + 0.035, 0))],
	]
	_mesh = MeshMerge.build_colored(parts, 0.65)
	return _mesh


static func _cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh
