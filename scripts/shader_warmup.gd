class_name ShaderWarmup
extends Node3D
## Zeichnet beim Rundenstart einmal alles, was später zum ersten Mal auftaucht
## (Leuchtpartikel, Staub, Schockwellen-Ring, Power-ups, Windpfeil), unsichtbar
## für die Spieler. Dabei übersetzt die Grafikkarte die nötigen Shader.
##
## Warum: Ohne das passiert es mitten im Spiel, beim ersten Dash oder beim ersten
## Power-up, und das Bild steht für einen Moment (im Browser bis zu einer halben
## Sekunde). So fällt die Arbeit in den Countdown, wo niemand sie merkt.
##
## Benutzung (main.gd): ShaderWarmup.start(self, arena)

## Weit unter der Arena: Keine Spielerkamera schaut je dorthin.
const PLACE := Vector3(0, -400, 0)
## So viele Bilder lang wird gezeichnet, dann räumt sich alles weg.
const FRAMES := 4

var _viewport: SubViewport
var _frames_left := FRAMES


static func start(parent: Node, arena: Node3D) -> ShaderWarmup:
	var warmup := ShaderWarmup.new()
	parent.add_child(warmup)
	warmup._build(arena)
	return warmup


func _build(arena: Node3D) -> void:
	global_position = PLACE

	# Eigene kleine Kamera in derselben Welt (gleiches Licht, gleiche Schatten).
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(96, 64)
	_viewport.world_3d = arena.get_world_3d()
	_viewport.msaa_3d = GameSettings.get_msaa()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	var camera := Camera3D.new()
	_viewport.add_child(camera)
	camera.global_position = PLACE + Vector3(0, 1.0, 6.0)
	camera.look_at(PLACE)
	camera.current = true

	# Partikel mit und ohne Leuchten (Treffer, Staub, Dash-Spur, Konfetti, Platscher).
	Effects.burst(self, PLACE, Color.WHITE, 4, 0.0, 0.5, 1.0, true, Vector3.ZERO)
	Effects.burst(self, PLACE, Effects.SAND, 4, 0.0, 0.5, 1.0, false, Vector3.ZERO)
	Effects.shockwave_ring(self, PLACE, Color.WHITE, 1.0)
	# Jede Power-up-Sorte einmal (Form, Material und Schrift ihres Namens).
	for kind in [PowerUp.Kind.HEAVY, PowerUp.Kind.GIANT, PowerUp.Kind.TURBO, PowerUp.Kind.SHOCKWAVE]:
		var power_up := PowerUp.create(kind)
		power_up.monitoring = false
		add_child(power_up)
	# Was in der Arena erst später sichtbar wird (z. B. der Windpfeil).
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.is_visible_in_tree() or mesh_instance.mesh == null:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mesh_instance.mesh
		copy.material_override = mesh_instance.material_override
		add_child(copy)


func _process(_delta: float) -> void:
	_frames_left -= 1
	if _frames_left <= 0:
		queue_free()
