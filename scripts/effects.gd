class_name Effects
extends RefCounted
## Partikel-Effekte zum Abfeuern: Treffer, Staub, Ring-out, Wasserplatscher, Konfetti.
##
## CPUParticles3D statt GPUParticles3D: laufen mit jedem Renderer gleich
## (auch Kompatibilität/Web) und brauchen für so kleine Effekte kaum Leistung.

const SAND := Color(0.85, 0.72, 0.5)
const WATER := Color(0.75, 0.9, 1.0)


## Funken und Brocken bei einem Zusammenstoß. strong = Dash-Treffer.
static func impact(parent: Node, position: Vector3, color: Color, strong: bool) -> void:
	if strong:
		burst(parent, position, Color(1.0, 0.95, 0.7), 28, 9.0, 0.16, 0.35, true)
		burst(parent, position, color, 14, 6.0, 0.3, 0.6)
	else:
		burst(parent, position, SAND, 8, 2.5, 0.25, 0.5)


## Staubwolke am Boden (Sprung, Dash-Start).
static func dust(parent: Node, position: Vector3) -> void:
	burst(parent, position, SAND, 10, 2.0, 0.35, 0.6, false, Vector3(0, -2, 0), 80.0)


## Große Farbexplosion, wenn ein Spieler ausscheidet.
static func ring_out(parent: Node, position: Vector3, color: Color) -> void:
	burst(parent, position, color, 40, 10.0, 0.45, 1.0, true)
	burst(parent, position, Color.WHITE, 20, 6.0, 0.2, 0.7, true)


## Fontäne an der Wasseroberfläche.
static func splash(parent: Node, position: Vector3) -> void:
	burst(parent, position, WATER, 45, 16.0, 0.5, 1.4, false, Vector3(0, -22, 0), 18.0)
	burst(parent, position, WATER, 30, 7.0, 0.4, 0.9, false, Vector3(0, -14, 0), 75.0)


## Bunter Konfettiregen für den Turniersieger.
static func confetti(parent: Node, position: Vector3) -> void:
	for color in [Color(0.95, 0.3, 0.3), Color(0.3, 0.6, 1.0), Color(0.4, 0.9, 0.4),
			Color(1.0, 0.85, 0.2), Color(1.0, 1.0, 1.0)]:
		burst(parent, position, color, 25, 12.0, 0.18, 2.2, true, Vector3(0, -6, 0), 35.0)


## Allgemeiner einmaliger Partikelausstoß, der sich danach selbst entfernt.
static func burst(parent: Node, position: Vector3, color: Color, amount: int, speed: float,
		size: float, lifetime: float, glow := false, gravity := Vector3(0, -12, 0),
		spread := 180.0) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = amount
	particles.lifetime = lifetime
	particles.direction = Vector3.UP
	particles.spread = spread
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed
	particles.gravity = gravity
	particles.damping_min = 1.0
	particles.damping_max = 3.0
	particles.scale_amount_min = size * 0.5
	particles.scale_amount_max = size
	particles.scale_amount_curve = shrink_curve()
	particles.mesh = particle_mesh(color, glow)
	parent.add_child(particles)
	particles.global_position = position
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles


## Kleine Kugeln als Partikel. glow = leuchtend (mit Glow im Environment).
static func particle_mesh(color: Color, glow: bool, glow_energy := 2.0) -> Mesh:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if glow:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow_energy
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = material
	return mesh


## Partikel schrumpfen über ihre Lebenszeit auf 0.
static func shrink_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.7, 0.8))
	curve.add_point(Vector2(1.0, 0.0))
	return curve
