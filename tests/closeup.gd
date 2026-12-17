extends Node3D
## Nahaufnahme der Sumo-Figuren: im Editor öffnen und mit F6 starten.

func _ready() -> void:
	add_child(load("res://scenes/arena.tscn").instantiate())
	var poses := [SumoFigure.Pose.PLAY, SumoFigure.Pose.SHIKO, SumoFigure.Pose.CHEER]
	for i in 3:
		var figure := SumoFigure.new(GameSettings.PLAYER_COLORS[i])
		figure.position = Vector3((i - 1) * 1.6, 0, 0)
		figure.pose = poses[i]
		add_child(figure)
		figure.face_toward(Vector3(0.25 * (1 - i), 0, 1))
	var camera := Camera3D.new()
	camera.fov = 40
	add_child(camera)
	camera.position = Vector3(0, 1.6, 5.2)
	camera.look_at(Vector3(0, 0.7, 0))
