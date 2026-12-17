#!/usr/bin/env bash
# Baut die Browser-Version nach build/web (index.html + Spieldateien).
#
# Braucht Godot 4.8 und die Web-Exportvorlage (Editor: Editor → Exportvorlagen
# verwalten). Aufruf im Projektordner:
#   GODOT=/pfad/zu/godot tools/build_web.sh
# Die GitHub-Action .github/workflows/web.yml ruft das bei jedem Push auf main auf.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"

# Zweimal importieren: Beim ersten Mal kennt Godot neue Sounds und Klassen noch nicht.
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless --import >/dev/null 2>&1 || true

rm -rf build/web
mkdir -p build/web
"$GODOT" --headless --export-release "Web" build/web/index.html
test -f build/web/index.pck
echo "Fertig: build/web"
ls -la build/web
