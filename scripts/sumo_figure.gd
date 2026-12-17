class_name SumoFigure
extends Node3D
## Sichtbare Sumo-Figur, aus Grundformen gebaut und per Code animiert.
##
## Die Physik bleibt eine Kugel (siehe player.gd): Die rollt stabil und fair.
## Diese Figur sitzt nur obendrauf, steht immer aufrecht, dreht sich in
## Laufrichtung und watschelt, lehnt sich in den Dash, stampft beim Countdown
## (Shiko) und jubelt beim Sieg.
##
## Der Ursprung liegt zwischen den Füßen, die Figur schaut nach -Z.
## Maße passen zu einer Physik-Kugel mit Radius 0.5 (Höhe gut 1.3 m).

const SKIN_COLOR := Color(0.87, 0.62, 0.46)
const HAIR_COLOR := Color(0.06, 0.05, 0.06)
## Höhe der Hüfte über dem Boden.
const HIP_HEIGHT := 0.42

enum Pose { PLAY, SHIKO, CHEER }

## Welche Animation läuft. PLAY folgt den Werten unten.
var pose := Pose.SHIKO
## Bewegung in der Welt (m/s), vom Spieler jedes Bild gesetzt.
var velocity := Vector3.ZERO
var grounded := true
var dashing := false
## Gewünschte Blickrichtung (Eingabe). Null = in Laufrichtung schauen.
var facing_hint := Vector3.ZERO

var _belt_material: StandardMaterial3D
var _skin_material: StandardMaterial3D
var _pivot: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []

var _time := 0.0
var _walk_phase := 0.0
var _yaw := 0.0
var _was_grounded := true
var _last_stomp_cycle := -1
## Federn für Treffer-Wackeln (x = vor/zurück, y = seitlich) und Stauchen.
var _wobble := Vector2.ZERO
var _wobble_velocity := Vector2.ZERO
var _squash := 0.0
var _squash_velocity := 0.0
var _base_rotation := Vector3.ZERO

## Teile, die noch zu einem Netz pro Gelenk verschmolzen werden: Gelenk -> [[Material, Netz, Transform]].
var _pending_parts := {}

static var _mesh_cache := {}
static var _shared_materials := {}
## Verschmolzene Netze pro Gelenk (gleiche Form für alle Figuren, nur die Farben unterscheiden sich).
static var _merged_cache := {}


func _init(belt_color := Color(0.9, 0.3, 0.2)) -> void:
	_skin_material = _make_material(SKIN_COLOR, 0.55)
	_skin_material.emission_enabled = true
	_skin_material.emission = belt_color
	_skin_material.emission_energy_multiplier = 0.0
	_belt_material = _make_material(belt_color, 0.7)
	_belt_material.emission_enabled = true
	_belt_material.emission = belt_color
	_belt_material.emission_energy_multiplier = 0.0
	_build(belt_color)


## Sofort in eine Richtung schauen (z. B. zur Arenamitte beim Rundenstart).
func face_toward(direction: Vector3) -> void:
	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		_yaw = _yaw_of(direction)
		rotation.y = _yaw


## Schwergewicht: Figur wird zur Metallstatue.
func set_heavy(heavy: bool) -> void:
	for material in [_skin_material, _belt_material]:
		material.metallic = 0.85 if heavy else 0.0
		material.roughness = 0.2 if heavy else (0.55 if material == _skin_material else 0.7)


## Leuchten in Spielerfarbe, z. B. beim Dash.
func set_glow(amount: float) -> void:
	_belt_material.emission_energy_multiplier = amount
	_skin_material.emission_energy_multiplier = amount * 0.35


## Kurzes Taumeln nach einem Stoß. push = Stoß in Weltrichtung (m/s).
func wobble(push: Vector3) -> void:
	var local := Basis(Vector3.UP, _yaw).inverse() * push
	var kick := clampf(push.length(), 0.0, 10.0) * 0.9
	var dir := Vector2(local.z, -local.x).normalized()
	# Der Oberkörper kippt in Stoßrichtung.
	_wobble_velocity += dir * kick


func _process(delta: float) -> void:
	_time += delta
	_update_springs(delta)

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed := horizontal.length()
	_update_yaw(horizontal, speed, delta)

	if grounded and not _was_grounded and pose == Pose.PLAY:
		_squash_velocity -= 3.5 # Landung
	elif not grounded and _was_grounded and velocity.y > 2.0:
		_squash_velocity += 3.0 # Absprung
	_was_grounded = grounded

	# Zielhaltung: lean = vor (-)/zurück (+), roll = seitlich.
	var lean := 0.0
	var roll := 0.0
	var bob := 0.0
	var leg_targets := [Vector3.ZERO, Vector3.ZERO]
	var arm_targets := [Vector3(0, 0, -0.35), Vector3(0, 0, 0.35)]
	var breathing := 1.0 + sin(_time * 2.2) * 0.015

	match pose:
		Pose.SHIKO:
			var result := _shiko_pose()
			lean = result[0]
			roll = result[1]
			bob = result[2]
			leg_targets = result[3]
			arm_targets = result[4]
		Pose.CHEER:
			var hop := absf(sin(_time * 6.0))
			bob = hop * 0.08
			var wave := sin(_time * 10.0) * 0.25
			arm_targets = [Vector3(0, 0, -2.6 + wave), Vector3(0, 0, 2.6 + wave)]
			leg_targets = [Vector3(0, 0, -0.15 * hop), Vector3(0, 0, 0.15 * hop)]
		Pose.PLAY:
			if dashing:
				lean = -0.55
				arm_targets = [Vector3(1.45, 0, -0.12), Vector3(1.45, 0, 0.12)]
				leg_targets = [Vector3(-0.55, 0, 0), Vector3(0.35, 0, 0)]
			elif not grounded:
				lean = -0.1
				arm_targets = [Vector3(0.2, 0, -1.25), Vector3(0.2, 0, 1.25)]
				leg_targets = [Vector3(0.6, 0, -0.25), Vector3(0.6, 0, 0.25)]
			else:
				var amount := clampf(speed / 5.0, 0.0, 1.0)
				_walk_phase += delta * speed * 2.6
				var swing := sin(_walk_phase)
				bob = absf(swing) * 0.04 * amount
				roll = swing * 0.14 * amount
				lean = -0.2 * amount
				leg_targets = [Vector3(swing * 0.7 * amount, 0, 0), Vector3(-swing * 0.7 * amount, 0, 0)]
				arm_targets = [
					Vector3(-swing * 0.5 * amount, 0, -0.35),
					Vector3(swing * 0.5 * amount, 0, 0.35)]

	var weight := 1.0 - exp(-14.0 * delta)
	_base_rotation = _base_rotation.lerp(Vector3(lean, 0, roll), weight)
	_pivot.rotation = _base_rotation + Vector3(_wobble.x, 0, _wobble.y)
	_hips.position.y = lerpf(_hips.position.y, HIP_HEIGHT + bob, weight)
	for i in 2:
		_legs[i].rotation = _legs[i].rotation.lerp(leg_targets[i], weight)
		_arms[i].rotation = _arms[i].rotation.lerp(arm_targets[i], weight)
	var squash := clampf(_squash, -0.35, 0.35)
	_pivot.scale = Vector3(1.0 - squash * 0.5, 1.0 + squash, 1.0 - squash * 0.5)
	_torso.scale = Vector3(breathing, 1.0, breathing)


## Shiko: abwechselnd ein Bein seitlich hochreißen und aufstampfen.
## Gibt [lean, roll, bob, Beine, Arme] zurück.
func _shiko_pose() -> Array:
	const CYCLE := 1.0
	var cycle := int(floor(_time / CYCLE))
	var t := fmod(_time, CYCLE) / CYCLE
	var side := 1.0 if cycle % 2 == 0 else -1.0 # 1 = rechtes Bein hoch
	var raise := 0.0
	if t < 0.55:
		raise = sin(t / 0.55 * PI * 0.5)
	elif t < 0.68:
		raise = 1.0 - (t - 0.55) / 0.13
	if t >= 0.68 and cycle != _last_stomp_cycle:
		_last_stomp_cycle = cycle
		_squash_velocity -= 2.5 # Aufstampfen
	var legs := [Vector3(0, 0, -0.3), Vector3(0, 0, 0.3)] # breiter Stand
	var raised := 1 if side > 0.0 else 0
	legs[raised] = Vector3(0, 0, side * (0.3 + 1.05 * raise))
	var arms := [Vector3(0.55, 0, -0.25), Vector3(0.55, 0, 0.25)] # Hände auf den Knien
	return [-0.15, -side * 0.28 * raise, -0.05 + raise * 0.03, legs, arms]


func _update_yaw(horizontal: Vector3, speed: float, delta: float) -> void:
	var target := _yaw
	var rate := 10.0
	if pose == Pose.PLAY:
		if dashing and speed > 1.0:
			target = _yaw_of(horizontal)
			rate = 25.0
		elif facing_hint.length_squared() > 0.04:
			target = _yaw_of(facing_hint)
		elif speed > 1.5:
			target = _yaw_of(horizontal)
	_yaw = lerp_angle(_yaw, target, 1.0 - exp(-rate * delta))
	rotation.y = _yaw


func _update_springs(delta: float) -> void:
	# Gedämpfte Federn, in kleinen Schritten gerechnet (stabil auch bei Rucklern).
	var steps := ceili(delta / (1.0 / 120.0))
	var h := delta / maxf(steps, 1)
	for i in steps:
		_wobble_velocity += (-_wobble * 90.0 - _wobble_velocity * 9.0) * h
		_wobble += _wobble_velocity * h
		_squash_velocity += (-_squash * 160.0 - _squash_velocity * 11.0) * h
		_squash += _squash_velocity * h
	_wobble = _wobble.limit_length(0.7)


static func _yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


# --- Aufbau ----------------------------------------------------------------------

func _build(belt_color: Color) -> void:
	var hair := _shared_material("hair", HAIR_COLOR, 0.45)
	var dark := _shared_material("dark", Color(0.08, 0.04, 0.04), 0.6)
	var cheek := _shared_material("cheek", Color(0.96, 0.55, 0.5), 0.7)
	var belt_dark := _make_material(belt_color.darkened(0.35), 0.75)

	_pivot = _node(self, Vector3.ZERO)
	_hips = _node(_pivot, Vector3(0, HIP_HEIGHT, 0))

	for side in [-1.0, 1.0]:
		var leg := _node(_hips, Vector3(side * 0.17, 0.0, 0.0))
		_part(leg, _capsule(0.14, 0.5), _skin_material, Vector3(0, -0.18, 0))
		_part(leg, _sphere(0.11), _skin_material, Vector3(0, -0.39, -0.05), Vector3(1.0, 0.5, 1.5))
		_legs.append(leg)

	_torso = _node(_hips, Vector3(0, 0.22, 0))
	_part(_torso, _sphere(0.4), _skin_material, Vector3(0, 0, -0.03), Vector3(1.12, 1.0, 1.0))
	_part(_torso, _sphere(0.32), _skin_material, Vector3(0, 0.24, 0.03), Vector3(1.15, 0.9, 0.95))
	# Mawashi (Gürtel) in Spielerfarbe: daran erkennt man, wer wer ist.
	_part(_torso, _cylinder(0.425, 0.4, 0.22), _belt_material, Vector3(0, -0.18, -0.02), Vector3(1.12, 1.0, 1.0))
	_part(_torso, _sphere(0.36), _belt_material, Vector3(0, -0.27, -0.01), Vector3(1.2, 0.33, 1.05))
	_part(_torso, _box(Vector3(0.18, 0.2, 0.08)), belt_dark, Vector3(0, -0.18, -0.45))
	for i in 5:
		var x := (i - 2) * 0.055
		_part(_torso, _cylinder(0.018, 0.018, 0.2), belt_dark, Vector3(x, -0.37, -0.43))

	for side in [-1.0, 1.0]:
		var arm := _node(_torso, Vector3(side * 0.4, 0.22, 0.02))
		_part(arm, _capsule(0.11, 0.5), _skin_material, Vector3(0, -0.18, 0))
		_part(arm, _sphere(0.115), _skin_material, Vector3(0, -0.42, 0))
		arm.rotation.z = side * 0.35
		_arms.append(arm)

	_head = _node(_torso, Vector3(0, 0.52, -0.03))
	_part(_head, _sphere(0.2), _skin_material, Vector3.ZERO)
	_part(_head, _sphere(0.21), hair, Vector3(0, 0.075, 0.04), Vector3(1.0, 0.72, 1.0))
	# Chonmage: der Haarknoten oben auf dem Kopf.
	_part(_head, _capsule(0.045, 0.24), hair, Vector3(0, 0.215, -0.01), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_part(_head, _sphere(0.055), hair, Vector3(0, 0.2, 0.1))
	for side in [-1.0, 1.0]:
		_part(_head, _sphere(0.028), dark, Vector3(side * 0.075, -0.01, -0.185))
		_part(_head, _box(Vector3(0.085, 0.025, 0.025)), hair,
			Vector3(side * 0.078, 0.045, -0.18), Vector3.ONE, Vector3(0, 0, side * 0.3))
		_part(_head, _sphere(0.045), cheek, Vector3(side * 0.12, -0.075, -0.145), Vector3(1, 0.7, 0.5))
		_part(_head, _sphere(0.05), _skin_material, Vector3(side * 0.2, 0.0, 0.0), Vector3(0.5, 1, 0.8))
	_part(_head, _box(Vector3(0.07, 0.014, 0.02)), dark, Vector3(0, -0.1, -0.185))
	_merge_parts()


func _node(parent: Node3D, position_: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = position_
	parent.add_child(node)
	return node


## Merkt sich ein Teil (Form, Material, Lage im Gelenk). Gezeichnet wird es erst
## von _merge_parts(), zusammen mit allen anderen Teilen desselben Gelenks.
func _part(parent: Node3D, mesh: Mesh, material: Material, position_: Vector3,
		scale_ := Vector3.ONE, rotation_ := Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rotation_) * Basis.from_scale(scale_)
	if not _pending_parts.has(parent):
		_pending_parts[parent] = []
	_pending_parts[parent].append([material, mesh, Transform3D(basis, position_)])


## Leistung: Pro Gelenk entsteht EIN Netz mit einer Fläche pro Material, statt
## eines eigenen MeshInstance3D pro Teil. Das spart rund zwei Drittel der
## Zeichenbefehle (wichtig im Browser und im Splitscreen) und sieht gleich aus.
func _merge_parts() -> void:
	var joint_index := 0
	for joint: Node3D in _pending_parts:
		var materials: Array[Material] = []
		var groups := {} # Material -> [[Netz, Transform]]
		for part: Array in _pending_parts[joint]:
			if not groups.has(part[0]):
				groups[part[0]] = []
				materials.append(part[0])
			groups[part[0]].append([part[1], part[2]])
		if not _merged_cache.has(joint_index):
			var merged := ArrayMesh.new()
			for material in materials:
				merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _merge_arrays(groups[material]))
			_merged_cache[joint_index] = merged
		var instance := MeshInstance3D.new()
		instance.mesh = _merged_cache[joint_index]
		for i in materials.size():
			instance.set_surface_override_material(i, materials[i])
		joint.add_child(instance)
		joint_index += 1
	_pending_parts.clear()


## Hängt mehrere Netze (je mit eigener Lage) zu einem zusammen.
## Normalen werden wie im Shader mit der inversen transponierten Matrix gedreht,
## damit das Licht genau wie bei Einzelteilen fällt.
static func _merge_arrays(parts: Array) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for part: Array in parts:
		var arrays := (part[0] as Mesh).surface_get_arrays(0)
		var xform: Transform3D = part[1]
		var normal_basis := xform.basis.inverse().transposed()
		var base := vertices.size()
		for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			vertices.append(xform * vertex)
		for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((normal_basis * normal).normalized())
		var part_tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for i in range(0, part_tangents.size(), 4):
			var tangent := (xform.basis * Vector3(part_tangents[i], part_tangents[i + 1], part_tangents[i + 2])).normalized()
			tangents.append_array([tangent.x, tangent.y, tangent.z, part_tangents[i + 3]])
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(base + index)
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_TANGENT] = tangents
	result[Mesh.ARRAY_TEX_UV] = uvs
	result[Mesh.ARRAY_INDEX] = indices
	return result


static func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


static func _shared_material(key: String, color: Color, roughness: float) -> StandardMaterial3D:
	if not _shared_materials.has(key):
		_shared_materials[key] = _make_material(color, roughness)
	return _shared_materials[key]


# Netze werden zwischen allen Figuren geteilt.
static func _sphere(radius: float) -> Mesh:
	var key := "s%f" % radius
	if not _mesh_cache.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 24
		mesh.rings = 12
		_mesh_cache[key] = mesh
	return _mesh_cache[key]


static func _capsule(radius: float, height: float) -> Mesh:
	var key := "c%f_%f" % [radius, height]
	if not _mesh_cache.has(key):
		var mesh := CapsuleMesh.new()
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = 16
		mesh.rings = 6
		_mesh_cache[key] = mesh
	return _mesh_cache[key]


static func _cylinder(top: float, bottom: float, height: float) -> Mesh:
	var key := "y%f_%f_%f" % [top, bottom, height]
	if not _mesh_cache.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 24
		mesh.rings = 1
		_mesh_cache[key] = mesh
	return _mesh_cache[key]


static func _box(size: Vector3) -> Mesh:
	var key := "b%s" % size
	if not _mesh_cache.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_mesh_cache[key] = mesh
	return _mesh_cache[key]
