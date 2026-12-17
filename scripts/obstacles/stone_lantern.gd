class_name StoneLantern
extends ArenaProp
## Steinlaterne (Tōrō): festes Hindernis im Tempelgarten. Man kann sich dahinter
## verstecken, Gegner dagegen drücken oder darüber springen (oben flach).
##
## Form und Kollision entstehen im Code; das Netz wird von allen Laternen geteilt.

const HEIGHT := 2.1
const RADIUS := 0.5

static var _mesh: ArrayMesh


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
	var visual := MeshInstance3D.new()
	visual.mesh = _shared_mesh()
	add_child(visual)


static func _shared_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var stone := Color(0.58, 0.56, 0.52)
	var moss := Color(0.33, 0.45, 0.22)
	var parts := [
		[stone, _cylinder(0.5, 0.55, 0.25, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0.125, 0))],
		[moss, _cylinder(0.52, 0.52, 0.06, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0.27, 0))],
		[stone, _cylinder(0.17, 0.2, 0.85, 8), Transform3D(Basis.IDENTITY, Vector3(0, 0.7, 0))],
		[stone, _cylinder(0.42, 0.32, 0.14, 6), Transform3D(Basis.IDENTITY, Vector3(0, 1.17, 0))],
		[stone, _cylinder(0.1, 0.62, 0.36, 6), Transform3D(Basis.IDENTITY, Vector3(0, 1.76, 0))],
		[moss, _cylinder(0.25, 0.6, 0.1, 6), Transform3D(Basis.IDENTITY, Vector3(0, 1.68, 0))],
		[stone, _sphere(0.13), Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0))],
	]
	# Pfeiler an den Ecken der Lichtkammer.
	for corner in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		parts.append([stone, _box(Vector3(0.09, 0.36, 0.09)),
			Transform3D(Basis.IDENTITY, Vector3(corner.x * 0.24, 1.41, corner.y * 0.24))])
	_mesh = MeshMerge.build_colored(parts, 0.95)
	# Die leuchtende Lichtkammer braucht ein eigenes Material (Leuchten).
	var glow := _material(Color(1.0, 0.78, 0.42), 0.6)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.65, 0.3)
	glow.emission_energy_multiplier = 1.6
	var light := _box(Vector3(0.44, 0.34, 0.44))
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
		MeshMerge.merge_arrays([[light, Transform3D(Basis.IDENTITY, Vector3(0, 1.41, 0))]]))
	_mesh.surface_set_material(1, glow)
	return _mesh


static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


static func _cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh
