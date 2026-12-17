class_name Arena
extends Node3D
## Die schwebende Sumo-Plattform (Dohyō). Schrumpft im Laufe einer Runde.

@export var start_radius := 12.0
@export var min_radius := 4.0
## Sekunden nach Rundenstart, bis die Plattform zu schrumpfen beginnt.
@export var shrink_delay := 20.0
## Sekunden, bis min_radius erreicht ist.
@export var shrink_duration := 40.0
## Breite des roten Rands.
@export var edge_width := 0.6
## Höhe, in der die Spieler über der Plattform starten.
@export var spawn_height := 1.2

var radius := 0.0
## Höhe der Wasseroberfläche unter der Arena (für den Platsch-Effekt).
var water_height: float:
	get:
		return $Water.global_position.y

@onready var _shape: CylinderShape3D = $Platform/Collision.shape
@onready var _base: CylinderMesh = $Platform/Base.mesh
@onready var _surface: CylinderMesh = $Platform/Surface.mesh
@onready var _rock: CylinderMesh = $Platform/Rock.mesh


func _ready() -> void:
	reset()


func reset() -> void:
	set_radius(start_radius)


func update_shrink(round_time: float) -> void:
	var t := clampf((round_time - shrink_delay) / shrink_duration, 0.0, 1.0)
	set_radius(lerpf(start_radius, min_radius, t))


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
