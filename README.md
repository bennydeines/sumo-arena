# Sumo Arena

3D-Splitscreen-Partyspiel für 2 bis 4 Spieler, gebaut mit **Godot 4.8**.
Jeder Spieler ist ein Sumo-Ringer auf einer schwebenden Plattform. Stoß die anderen
herunter. Wer als Letzter steht, gewinnt die Runde. Nach 20 Sekunden schrumpft die
Arena. Wer zuerst 3 Runden gewinnt (im Menü einstellbar), ist Sumo-Champion.

## Im Browser spielen

**https://bennydeines.github.io/sumo-arena/**

Einmal ins Bild klicken (dann startet auch der Ton), Controller einmal einen Knopf
drücken lassen, los. Läuft in Chrome, Edge und Firefox, am besten mit Grafikkarte.
Einstellungen speichert der Browser.

Die Seite baut sich bei jedem Push auf `main` selbst neu
(`.github/workflows/web.yml`, dauert ein paar Minuten). Selbst bauen:
`GODOT=/pfad/zu/godot tools/build_web.sh` → `build/web`. Zum lokalen Testen einen
kleinen Webserver starten (`python -m http.server` im Ordner `build/web`), per
Doppelklick auf `index.html` geht es nicht.

Unterschiede zur PC-Version: einfacherer Renderer (Compatibility), kein „Beenden“-Knopf,
Tastennamen in US-Beschriftung (auf QWERTZ steht bei Z/Y also das Gegenteil).


1. **Godot 4.8** (Standard-Version, nicht .NET) herunterladen: https://godotengine.org/download
   Godot muss nicht installiert werden: entpacken und starten.
2. In Godot auf **Importieren** klicken und die Datei `project.godot` aus diesem Ordner wählen.
3. **F5** startet das Spiel. **F6** startet nur die gerade geöffnete Szene.

## Steuerung

| | Bewegen | Springen | Dash | Packen / Stemmen | Kamera drehen |
|---|---|---|---|---|---|
| Tastatur links | W A S D | Leertaste | Shift links | F | Q / E |
| Tastatur rechts | Pfeiltasten | Shift rechts oder Num 0 | Minus (US: /) oder Num , | Enter oder Num Enter | Entf / Bild ab oder Komma / Punkt |
| Controller | linker Stick / Steuerkreuz | A | X, RB oder RT | B, LB oder LT | rechter Stick |

- **Esc / Start**: Pause. In der Pause: **O / Y** öffnet die Optionen,
  **Rücktaste / Back** führt zurück zum Hauptmenü.
- Bis zu zwei Spieler können sich eine Tastatur teilen, der Rest spielt mit Controller.
  Jede Mischung geht: beide an der Tastatur, Tastatur und Controller, beide mit Controller.
- Die Kamera schaut automatisch vom eigenen Ringer Richtung Arenamitte.
  „Vorwärts“ heißt also immer „zur Mitte“, die Kante ist hinter dir.

## Techniken

Angelehnt an echtes Sumo. Nur Dash und Schubsen reicht auf Dauer nicht: Die
Techniken bilden ein **Schere-Stein-Papier**, man muss den Gegner lesen.

| Technik | So geht's | Wirkung |
|---|---|---|
| **Tachi-ai** (Startangriff) | Dash genau bei „LOS!“ (bis 0,35 s danach) | Dash 40 % schneller und länger. Wer in den letzten 0,6 s *vor* „LOS!“ dasht, macht einen **Fehlstart** und steht 0,8 s benommen da. |
| **Wurf** (Uwatenage) | Packen, wenn ein Gegner direkt vor dir steht | Kurzes Ausholen (0,22 s), dann fliegt der Gegner in die Richtung, die du gerade drückst: nach vorn oder zur Seite. Er ist kurz benommen. |
| **Stemmen** | Packen, wenn niemand vor dir steht oder gerade jemand auf dich zu dasht (halten) | Tief in die Knie: Stöße kommen nur zu 20 % an, aber man ist langsam und die Kraft reicht 1,5 s (weißer Balken unter dem Dash-Balken). |
| **Konter** (Hatakikomi) | Erst stemmen, wenn der Dash schon unterwegs ist (bis 0,3 s vor dem Aufprall) | Der Angreifer prallt ab, fliegt selbst zurück und ist benommen. |
| **Doppelsprung** | In der Luft nochmal springen | Einmal pro Sprung. Rettet einen, der schon über der Kante hängt. |
| **Erschöpfung** | passiert von selbst | Jeder harte Treffer macht leichter wegzustoßen: Dash-Treffer +10 %, Wurf und Konter +15 %, bis +100 %. Steht am Namensschild und oben im HUD. Jede Runde frisch. |

Wer schlägt wen: **Dash** unterbricht das Ausholen zum Wurf · **Stemmen** fängt
den Dash ab · **Wurf** bricht das Stemmen. Wer nur stemmt, wird geworfen; wer nur
dasht, wird gekontert; wer nur wirft, wird beim Ausholen weggerammt.

### Eingabegeräte

Wer womit spielt, steht in **Optionen → Eingabegeräte**. Für jeden Spieler gibt es
*Automatisch*, *Tastatur links*, *Tastatur rechts* oder *Controller 1, 2, …*.
Drückt man etwas auf seinem Gerät, leuchtet der Punkt beim passenden Spieler auf.
Im Spiel steht das Gerät oben links unter dem Spielernamen.

**Automatisch** (Standard) verteilt so:

| Spieler | Controller | Ergebnis |
|---|---|---|
| 2 | 0 | P1 Tastatur links, P2 Tastatur rechts |
| 2 | 1 | P1 Tastatur links, P2 Controller (Tastatur rechts geht zusätzlich) |
| 2 | 2 | jeder einen Controller (die Tastaturhälften gehen zusätzlich) |
| 4 | 2 | P1 und P2 an der Tastatur, P3 und P4 mit Controller |

Eine feste Wahl gilt genau so, z. B. P1 *Controller 1* und P2 *Tastatur links*.
Ein Gerät gehört immer nur einem Spieler: Wählt man ein schon vergebenes, wird der
andere Spieler auf Automatisch gestellt. Ein fest gewählter Controller, der noch
nicht eingesteckt ist, funktioniert sofort, sobald man ihn ansteckt.

**Zu zweit an einer Tastatur:** Jeder nutzt eine Hand. Links liegt die Hand auf
WASD, der Daumen auf der Leertaste, der kleine Finger auf Shift links und der
Zeigefinger erreicht F. Rechts liegt die Hand auf den Pfeiltasten; am Laptop liegen
Shift rechts (springen), Minus (Dash) und Enter (packen) direkt darüber. Mit
Ziffernblock liegen Num 0, Num , und Num Enter gleich rechts neben den Pfeilen.
**Strg und Alt sind absichtlich nicht belegt:** Im Browser würde Strg rechts + W
(das drückt ja der linke Spieler) den Tab schließen, und das kann keine Webseite
verhindern. Shift hat eine eigene Leitung in der Tastatur, deshalb geht es auch
dann nicht verloren, wenn beide gleichzeitig viele Tasten drücken. Bei normalen
Buchstaben kann manche Billigtastatur Tasten „verschlucken“ (Ghosting). Wenn das
passiert, hilft eine andere Belegung oder ein Controller.

Godot fragt Shift und Strg nicht nach links und rechts getrennt ab. Das übernimmt
der Autoload `scripts/key_state.gd`, der die Tastenereignisse mitliest.

## Projektaufbau

```
project.godot          Projekteinstellungen (Jolt-Physik, Physik-Interpolation, Autoload)
scenes/
  menu.tscn            Hauptmenü (Arena im Hintergrund, kreisende Kamera)
  main.tscn            Das Spiel: Arena + Spielablauf
  arena.tscn           Arena „Dohyō“: Plattform, Licht, Himmel, Wasser
  arena_ice.tscn       Arena „Eisscholle“: rutschig, Wind, Schnee
  arena_garden.tscn    Arena „Tempelgarten“: Steinlaternen und Taiko-Prallpolster
  arena_mill.tscn      Arena „Bambusmühle“: rotierender Balken zum Drüberspringen
  player.tscn          Der Sumo-Ringer                   ← hier Balancing-Werte einstellen
scripts/
  game_settings.gd     Autoload: Match-Regeln, Optionen, Tastenbelegung, Speichern/Laden
  options_menu.gd      Optionsmenü (Hauptmenü und Pause)
  main.gd              Splitscreen aufbauen, Runden, Punkte, Pause, HUD
  player.gd            Bewegung, Sprung, Dash, Schubsen, Techniken, Ausscheiden
  sumo_figure.gd       Die sichtbare Sumo-Figur und ihre Animationen
  shader_warmup.gd     Übersetzt Shader beim Rundenstart (gegen Hänger mitten im Spiel)
  player_controls.gd   Tastatur- und Gamepad-Eingaben, Verteilung der Geräte
  cpu_controls.gd      Computergegner: „drückt“ dieselben Tasten wie ein Mensch
  key_state.gd         Autoload: linke und rechte Shift-/Strg-Taste getrennt erkennen
  follow_camera.gd     Verfolgerkamera je Spieler
  arena.gd             Plattformgröße, Schrumpfen, Startpunkte, Boden, Schnee, Wind, Hindernisse
  obstacles/           Hindernisse: arena_prop.gd (Basis), stone_lantern.gd, taiko_bumper.gd, sweeper.gd
  mesh_merge.gd        Fügt Teile zu einem Netz zusammen (weniger Draw Calls)
  menu.gd              Menü
  sfx.gd               Autoload: Soundeffekte und Musik
  effects.gd           Partikel-Effekte (Treffer, Staub, Ring-out, Platscher, Konfetti) und Schriftzüge
  power_up.gd          Ein Power-up: Sorten, Aussehen, Einsammeln
  power_up_spawner.gd  Lässt Power-ups während der Runde erscheinen
audio/                 Soundeffekte und Musik (WAV)
tools/
  generate_sounds.py   Erzeugt alle Sounds neu
  build_web.sh         Baut die Browser-Version nach build/web
.github/workflows/
  web.yml              Baut die Browser-Version und stellt sie auf GitHub Pages
export_presets.cfg     Export-Einstellungen (Web)
tests/
  smoke_test.tscn      Automatischer Test ohne Grafik (siehe unten)
  power_up_test.tscn   Test aller Power-ups ohne Grafik
  arena_test.tscn      Test der Eisscholle (Rutschen, Wind) und der Arena-Auswahl
  options_test.tscn    Test der Optionen (Tastenbelegung, Geräte, geteilte Tastatur)
  technique_test.tscn  Test der Techniken (Tachi-ai, Wurf, Stemmen, Konter ...) und Hindernisse
  cpu_test.tscn        Test der Computergegner (gewinnen, Mühle, Verteidigung)
  benchmark.tscn       Leistungsmessung: Bildzeiten, Draw Calls, Hänger
  screenshot.tscn      Macht ein Bildschirmfoto vom Spiel oder Menü
  closeup.tscn         Nahaufnahme der Figuren (im Editor mit F6 starten)
```

### Die Sumo-Figuren

Physikalisch ist jeder Ringer eine Kugel: Sie rollt stabil, kippt nie um und stößt
fair. Sichtbar ist nur die Figur aus `scripts/sumo_figure.gd`. Sie steht immer aufrecht
auf der Kugel, ist komplett aus Grundformen gebaut und wird per Code animiert:

- dreht sich in Laufrichtung, watschelt beim Laufen, lehnt sich in den Dash
  (Arme nach vorn), zieht im Sprung die Beine an, wird bei der Landung gestaucht
- taumelt nach einem Stoß in Stoßrichtung
- macht beim Countdown **Shiko**, das Aufstampfen der echten Ringer
- jubelt mit erhobenen Armen, wenn sie die Runde gewinnt
- wird mit Schwergewicht zur Metallstatue und leuchtet beim Dash

Farben, Maße und Bewegungen stehen in `_build()` und `_process()`. Am schnellsten
siehst du Änderungen in `tests/closeup.tscn`: Szene öffnen, F6 drücken. Wer ein
eigenes Modell (z. B. aus Blender) nutzen will, ersetzt nur die Figur, die Physik
bleibt gleich.

### So funktioniert der Splitscreen

Jeder Spieler bekommt einen eigenen `SubViewport` mit eigener `Camera3D`. Alle
SubViewports bekommen dieselbe `world_3d` wie die Arena. Dadurch wird dieselbe
Szene mehrmals aus verschiedenen Blickwinkeln gerendert. Die Bildschirmaufteilung
übernimmt ein `GridContainer`. Bei 3 Spielern zeigt das vierte Feld eine Übersicht.
Siehe `_build_screens()` in `scripts/main.gd`.

## Sounds und Effekte

- **Sounds** liegen in `audio/` und werden von `tools/generate_sounds.py` synthetisch
  erzeugt (keine fremden Aufnahmen, keine Lizenzfragen). Eigene Sounds: Datei mit
  demselben Namen ersetzen. Neu erzeugen: `python tools/generate_sounds.py` (braucht numpy).
- **Musik**: ein Taiko-Trommel-Loop (`audio/music_taiko.wav`).
- **Lautstärke**: Im Editor unten der Reiter „Audio“ hat die Busse `SFX` und `Music`.
- `scripts/sfx.gd` (Autoload `Sfx`) spielt die Sounds, `scripts/effects.gd` die Partikel.
- Was wann passiert, steht in `scripts/main.gd` im Abschnitt „Rückmeldung“:
  Staub beim Springen und Dashen, Funken und **Hitstop** (Sekundenbruchteil Zeitlupe)
  bei Dash-Treffern, Farbexplosion und Pfeifen beim Ring-out, Wasserfontäne beim
  Aufschlag unten, Konfetti für den Champion.
- **Bildschirmwackeln** pro Spieler: `add_trauma()` in `scripts/follow_camera.gd`.
  Stärke im Inspector der Kamera bzw. in den Exporten der Gruppe „Wackeln“.

## Optionen

Erreichbar im Hauptmenü und in der Pause (O / Y). Änderungen wirken sofort und
werden beim Schließen gespeichert, ebenso die Match-Einstellungen aus dem Hauptmenü.

- **Audio**: Gesamt-, Effekt- und Musiklautstärke
- **Grafik**: Vollbild, VSync, **Qualität Niedrig/Mittel/Hoch** (Schnellwahl für die
  nächsten drei), Kantenglättung (Aus/2x/4x/8x), Schatten (Aus/Schnell/Schön),
  3D-Auflösung (100/85/70/50 %). Standard ist **Niedrig**: Ein ruckelndes Spiel lässt sich
  schlecht einstellen, hochdrehen geht immer. Die eigene Wahl wird gespeichert.
- **Spielgefühl**: Stärke des Bildschirmwackelns (0 % = aus), Hitstop an/aus
- **Eingabegeräte**: wer womit spielt (siehe oben unter Steuerung)
- **Tastenbelegung Tastatur links und rechts**: Taste anklicken, neue Taste drücken.
  Ist die Taste schon belegt, tauschen die beiden Aktionen ihre Tasten. Esc bricht ab.
  Bei Shift, Strg und Alt zählt die Seite (links/rechts).
  Die Tasten werden nach Position gespeichert und mit der Beschriftung des
  eigenen Tastaturlayouts angezeigt (QWERTZ: Z/Y stimmen).

Gespeichert wird in `user://settings.cfg`, unter Windows also
`%APPDATA%\Godot\app_userdata\Sumo Arena\settings.cfg`. Datei löschen = alles zurück auf Standard.
Code: `scripts/game_settings.gd` (Werte, Speichern, Anwenden) und `scripts/options_menu.gd` (Oberfläche).

## Computergegner

Im Hauptmenü **Computer: aus/1/2/3** und **Stärke: Leicht/Mittel/Schwer** wählen. Die
Startknöpfe zeigen dann, wie das Spiel aussieht, z. B. „Allein gegen 2 Computer“ oder
„2 Spieler + 1 Computer“. Die Computer füllen die Plätze auf: Bei „4 Spieler“ und 2 Computern
spielen 2 Menschen. Nur Menschen bekommen einen eigenen Bildschirm, spielst du allein, hast du
das ganze Bild. Die Computer stehen oben rechts, mit ihren Siegen.

Die Computer haben keine Sonderrechte. Sie „drücken“ dieselben Tasten wie ein Mensch
(`CpuControls` ist ein `PlayerControls`), mit Reaktionszeit und Zielfehler. So geht ein Computer vor:

- **Tachi-ai:** dasht beim „LOS!“ los (Schwer fast immer, Leicht nie).
- **Angriff:** stellt sich zwischen Gegner und Mitte und schiebt ihn nach außen. Er greift lieber
  einen Gegner am Rand oder einen erschöpften an.
- **Würfe:** packt aus der Nähe und wirft Richtung Rand. Gegen Stemmen packt er gezielt.
- **Verteidigung:** gegen einen Dash stemmt er sich (oft als Konter) oder weicht zur Seite aus
  (Henka). Holt jemand gegen ihn aus, dasht er hinein.
- **Vorsicht:** am Rand bremst er rechtzeitig, dasht nicht ins Leere, rettet sich mit Doppelsprung.
- **Hindernisse:** läuft um Laternen und Trommeln herum und springt über den Mühlenbalken.
- **Power-ups:** sammelt sie ein (ab Mittel).

| Stärke | Reaktion | Abwehr | Eigenart |
|---|---|---|---|
| Leicht | 0,6 s | selten | ungenau, langsamer, rollt auch mal selbst hinaus |
| Mittel | 0,32 s | manchmal | solide, nutzt Power-ups und den Tachi-ai |
| Schwer | 0,15 s | meist | dasht oft, wirft gezielt, kontert |

Gemessen in je 10 Runden: Schwer gegen Leicht 9:1, Schwer gegen Mittel 6:4, Mittel gegen
Leicht 7:3. Die Werte stehen oben in `scripts/cpu_controls.gd` (`LEVELS`).

## Arenen

Im Menü wählbar: **Dohyō**, **Eisscholle**, **Tempelgarten**, **Bambusmühle** oder
**Zufall** (pro Match ausgewürfelt).

| Arena | Besonderheit |
|---|---|
| Dohyō | Sandboden mit gutem Halt, Tageslicht |
| Eisscholle | Rutschig: weniger Grip, kaum Bremsen, Stöße tragen weiter. Alle 10–16 s eine **Windböe**: ein Pfeil auf dem Eis und „Ein Sturm zieht auf!“ kündigen sie 1,8 s vorher an, dann drückt der Wind 3 s lang alle in Pfeilrichtung. Gegensteuern hilft, Schwergewicht auch. Nacht, Schneefall, treibende Eisschollen |
| Tempelgarten | Moosboden in der Abendsonne. Vier **Steinlaternen** im inneren Ring: Deckung, Bande zum Gegner-Andrücken, man kann draufspringen. Vier **Taiko-Trommeln** nah am Rand sind Prallpolster: Wer dagegen rollt (oder gestoßen wird), fliegt mit „Boing“ zurück, je schneller, desto weiter. Schrumpft die Plattform unter den Trommeln weg (nach etwa 38 s), kippen sie ins Wasser. |
| Bambusmühle | Holzdeck. Ein **Bambusbalken** dreht sich um den Pfosten in der Mitte: rechtzeitig drüberspringen, sonst fegt er einen weg. Wird in der Runde schneller (eine Umdrehung erst in 11 s, nach einer Minute in 5 s) und dreht jede Runde zufällig links- oder rechtsherum. Gemein: Gegner in den Balken werfen. |

Alle Arenen nutzen `scripts/arena.gd`; die Unterschiede sind Exporte am Arena-Node
(Inspector der jeweiligen Szene): Größe, Schrumpfen, `ground_drag_factor` und
`move_accel_factor` (Rutschigkeit), Schnee, Wind (Stärke, Abstände, Dauer).

**Eigene Arena bauen:** `scenes/arena_ice.tscn` duplizieren, Materialien und Exporte
ändern, dann in `GameSettings.ARENAS` (`scripts/game_settings.gd`) eintragen.
Die Szene braucht die Nodes `Platform/Collision`, `Platform/Base`, `Platform/Surface`,
`Platform/Rock` und `Water`.

**Hindernisse** sind einfach Kinder der Arena-Szene, z. B. ein `StaticBody3D` mit dem
Skript `scripts/obstacles/taiko_bumper.gd` (Position im Inspector setzen). Feste
Hindernisse erben von `ArenaProp` und kippen ins Wasser, sobald die schrumpfende
Plattform unter ihnen wegschmilzt. Die Arena
ruft bei jedem Kind `reset_round()` zum Rundenstart und `update_round(rundenzeit)`
jedes Bild auf, falls vorhanden, und leitet ein Signal `hit` an `main.gd` weiter
(Kamerawackeln, Funken). Hindernisse bauen ihr Aussehen per Code mit
`MeshMerge.build_colored()`: ein Netz mit Vertex-Farben = ein Draw Call pro Objekt.

## Power-ups

Ab 5 Sekunden nach Rundenstart erscheinen alle 6 bis 10 Sekunden Power-ups auf der
Plattform (höchstens 2 gleichzeitig, im Menü abschaltbar). Einfach hineinrollen:

| Power-up | Form | Wirkung | Dauer |
|---|---|---|---|
| Schwergewicht | grauer Block | 3-fache Masse: kaum wegzuschieben, stößt kräftiger | 8 s |
| Riesenwuchs | orange Kugel | 1,6-fache Größe, doppelte Masse | 8 s |
| Turbo | türkise Pfeilspitze | mehr Tempo, Dash lädt fast dreimal so schnell | 6 s |
| Schockwelle | gelber Ring | stößt sofort alle Gegner im Umkreis von 8 m weg | sofort |

Ein neues Power-up ersetzt ein noch aktives. Die Restzeit steht im eigenen Bildschirm.

- Werte der Wirkungen: `scenes/player.tscn`, Export-Gruppe „Power-ups“.
- Dauer, Farbe, Name und Häufigkeit: `INFO` und `SPAWN_POOL` in `scripts/power_up.gd`.
- Wann und wie viele erscheinen: Exporte in `scripts/power_up_spawner.gd`.
- Stärke der Schockwelle: Konstanten `SHOCKWAVE_*` in `scripts/main.gd`.
- Neues Power-up: Sorte in `Kind` und `INFO` ergänzen, Form in `_make_mesh()`,
  Wirkung in `SumoPlayer.apply_power_up()` und `_clear_power_up()`.

## Balancing

Alle wichtigen Werte sind `@export`-Variablen und im **Inspector** einstellbar:

- `scenes/player.tscn` → Node `Player`: Beschleunigung, Sprunghöhe, Dash-Tempo,
  Dash-Abklingzeit, Stoßstärke (`push_base`, `push_speed_factor`, `dash_push_bonus`).
  Techniken: Wurf (`throw_windup`, `throw_push`, `throw_cooldown`), Stemmen
  (`brace_max_time`, `brace_push_factor`), Konter (`counter_window`, `counter_push`),
  Start (`tachiai_window`, `tachiai_factor`, `false_start_stun`), `air_jump_velocity`
  und Erschöpfung (`fatigue_per_hit`, `fatigue_per_dash`, `fatigue_max`).
- `scenes/arena.tscn` → Node `Arena`: Radius, Mindestradius, ab wann und wie schnell
  die Plattform schrumpft.

Faustregel: Wirkt der Dash zu stark, senke zuerst `dash_push_bonus`. Wird zu viel
gestemmt, kürze `brace_max_time`; ist der Konter zu leicht, kürze `counter_window`.
Rutschen die Ringer zu sehr, erhöhe `ground_drag`.

## Leistung

Gemessen mit `tests/benchmark.tscn` (siehe unten), 2 Spieler. Der Container hatte keine
Grafikkarte, deshalb sind die Millisekunden nur untereinander vergleichbar. Die
Zeichenbefehle (Draw Calls) gelten überall gleich:

| Änderung | vorher | nachher |
|---|---|---|
| Shader beim Rundenstart vorwärmen (`shader_warmup.gd`) | 0,5–0,8 s Hänger beim ersten Dash, 0,12 s beim ersten Power-up | keine Hänger |
| Figur: ein Netz pro Gelenk statt 35 Einzelteilen | 292 Draw Calls pro Bild | 158 |
| Schatten „Schnell“ (Option) | 146 ms | 107 ms, sieht fast gleich aus |
| Schatten „Aus“ + Kantenglättung „Aus“ (Option) | 146 ms | 32 ms |

Das Spiel startet mit Grafik **Niedrig** (keine Schatten, keine Kantenglättung,
3D-Auflösung 50 %). Läuft es flüssig, in den Optionen auf „Mittel“ oder „Hoch“ stellen.
Gerade auf Laptops mit hochauflösendem Bildschirm zeichnet der Browser sehr viele
Pixel, dort hilft die 3D-Auflösung am meisten.

Regeln für neuen Code, damit es flüssig bleibt:
- Was neu im Bild auftaucht (neuer Effekt, neues Material), in `shader_warmup.gd`
  eintragen. Sonst gibt es beim ersten Auftauchen einen Hänger.
- Viele kleine Teile, die sich gemeinsam bewegen, zu einem Netz zusammenfassen
  (wie in `sumo_figure.gd`). Jedes Teil kostet pro Splitscreen-Hälfte einen Draw Call.
- Netze und Materialien nicht bei jedem Treffer neu bauen, sondern zwischenspeichern
  (wie in `effects.gd`).
- Nach Änderungen an Grafik oder Code, der jedes Bild läuft: `benchmark.tscn` vorher
  und nachher laufen lassen, abwechselnd und mindestens zweimal.

## Tests

Ohne Grafik (prüft Rundenablauf, Pause, Punktevergabe):

```
godot --headless --fixed-fps 60 res://tests/smoke_test.tscn
```

Power-ups einzeln prüfen: `godot --headless --fixed-fps 60 res://tests/power_up_test.tscn`

Optionen prüfen: `godot --headless --fixed-fps 60 res://tests/options_test.tscn`

Eisscholle prüfen: `godot --headless --fixed-fps 60 res://tests/arena_test.tscn`

Techniken und Hindernisse prüfen: `godot --headless --fixed-fps 60 res://tests/technique_test.tscn`

Computergegner prüfen: `godot --headless --fixed-fps 60 res://tests/cpu_test.tscn`

Leistung messen (braucht ein Fenster, also ohne `--headless`):
`godot --rendering-method gl_compatibility --fixed-fps 60 res://tests/benchmark.tscn`.
Gibt Schnitt, p95, das schlimmste Bild, Draw Calls und jeden Hänger mit dem Ereignis
davor aus. `BENCH_PLAYERS=4` für 4 Spieler, `BENCH_TIME=20` für die Dauer in Sekunden.

Mit `SMOKE_PLAYERS=4` (Spielerzahl), `SMOKE_CPUS=2` (davon Computer) und `SMOKE_ARENA=1` (Eisscholle) vorab lassen sich Spielerzahl und Arena wählen. Exit-Code 0 bedeutet bestanden.

## Ideen für die nächsten Schritte

- Controller-Tasten in den Optionen umbelegen
- Modellierte Figuren aus Blender mit Gesichtsausdrücken und Kostümen
- Weitere Power-ups: Eisboden, Magnet, Unsichtbarkeit
- Weitere Arenen: Plattform mit Löchern, Lava mit aufsteigenden Blasen
