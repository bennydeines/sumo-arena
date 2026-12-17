extends Node3D
## Nahaufnahme der Sumo-Figuren: im Editor öffnen und mit F6 starten.
## Umgebungsvariable CLOSEUP_STANCES=1: Techniken (Stemmen, Packen, Wurf, benommen).

func _ready() -> void:
	add_child(load("res://scenes/arena.tscn").instantiate())
	var poses := [SumoFigure.Pose.PLAY, SumoFigure.Pose.SHIKO, SumoFigure.Pose.CHEER]
	var stances := [SumoFigure.Stance.NONE, SumoFigure.Stance.NONE, SumoFigure.Stance.NONE]
	if OS.get_environment("CLOSEUP_STANCES") == "1":
		poses = [SumoFigure.Pose.PLAY, SumoFigure.Pose.PLAY, SumoFigure.Pose.PLAY, SumoFigure.Pose.PLAY]
		stances = [SumoFigure.Stance.BRACE, SumoFigure.Stance.GRAB, SumoFigure.Stance.THROW, SumoFigure.Stance.STUN]
	var count := poses.size()
	for i in count:
		var figure := SumoFigure.new(GameSettings.PLAYER_COLORS[i])
		figure.position = Vector3((i - (count - 1) / 2.0) * 1.6, 0, 0)
		figure.pose = poses[i]
		figure.stance = stances[i]
		add_child(figure)
		figure.face_toward(Vector3(0.6 if i < count / 2 else -0.6, 0, 1))
	var camera := Camera3D.new()
	camera.fov = 40
	add_child(camera)
	camera.position = Vector3(0, 1.6, 5.2 if count == 3 else 6.8)
	camera.look_at(Vector3(0, 0.7, 0))


var _frames := 0


## Mit der Umgebungsvariablen CLOSEUP_SHOT=datei.png: nach 50 Bildern Foto, dann Ende.
func _process(_delta: float) -> void:
	var path := OS.get_environment("CLOSEUP_SHOT")
	if path.is_empty():
		return
	_frames += 1
	if _frames == 50:
		set_process(false)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		get_tree().quit()
