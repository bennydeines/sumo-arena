# Sumo Arena

3D-Splitscreen-Partyspiel für 2 bis 4 Spieler, gebaut mit **Godot 4.8**.
Jeder Spieler ist ein Sumo-Ball auf einer schwebenden Plattform. Stoß die anderen
herunter. Wer als Letzter steht, gewinnt die Runde. Nach 20 Sekunden schrumpft die
Arena. Wer zuerst 3 Runden gewinnt (im Menü einstellbar), ist Sumo-Champion.

## Loslegen

1. **Godot 4.8** (Standard-Version, nicht .NET) herunterladen: https://godotengine.org/download
   Godot muss nicht installiert werden: entpacken und starten.
2. In Godot auf **Importieren** klicken und die Datei `project.godot` aus diesem Ordner wählen.
3. **F5** startet das Spiel. **F6** startet nur die gerade geöffnete Szene.

## Steuerung

| | Bewegen | Springen | Dash | Kamera drehen |
|---|---|---|---|---|
| Spieler 1 | W A S D | Leertaste | Shift | Q / E |
| Spieler 2 | Pfeiltasten | Enter | Strg | Komma / Punkt |
| Controller | linker Stick / Steuerkreuz | A | X, RB oder RT | rechter Stick |

- **Esc / Start**: Pause. In der Pause: **Rücktaste / Back** führt zurück zum Hauptmenü.
- Spieler 3 und 4 brauchen einen Controller.
- Controller werden den *hinteren* Spielern zugeteilt: Bei 2 Spielern mit 1 Controller
  spielt P1 mit Tastatur und P2 mit dem Controller.
- Die Kamera schaut automatisch vom eigenen Ball Richtung Arenamitte.
  „Vorwärts“ heißt also immer „zur Mitte“, die Kante ist hinter dir.

## Projektaufbau

```
project.godot          Projekteinstellungen (Jolt-Physik, Physik-Interpolation, Autoload)
scenes/
  menu.tscn            Hauptmenü (Arena im Hintergrund, kreisende Kamera)
  main.tscn            Das Spiel: Arena + Spielablauf
  arena.tscn           Plattform, Licht, Himmel, Wasser  ← hier am Level basteln
  player.tscn          Der Sumo-Ball                     ← hier Balancing-Werte einstellen
scripts/
  game_settings.gd     Autoload: Spielerzahl, Farben, Siege bis Turniersieg
  main.gd              Splitscreen aufbauen, Runden, Punkte, Pause, HUD
  player.gd            Bewegung, Sprung, Dash, Schubsen, Ausscheiden
  player_controls.gd   Tastatur- und Gamepad-Eingaben pro Spieler
  follow_camera.gd     Verfolgerkamera je Spieler
  arena.gd             Plattformgröße, Schrumpfen, Startpunkte
  menu.gd              Menü
tests/
  smoke_test.tscn      Automatischer Test ohne Grafik (siehe unten)
  screenshot.tscn      Macht ein Bildschirmfoto vom Spiel oder Menü
```

### So funktioniert der Splitscreen

Jeder Spieler bekommt einen eigenen `SubViewport` mit eigener `Camera3D`. Alle
SubViewports bekommen dieselbe `world_3d` wie die Arena. Dadurch wird dieselbe
Szene mehrmals aus verschiedenen Blickwinkeln gerendert. Die Bildschirmaufteilung
übernimmt ein `GridContainer`. Bei 3 Spielern zeigt das vierte Feld eine Übersicht.
Siehe `_build_screens()` in `scripts/main.gd`.

## Balancing

Alle wichtigen Werte sind `@export`-Variablen und im **Inspector** einstellbar:

- `scenes/player.tscn` → Node `Player`: Beschleunigung, Sprunghöhe, Dash-Tempo,
  Dash-Abklingzeit, Stoßstärke (`push_base`, `push_speed_factor`, `dash_push_bonus`).
- `scenes/arena.tscn` → Node `Arena`: Radius, Mindestradius, ab wann und wie schnell
  die Plattform schrumpft.

Faustregel: Wirkt der Dash zu stark, senke zuerst `dash_push_bonus`.
Sind die Bälle zu rutschig, erhöhe `ground_drag`.

## Tests

Ohne Grafik (prüft Rundenablauf, Pause, Punktevergabe):

```
godot --headless --fixed-fps 60 res://tests/smoke_test.tscn
```

Mit `SMOKE_PLAYERS=4` vorab lässt sich die Spielerzahl wählen. Exit-Code 0 bedeutet bestanden.

## Ideen für die nächsten Schritte

- Sounds: Aufprall, Dash, Platschen beim Runterfallen, Jubel (z. B. mit jsfxr oder von freesound.org)
- Partikel beim Dash und Aufprall, Bildschirmwackeln bei harten Treffern
- Echte Sumo-Figuren statt Bällen (Blender oder Kenney.nl-Modelle)
- Power-ups: Schwergewicht (mehr Masse), Riesenwuchs, Eisboden, Magnet
- Mehrere Arenen: Eisscholle, rotierende Plattform, Plattform mit Löchern
- Optionsmenü: Tastenbelegung, Lautstärke, Vollbild
