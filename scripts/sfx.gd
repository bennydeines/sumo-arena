extends Node
## Autoload "Sfx": spielt Soundeffekte und Musik.
##
## Die Sounds liegen in audio/ und werden von tools/generate_sounds.py erzeugt.
## Eigene Sounds: Datei mit gleichem Namen in audio/ ersetzen.
## Lautstärke: Audio-Busse "SFX" und "Music" (unten im Editor-Reiter „Audio“).

const SOUNDS := {
	&"tick": preload("res://audio/tick.wav"),
	&"go": preload("res://audio/go.wav"),
	&"jump": preload("res://audio/jump.wav"),
	&"dash": preload("res://audio/dash.wav"),
	&"bump": preload("res://audio/bump.wav"),
	&"hit": preload("res://audio/hit.wav"),
	&"fall": preload("res://audio/fall.wav"),
	&"splash": preload("res://audio/splash.wav"),
	&"rumble": preload("res://audio/rumble.wav"),
	&"win": preload("res://audio/win.wav"),
	&"champion": preload("res://audio/champion.wav"),
	&"draw": preload("res://audio/draw.wav"),
	&"spawn": preload("res://audio/spawn.wav"),
	&"powerup": preload("res://audio/powerup.wav"),
	&"powerdown": preload("res://audio/powerdown.wav"),
	&"shockwave": preload("res://audio/shockwave.wav"),
	&"wind": preload("res://audio/wind.wav"),
	&"grab": preload("res://audio/grab.wav"),
	&"throw": preload("res://audio/throw.wav"),
	&"block": preload("res://audio/block.wav"),
	&"tachiai": preload("res://audio/tachiai.wav"),
	&"foul": preload("res://audio/foul.wav"),
	&"djump": preload("res://audio/djump.wav"),
	&"boing": preload("res://audio/boing.wav"),
	&"whack": preload("res://audio/whack.wav"),
}
const MUSIC := preload("res://audio/music_taiko.wav")
## So viele Sounds können gleichzeitig klingen.
const VOICES := 16

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"SFX"
		add_child(voice)
		_voices.append(voice)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	_music.stream = MUSIC
	_music.finished.connect(_music.play) # Endlosschleife
	add_child(_music)


## Spielt einen Sound. pitch_variation macht Wiederholungen weniger eintönig.
func play(sound: StringName, volume_db := 0.0, pitch := 1.0, pitch_variation := 0.0) -> void:
	var stream: AudioStream = SOUNDS.get(sound)
	if stream == null:
		push_warning("Unbekannter Sound: %s" % sound)
		return
	# Reihum die Stimmen benutzen; ist alles belegt, wird der älteste Sound ersetzt.
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch * (1.0 + randf_range(-pitch_variation, pitch_variation))
	voice.play()


func play_music() -> void:
	if not _music.playing:
		_music.play()


func stop_music() -> void:
	_music.stop()


func _exit_tree() -> void:
	# Laufende Sounds beim Beenden anhalten, damit nichts im Speicher hängen bleibt.
	for voice in _voices:
		voice.stop()
	_music.stop()
