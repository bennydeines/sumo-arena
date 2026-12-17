class_name Arena
extends Node3D
## Eine schwebende Sumo-Plattform. Schrumpft im Laufe einer Runde.
##
## Jede Arena ist eine eigene Szene mit diesem Skript (arena.tscn = Dohyō,
## arena_ice.tscn = Eisscholle). Die Szene braucht die Nodes Platform/Collision,
## Platform/Base, Platform/Surface, Platform/Rock und Water. Bodenverhalten,
## Schnee und Wind werden über die Exporte unten eingestellt.
##
## Hindernisse (scripts/obstacles/) sind einfach Kinder der Arena-Szene. Hat ein
## Kind reset_round(), update_round(round_time) oder ein Signal hit, wird es
## automatisch zu Rundenbeginn zurückgesetzt, jedes Bild aktualisiert bzw. gemeldet.
## Feste Hindernisse (ArenaProp) kippen ins Wasser, wenn die Plattform unter ihnen wegschrumpft.

signal wind_warning(direction: Vector3)
signal wind_started(direction: Vector3)
signal wind_ended
## Ein Hindernis hat einen Ringer getroffen (für Kamerawackeln und Funken).
signal obstacle_hit(player: SumoPlayer, at: Vector3, strength: float)

enum WindPhase { CALM, WARNING, BLOWING }

@export var display_name := "Dohyō"

@export_group("Größe")
@export var start_radius := 12.0
@export var min_radius := 4.0
## Sekunden nach Rundenstart, bis die Plattform zu schrumpfen beginnt.
@export var shrink_delay := 20.0
## Sekunden, bis min_radius erreicht ist.
@export var shrink_duration := 40.0
## Breite des farbigen Rands.
@export var edge_width := 0.6
## Höhe, in der die Spieler über der Plattform starten.
@export var spawn_height := 1.2
## Schattenreichweite bei Schattenqualität "Schnell" (Meter ab Kamera).
@export var fast_shadow_distance := 40.0

@export_group("Boden")
## Faktor auf die Bodenbremse der Spieler. Klein = rutschig (Eis).
@export var ground_drag_factor := 1.0
## Faktor auf die Beschleunigung der Spieler. Auf Eis greifen die Bälle schlechter.
@export var move_accel_factor := 1.0

@export_group("Wetter")
@export var snow_enabled := false
@export var wind_enabled := false
## Beschleunigung durch den Wind auf einen normal schweren Ball (m/s²).
@export var wind_strength := 11.0
## Sekunden nach Rundenstart bis zur ersten Böe.
@export var wind_first_delay := 10.0
@export var wind_interval_min := 10.0
@export var wind_interval_max := 16.0
## So lange wird eine Böe vorher angekündigt.
@export var wind_warning_time := 1.8
@export var wind_duration := 3.0

var radius := 0.0
## Aktuelle Windbeschleunigung (Null bei Windstille).
var wind := Vector3.ZERO
var wind_phase := WindPhase.CALM
## Höhe der Wasseroberfläche unter der Arena (für den Platsch-Effekt).
var water_height: float:
	get:
		return $Water.global_position.y

var _wind_direction := Vector3.FORWARD
var _wind_phase_time := 0.0
var _next_wind_time := 0.0
var _wind_arrow: MeshInstance3D
var _wind_arrow_material: StandardMaterial3D
var _snow: CPUParticles3D
var _rng := RandomNumberGenerator.new()
var _obstacles: Array[Node] = []

@onready var _shape: CylinderShape3D = $Platform/Collision.shape
@onready var _base: CylinderMesh = $Platform/Base.mesh
@onready var _surface: CylinderMesh = $Platform/Surface.mesh
@onready var _rock: CylinderMesh = $Platform/Rock.mesh


func _ready() -> void:
	_rng.randomize()
	for child in find_children("*", "", true, false):
		if child.has_method("reset_round") or child.has_method("update_round"):
			_obstacles.append(child)
		if child.has_signal("hit"):
			child.connect("hit", obstacle_hit.emit)
	GameSettings.settings_changed.connect(_apply_graphics_settings)
	_apply_graphics_settings()
	if snow_enabled:
		_create_snow()
	if wind_enabled:
		_create_wind_arrow()
	reset()


func reset() -> void:
	set_radius(start_radius)
	_set_wind_phase(WindPhase.CALM)
	_next_wind_time = wind_first_delay
	for obstacle in _obstacles:
		if obstacle.has_method("reset_round"):
			obstacle.reset_round()


## Hindernisse bewegen (z. B. die Bambusmühle). Jedes Bild während der Runde.
func update_obstacles(round_time: float) -> void:
	for obstacle in _obstacles:
		if obstacle.has_method("update_round"):
			obstacle.update_round(round_time)


func update_shrink(round_time: float) -> void:
	var t := clampf((round_time - shrink_delay) / shrink_duration, 0.0, 1.0)
	set_radius(lerpf(start_radius, min_radius, t))
	# Hindernisse, unter denen der Boden wegschrumpft, kippen ins Wasser.
	for obstacle in _obstacles:
		if obstacle.has_method("check_edge"):
			obstacle.check_edge(radius)


## Wind-Ablauf: Windstille -> Ankündigung -> Böe -> Windstille. Jedes Bild während der Runde.
func update_weather(round_time: float, delta: float) -> void:
	if not wind_enabled:
		return
	_wind_phase_time += delta
	match wind_phase:
		WindPhase.CALM:
			if round_time >= _next_wind_time:
				var angle := _rng.randf() * TAU
				_wind_direction = Vector3(cos(angle), 0.0, sin(angle))
				_set_wind_phase(WindPhase.WARNING)
				wind_warning.emit(_wind_direction)
		WindPhase.WARNING:
			# Pfeil pulsiert, damit man die Richtung sicher bemerkt.
			_wind_arrow_material.albedo_color.a = 0.35 + 0.35 * absf(sin(_wind_phase_time * 8.0))
			if _wind_phase_time >= wind_warning_time:
				_set_wind_phase(WindPhase.BLOWING)
				wind_started.emit(_wind_direction)
		WindPhase.BLOWING:
			# Weich an- und abschwellen (Sinusbogen) statt hart ein/aus.
			var t := _wind_phase_time / wind_duration
			var envelope := sin(PI * clampf(t, 0.0, 1.0))
			wind = _wind_direction * wind_strength * envelope
			_wind_arrow_material.albedo_color.a = 0.5 * envelope
			if t >= 1.0:
				_next_wind_time = round_time + _rng.randf_range(wind_interval_min, wind_interval_max)
				_set_wind_phase(WindPhase.CALM)
				wind_ended.emit()
	if _snow:
		# Schnee fällt langsam und wird vom Wind mitgerissen.
		_snow.gravity = Vector3.DOWN * 1.5 + wind * 0.8


## Hinweistext für die Spieler, leer wenn nichts los ist.
func weather_hint() -> String:
	match wind_phase:
		WindPhase.WARNING:
			return "Ein Sturm zieht auf!"
		WindPhase.BLOWING:
			return "Windböe!"
	return ""


func set_radius(value: float) -> void:
	if is_equal_approx(value, radius):
		return
	radius = value
	_shape.radius = value
	_base.top_radius = value
	_base.bottom_radius = value
	var inner := maxf(value - edge_width, 0.5)
	_surface.top_radius = inner
	_surface.bottom_radius = inner
	_rock.top_radius = value
	_rock.bottom_radius = value * 0.35


## Startpunkte gleichmäßig im Kreis verteilt.
func get_spawn_points(count: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var spawn_radius := radius * 0.55
	for i in count:
		var angle := TAU * i / count
		points.append(Vector3(cos(angle), 0.0, sin(angle)) * spawn_radius + Vector3.UP * spawn_height)
	return points


## Schatten aus den Optionen übernehmen.
## "Schnell": eine einzige Schattenstufe, die nur die Arena abdeckt. Sieht fast
## gleich aus, die Schattenkarte muss aber pro Bild und Splitscreen-Hälfte nur
## einmal statt viermal gezeichnet werden.
func _apply_graphics_settings() -> void:
	for child in get_children():
		var light := child as DirectionalLight3D
		if light == null:
			continue
		if not light.has_meta("fine_distance"):
			light.set_meta("fine_distance", light.directional_shadow_max_distance)
			light.set_meta("fine_mode", light.directional_shadow_mode)
		light.shadow_enabled = GameSettings.shadow_quality != GameSettings.SHADOW_OFF
		if GameSettings.shadow_quality == GameSettings.SHADOW_FAST:
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			light.directional_shadow_max_distance = fast_shadow_distance
		else:
			light.directional_shadow_mode = light.get_meta("fine_mode")
			light.directional_shadow_max_distance = light.get_meta("fine_distance")


func _set_wind_phase(phase: WindPhase) -> void:
	wind_phase = phase
	_wind_phase_time = 0.0
	if phase == WindPhase.CALM:
		wind = Vector3.ZERO
	if _wind_arrow:
		_wind_arrow.visible = phase != WindPhase.CALM
		if phase == WindPhase.WARNING:
			# Prisma flach hinlegen (Spitze zeigt nach -Z), dann in Windrichtung drehen.
			var flat := Basis(Vector3.RIGHT, -PI / 2.0)
			_wind_arrow.basis = Basis.looking_at(_wind_direction) * flat


## Großer, halb durchsichtiger Pfeil auf der Plattform: zeigt die kommende Windrichtung.
func _create_wind_arrow() -> void:
	_wind_arrow_material = StandardMaterial3D.new()
	_wind_arrow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wind_arrow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wind_arrow_material.albedo_color = Color(1, 1, 1, 0.5)
	var prism := PrismMesh.new()
	prism.size = Vector3(4.0, 5.0, 0.05)
	prism.material = _wind_arrow_material
	_wind_arrow = MeshInstance3D.new()
	_wind_arrow.mesh = prism
	_wind_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wind_arrow.position = Vector3.UP * 0.08
	_wind_arrow.visible = false
	add_child(_wind_arrow)


## Schneefall über der ganzen Arena.
func _create_snow() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1, 1, 1)
	var flake := SphereMesh.new()
	flake.radius = 0.06
	flake.height = 0.12
	flake.radial_segments = 4
	flake.rings = 2
	flake.material = material
	_snow = CPUParticles3D.new()
	_snow.mesh = flake
	_snow.amount = 500
	_snow.lifetime = 12.0
	_snow.preprocess = 12.0 # schon beim Start überall Schnee
	_snow.local_coords = false
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(40, 1, 40)
	_snow.direction = Vector3.DOWN
	_snow.spread = 20.0
	_snow.initial_velocity_min = 0.5
	_snow.initial_velocity_max = 1.5
	_snow.gravity = Vector3.DOWN * 1.5
	_snow.position = Vector3.UP * 18.0
	add_child(_snow)
