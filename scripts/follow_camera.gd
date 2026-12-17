class_name FollowCamera
extends Camera3D
## Verfolgerkamera für einen Spieler im Splitscreen.
##
## Sie schaut automatisch vom Spieler zur Arenamitte: Man sieht die Gegner vor sich
## und hat die Kante im Rücken. Mit Q/E bzw. dem rechten Stick dreht man zusätzlich;
## nach kurzer Zeit dreht die Kamera von selbst zurück.
## Ohne Ziel oder wenn der Spieler ausgeschieden ist, kreist sie über der Arena.

@export var distance := 9.0
@export var height := 4.5
@export var look_height := 0.8
@export var follow_sharpness := 8.0
@export var turn_sharpness := 3.0
@export var manual_turn_speed := 2.5
## Sekunden ohne Kamera-Eingabe, bis die Kamera zurückdreht.
@export var manual_return_delay := 2.0
## false: Die Kamera dreht nur von Hand.
@export var auto_face_center := true
@export var overview_distance := 24.0
@export var overview_height := 20.0
@export var overview_spin_speed := 0.15
## Sichtfeld (vertikal) für ein 16:9-Bild. Breitere Bilder (z. B. oben/unten
## geteilter Splitscreen) behalten stattdessen dieselbe horizontale Breite,
## sonst entsteht ein extremer Weitwinkel.
@export var fov_16_9 := 60.0

var target: SumoPlayer
var arena_center := Vector3.ZERO

var _yaw := 0.0
var _base_yaw := 0.0
var _manual_offset := 0.0
var _idle_time := 0.0


func _ready() -> void:
	# Die Kamera bewegt sich in _process; die Bälle werden dafür interpoliert.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_viewport().size_changed.connect(_fit_fov_to_aspect)
	_fit_fov_to_aspect()


func _fit_fov_to_aspect() -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	const WIDE := 16.0 / 9.0
	if aspect > WIDE:
		keep_aspect = Camera3D.KEEP_WIDTH
		fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_16_9) / 2.0) * WIDE))
	else:
		keep_aspect = Camera3D.KEEP_HEIGHT
		fov = fov_16_9


## Springt ohne Glättung an die Zielposition, z. B. beim Rundenstart.
func snap() -> void:
	_manual_offset = 0.0
	_idle_time = 0.0
	_update(0.0, true)


func _process(delta: float) -> void:
	_update(delta, false)


func _update(delta: float, instant: bool) -> void:
	var focus: Vector3
	var desired: Vector3
	if target != null and target.alive:
		focus = target.get_global_transform_interpolated().origin
		_update_yaw(delta, focus, instant)
		var back := Vector3(sin(_yaw), 0.0, cos(_yaw))
		desired = focus + back * distance + Vector3.UP * height
		focus += Vector3.UP * look_height
	else:
		_yaw += overview_spin_speed * delta
		focus = arena_center
		desired = arena_center + Vector3(sin(_yaw), 0.0, cos(_yaw)) * overview_distance \
			+ Vector3.UP * overview_height
	var weight := 1.0 if instant else 1.0 - exp(-follow_sharpness * delta)
	global_position = global_position.lerp(desired, weight)
	look_at(focus, Vector3.UP)


func _update_yaw(delta: float, focus: Vector3, instant: bool) -> void:
	var axis := target.controls.get_camera_axis() if target.controls != null else 0.0
	if absf(axis) > 0.05:
		_manual_offset -= axis * manual_turn_speed * delta
		_idle_time = 0.0
	else:
		_idle_time += delta
		if _idle_time > manual_return_delay:
			_manual_offset = lerp_angle(_manual_offset, 0.0, 1.0 - exp(-1.5 * delta))

	var to_center := arena_center - focus
	to_center.y = 0.0
	# In der Mitte gibt es keine sinnvolle Richtung: alte Richtung behalten.
	if auto_face_center and to_center.length() > 2.5:
		_base_yaw = atan2(-to_center.x, -to_center.z)

	var target_yaw := _base_yaw + _manual_offset
	if instant:
		_yaw = target_yaw
	else:
		_yaw = lerp_angle(_yaw, target_yaw, 1.0 - exp(-turn_sharpness * delta))
