extends Node
## Globale Einstellungen (Autoload "GameSettings").
## Bleiben erhalten, wenn zwischen Menü und Spiel gewechselt wird.

const MIN_PLAYERS := 2
const MAX_PLAYERS := 4

const PLAYER_COLORS: Array[Color] = [
	Color(0.92, 0.26, 0.21), # Rot
	Color(0.22, 0.47, 0.96), # Blau
	Color(0.30, 0.78, 0.32), # Grün
	Color(0.98, 0.78, 0.18), # Gelb
]

var player_count := 2
## Wie viele Rundensiege man für den Turniersieg braucht.
var rounds_to_win := 3
## Nur bei 2 Spielern: true = Bildschirm oben/unten geteilt, false = links/rechts.
var split_horizontal := true
## Power-ups an oder aus (im Menü umschaltbar).
var power_ups_enabled := true

## Alle Arenen. Neue Arena: Szene mit arena.gd bauen und hier eintragen.
const ARENAS: Array[Dictionary] = [
	{"name": "Dohyō", "scene": "res://scenes/arena.tscn"},
	{"name": "Eisscholle", "scene": "res://scenes/arena_ice.tscn"},
]
## Index in ARENAS, oder -1 für eine zufällige Arena pro Match.
var arena_choice := 0


func arena_choice_name() -> String:
	return "Zufall" if arena_choice < 0 else ARENAS[arena_choice]["name"]


## Szenenpfad der Arena für ein neues Match (Zufall wird hier ausgewürfelt).
func pick_arena_scene() -> String:
	var index := arena_choice if arena_choice >= 0 else randi() % ARENAS.size()
	return ARENAS[index]["scene"]
