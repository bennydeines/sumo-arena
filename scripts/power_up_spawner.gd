class_name PowerUpSpawner
extends Node3D
## Lässt während einer Runde Power-ups auf der Plattform erscheinen.
## Power-ups verschwinden nach einer Weile oder wenn die schrumpfende Plattform
## unter ihnen weg ist.

signal spawned(power_up: PowerUp)
signal collected(kind: PowerUp.Kind, player: SumoPlayer, position: Vector3)
signal expired(position: Vector3)

@export var enabled := true
## Sekunden nach Rundenstart bis zum ersten Power-up.
@export var first_spawn_delay := 5.0
@export var spawn_interval_min := 6.0
@export var spawn_interval_max := 10.0
## So viele Power-ups liegen höchstens gleichzeitig herum.
@export var max_active := 2
## Nach so vielen Sekunden verschwindet ein Power-up wieder.
@export var lifetime := 15.0
@export var spawn_height := 1.0
## Mindestabstand zu Spielern beim Erscheinen (damit niemand es geschenkt bekommt).
@export var min_player_distance := 3.0

var arena: Arena
var players: Array[SumoPlayer] = []

var _next_spawn_time := 0.0
var _rng := RandomNumberGenerator.new()


func reset() -> void:
	for power_up in get_active():
		power_up.queue_free()
	_next_spawn_time = first_spawn_delay
	_rng.randomize()


## Wird von main.gd jedes Bild während einer laufenden Runde aufgerufen.
func update(round_time: float) -> void:
	if not enabled:
		return
	for power_up in get_active():
		var flat := Vector3(power_up.global_position.x, 0.0, power_up.global_position.z)
		if power_up.age > lifetime or flat.length() > arena.radius - 0.8:
			expired.emit(power_up.global_position)
			power_up.queue_free()
	if round_time >= _next_spawn_time:
		_next_spawn_time = round_time + _rng.randf_range(spawn_interval_min, spawn_interval_max)
		if get_active().size() < max_active:
			spawn_random()


func get_active() -> Array[PowerUp]:
	var result: Array[PowerUp] = []
	for child in get_children():
		if child is PowerUp and not child.is_queued_for_deletion():
			result.append(child)
	return result


func spawn_random() -> PowerUp:
	var spot: Variant = _find_free_spot()
	if spot == null:
		return null
	var kind: PowerUp.Kind = PowerUp.SPAWN_POOL[_rng.randi() % PowerUp.SPAWN_POOL.size()]
	return spawn(kind, spot)


func spawn(kind: PowerUp.Kind, at: Vector3) -> PowerUp:
	var power_up := PowerUp.create(kind)
	add_child(power_up)
	power_up.global_position = at
	power_up.collected.connect(_on_collected)
	spawned.emit(power_up)
	return power_up


## Zufälliger Platz auf der Plattform, nicht zu nah an Spielern. null, wenn keiner frei ist.
func _find_free_spot() -> Variant:
	for attempt in 12:
		# sqrt sorgt für gleichmäßige Verteilung über die Kreisfläche.
		var distance := sqrt(_rng.randf()) * arena.radius * 0.7
		var angle := _rng.randf() * TAU
		var spot := Vector3(cos(angle) * distance, spawn_height, sin(angle) * distance)
		var free := true
		for player in players:
			if player.alive and player.global_position.distance_to(spot) < min_player_distance:
				free = false
				break
		if free:
			return spot
	return null


func _on_collected(power_up: PowerUp, player: SumoPlayer) -> void:
	collected.emit(power_up.kind, player, power_up.global_position)
