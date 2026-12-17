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
