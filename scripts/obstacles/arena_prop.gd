class_name ArenaProp
extends StaticBody3D
## Grundlage für feste Hindernisse (Laterne, Trommel): Schrumpft die Plattform
## unter ihnen weg, kippen sie ins Wasser. Zur nächsten Runde stehen sie wieder.

## Radius der Grundfläche (m). Liegt mehr als die Hälfte über der Kante, fällt es.
var footprint := 0.5

var _home := Transform3D.IDENTITY
var _layer := 1
var _fallen := false
var _tween: Tween


func _ready() -> void:
	_home = transform
	_layer = collision_layer


func reset_round() -> void:
	if _tween:
		_tween.kill()
	transform = _home
	collision_layer = _layer
	_fallen = false
	show()


## Ruft die Arena beim Schrumpfen auf.
func check_edge(arena_radius: float) -> void:
	var distance := Vector2(_home.origin.x, _home.origin.z).length()
	if not _fallen and distance + footprint * 0.5 > arena_radius:
		fall_off()


func fall_off() -> void:
	_fallen = true
	var outward := Vector3(_home.origin.x, 0.0, _home.origin.z).normalized()
	var tilt_axis := Vector3.UP.cross(outward).normalized()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "transform",
		Transform3D(_home.basis.rotated(tilt_axis, -1.2), _home.origin + outward * 2.0 + Vector3.DOWN * 30.0), 1.6)
	_tween.tween_callback(func() -> void:
		hide()
		collision_layer = 0)
