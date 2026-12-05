#!/bin/bash
# Magic Quest Log: rebuild the catalog from our own DAT export ("Weg B").
# Reads game data only; it never writes to the game files. Double-clickable in Finder.
#
# Needs no Companion application: the export folder, the enum dump and the game's
# maps from Companion's lore data (parchmentMaps.xml, maps/), which decide the map
# each position is on. MoorMap's Defaults.lua is read only for its map numbers, so
# the plugin's "Show in MoorMap" button opens the right map. landblocks.xml is
# optional and only used for the territory fallback.
#
# Usage:  rebuild-from-export.command [EXPORT_DIR] [PLUGIN_DIR] [LANDBLOCKS_XML]
#
# EXPORT_DIR     output of lotro-dat-exporter (quests.json, deeds.json,
#                areas.json, locations.json, manifest.json). Default: the newest
#                full-dat-* folder below ~/Developer/Lotro/lotro-data (MQL_DATA).
# PLUGIN_DIR     the game's Plugins folder, where the plugin is installed afterwards.
# LANDBLOCKS_XML Companion's app/data/lore/landblocks.xml. Default: looked up in the
#                usual Companion install locations.
# Either may be given as an argument or as an environment variable:
#   MQL_EXPORT=/path/to/export  MQL_PLUGINS=/path/to/Plugins  \
#   MQL_LANDBLOCKS=/path/to/landblocks.xml  ./rebuild-from-export.command
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
DATA_ROOT="${MQL_DATA:-$HOME/Developer/Lotro/lotro-data}"
EXPORTER="${MQL_EXPORTER:-$HOME/Developer/Lotro/lotro-dat-exporter}"
EXPORT="${1:-${MQL_EXPORT:-}}"
PLUGIN_DIR="${2:-${MQL_PLUGINS:-}}"
LANDBLOCKS="${3:-${MQL_LANDBLOCKS:-}}"
ENUMS="$DATA_ROOT/enums/enum-names.json"
VENV="$ROOT/.venv"

if [ -z "$EXPORT" ]; then
	EXPORT="$(ls -d "$DATA_ROOT"/full-dat-* 2>/dev/null | sort | tail -1 || true)"
fi
if [ -z "$EXPORT" ]; then
	echo "ERROR: no export folder given and none found under $DATA_ROOT." >&2
	echo "Usage: $0 <EXPORT_DIR> [PLUGIN_DIR] [LANDBLOCKS_XML]" >&2
	exit 1
fi
if [ ! -f "$EXPORT/quests.json" ] || [ ! -f "$EXPORT/deeds.json" ] || [ ! -f "$EXPORT/locations.json" ]; then
	echo "ERROR: $EXPORT is not a complete export (quests.json / deeds.json / locations.json)." >&2
	echo "Without complete data nothing is replaced." >&2
	exit 1
fi
if [ ! -f "$ENUMS" ]; then
	echo "ERROR: category enums missing: $ENUMS" >&2
	exit 1
fi
MOORMAP=""
if [ -n "$PLUGIN_DIR" ] && [ -f "$PLUGIN_DIR/GaranStuff/MoorMap/Defaults.lua" ]; then
	MOORMAP="$PLUGIN_DIR/GaranStuff/MoorMap/Defaults.lua"
elif [ -f "$DATA_ROOT/moormap/Defaults.lua" ]; then
	MOORMAP="$DATA_ROOT/moormap/Defaults.lua"
else
	echo "NOTE: MoorMap not found. Positions stay, but the MoorMap button has no map numbers." >&2
fi
LORE="${MQL_LORE_DIR:-}"
if [ -z "$LORE" ]; then
	for candidate in \
		"$HOME/Applications/LOTRO-Companion-Test/LotRO Companion/app/data/lore" \
		"$HOME/Applications/LOTRO Companion.app/Contents/Resources/app/data/lore" \
		"/Applications/LOTRO Companion.app/Contents/Resources/app/data/lore"
	do
		if [ -f "$candidate/parchmentMaps.xml" ]; then LORE="$candidate"; break; fi
	done
fi
if [ -z "$LORE" ] || [ ! -f "$LORE/parchmentMaps.xml" ]; then
	echo "ERROR: the game's maps (Companion lore: parchmentMaps.xml, maps/) not found. Set MQL_LORE_DIR." >&2
	exit 1
fi
if [ -z "$LANDBLOCKS" ]; then
	for candidate in \
		"$HOME/Applications/LOTRO-Companion-Test/LotRO Companion/app/data/lore/landblocks.xml" \
		"$HOME/Applications/LOTRO Companion.app/Contents/Resources/app/data/lore/landblocks.xml" \
		"/Applications/LOTRO Companion.app/Contents/Resources/app/data/lore/landblocks.xml" \
		"$HOME/Applications/"*/"LotRO Companion"/app/data/lore/landblocks.xml
	do
		if [ -f "$candidate" ]; then LANDBLOCKS="$candidate"; break; fi
	done
fi
if [ -z "$LANDBLOCKS" ]; then
	echo "NOTE: landblocks.xml not found. Quests without their own map reference keep no area." >&2
fi

if [ ! -x "$VENV/bin/python" ]; then
	echo "Setting up a Python environment with lupa once ($VENV)..."
	python3 -m venv "$VENV"
	"$VENV/bin/python" -m pip install --quiet --upgrade pip lupa
fi

ARGS=(--export "$EXPORT" --enums "$ENUMS" --lore "$LORE" --output "$ROOT/plugin/MagicQuestLog/Data")
[ -n "$MOORMAP" ] && ARGS+=(--moormap "$MOORMAP")
[ -n "$LANDBLOCKS" ] && ARGS+=(--landblocks "$LANDBLOCKS")
# Quest givers: export of the bestowing NPCs next to the main export (optional).
NPCS="${MQL_NPCS:-$(dirname "$EXPORT")/npcs-2026-11-03}"
[ -f "$NPCS/raw.jsonl" ] && ARGS+=(--npcs "$NPCS")
# Where NPCs, creatures and objects stand (DidGeoExport.java), optional.
DIDGEO="${MQL_DIDGEO:-$(dirname "$EXPORT")/did-positions-2026-11-03/positions.jsonl}"
[ -f "$DIDGEO" ] && ARGS+=(--did-positions "$DIDGEO")
PLACED="${MQL_PLACED:-$(dirname "$EXPORT")/placed-2026-11-03/raw.jsonl}"
[ -f "$PLACED" ] && ARGS+=(--placed-entities "$PLACED")
# Belohnungen: der Belohnungsexport neben dem Hauptexport. Der Zusatzexport
# `rewards-stats-*` bringt Statistikfelder und vier zusätzliche Rahmen mit und
# ändert vier deutsche Gegenstandsnamen; der Katalog nimmt bewusst den Basisexport,
# damit ein Rebuild byte-gleich bleibt. Mit MQL_REWARDS ist alles übersteuerbar.
REWARDS="${MQL_REWARDS:-$(ls -d "$(dirname "$EXPORT")"/rewards-*/rewards.json 2>/dev/null | grep -v '/rewards-stats-' | sort | tail -1 || true)}"
[ -n "$REWARDS" ] && [ -f "$REWARDS" ] && ARGS+=(--rewards "$REWARDS")
# Der neutrale Katalog (catalogue.json + details + edges) liegt außerhalb des
# Plugins: er ist Bau-Eingabe für Lua und Website, nicht Teil des Client-Pakets.
CATALOGUE="${MQL_CATALOGUE:-$HOME/.cache/llb-catalogue}"
ARGS+=(--catalogue "$CATALOGUE")

echo "source:     $EXPORT"
echo "enums:      $ENUMS"
echo "maps:       $LORE (game maps)"
echo "moormap:    ${MOORMAP:-none} (map numbers for the button only)"
echo "landblocks: ${LANDBLOCKS:-none}"
echo "catalogue:  $CATALOGUE"
echo "exporter:   $EXPORTER (python -m lotro_dat_exporter.catalogue)"

echo "1/4 build the catalog"
(cd "$EXPORTER" && python3 -m lotro_dat_exporter.catalogue "${ARGS[@]}")

echo "2/4 check the data"
"$VENV/bin/python" "$HERE/verify_catalog.py"

echo "3/4 check the plugin"
"$VENV/bin/python" "$HERE/test_plugin.py"

echo "counts (from manifest.json):"
python3 - "$ROOT/plugin/MagicQuestLog/Data/manifest.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1], encoding='utf-8'))
for locale, data in m['locales'].items():
    c = data['counts']
    print('  %s: %d Aufgaben, %d Taten, %d mit Position, %d Gebiet aus Position, %d ausgeblendet'
          % (locale, c['quests'], c['deeds'], c['quests_with_targets'],
             c['quests_zone_from_position'], c['quests_hidden']))
PY

if [ -z "$PLUGIN_DIR" ]; then
	echo "4/4 skipped: no plugin directory given."
elif [ ! -d "$PLUGIN_DIR" ]; then
	echo "ERROR: $PLUGIN_DIR does not exist." >&2
	exit 1
else
	echo "4/4 install"
	rm -rf "$PLUGIN_DIR/MagicQuestLog"
	cp -R "$ROOT/plugin/MagicQuestLog" "$PLUGIN_DIR/"
	echo
	echo "Done. Restart the game to load the new catalog, then /mql."
	echo "(Reloading inside a running session usually fails because the catalog is large.)"
fi
