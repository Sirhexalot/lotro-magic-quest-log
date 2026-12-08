#!/bin/bash
# Build the catalog into a scratch directory from the current DAT export and
# compare its map numbers with the numbers from before MoorMap was taken out.
# Writes nothing into the plugin.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
EXP="${MQL_DATA:-$HOME/Developer/Lotro/lotro-data}"
EXPORTER="${MQL_EXPORTER:-$HOME/Developer/Lotro/lotro-dat-exporter}"
OUT="${1:-${TMPDIR:-/tmp}/mql-katalog-neu}"
rm -rf "$OUT"; mkdir -p "$OUT"
(cd "$EXPORTER" && python3 -m llb.catalogue --export "$EXP/full-dat-en-de-fr-2026-11-03" \
	--enums "$EXP/enums/enum-names.json" --output "$OUT" --catalogue "$OUT/catalogue" \
	--moormap "$EXP/moormap/Defaults.lua" \
	--landblocks "$EXP/landblock-areas.json" --map-definitions "$EXP/map-definitions.json" \
	--npcs "$EXP/npcs-2026-11-03" \
	--did-positions "$EXP/did-positions-2026-11-03/positions.jsonl") > "$OUT/build.log" 2>&1
"$ROOT/.venv/bin/python" "$HERE/vergleich_moormap.py" "$OUT"
