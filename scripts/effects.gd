class_name Effects
extends RefCounted
## Partikel-Effekte zum Abfeuern: Treffer, Staub, Ring-out, Wasserplatscher, Konfetti.
##
## CPUParticles3D statt GPUParticles3D: laufen mit jedem Renderer gleich
## (auch Kompatibilität/Web) und brauchen für so kleine Effekte kaum Leistung.

const SAND := Color(0.85, 0.72, 0.5)
const WATER := Color(0.75, 0.9, 1.0)

## Leistung: Netze und Kurve werden einmal gebaut und wiederverwendet, statt bei
## jedem Treffer neu (das sparte Arbeit und neue Grafikpuffer bei jedem Effekt).
static var _mesh_cache := {}
static var _shrink_curve: Curve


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


## Glitzern beim Erscheinen und Einsammeln eines Power-ups.
static func sparkle(parent: Node, position: Vector3, color: Color) -> void:
	burst(parent, position, color, 20, 4.0, 0.15, 0.6, true, Vector3(0, -3, 0))


## Sich ausbreitender Ring für die Schockwelle.
static func shockwave_ring(parent: Node, position: Vector3, color: Color, radius: float) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.85)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 6
	torus.material = material
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = position + Vector3.DOWN * 0.5
	ring.scale = Vector3.ONE * 0.5
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(radius, 1.5, radius), 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.45)
	tween.chain().tween_callback(ring.queue_free)
	burst(parent, position, color, 30, 12.0, 0.2, 0.5, true, Vector3.ZERO, 90.0)


## Bunter Konfettiregen für den Turniersieger.
static func confetti(parent: Node, position: Vector3) -> void:
	for color in [Color(0.95, 0.3, 0.3), Color(0.3, 0.6, 1.0), Color(0.4, 0.9, 0.4),
			Color(1.0, 0.85, 0.2), Color(1.0, 1.0, 1.0)]:
		burst(parent, position, color, 25, 12.0, 0.18, 2.2, true, Vector3(0, -6, 0), 35.0)


## Allgemeiner einmaliger Partikelausstoß, der sich danach selbst entfernt.
## Schriftzug, der über einem Ringer aufploppt und nach oben wegschwebt
## (z. B. "Wurf!", "Konter!"). Gleiche Einstellungen wie das Namensschild,
## damit kein neuer Shader übersetzt werden muss.
static func popup_text(parent: Node, position: Vector3, text: String, color: Color, big := false) -> void:
	var label := Label3D.new()
	label.text = text
	label.pixel_size = 0.01
	label.font_size = 96 if big else 72
	label.outline_size = 22
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(label)
	label.global_position = position
	label.scale = Vector3.ONE * 0.4
	var tween := label.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector3.ONE, 0.2)
	tween.parallel().tween_property(label, "global_position", position + Vector3.UP * 1.4, 0.9) \
		.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(label, "modulate:a", 0.0, 0.25)
	tween.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.25)
	tween.tween_callback(label.queue_free)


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
	var key := "%s|%s|%s" % [color, glow, glow_energy]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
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
	_mesh_cache[key] = mesh
	return mesh


## Partikel schrumpfen über ihre Lebenszeit auf 0.
static func shrink_curve() -> Curve:
	if _shrink_curve:
		return _shrink_curve
	var curve := Curve.new()
	_shrink_curve = curve
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.7, 0.8))
	curve.add_point(Vector2(1.0, 0.0))
	return curve
