#!/bin/bash
# Magic Quest Log: build the in-game catalogue from the published LOTRO data
# catalogue and install it. Double-clickable in Finder.
#
# The plugin reads the same neutral catalogue the website reads: the build
# published at Sirhexalot/lotro-data-catalogue. No DAT export, no LOTRO
# Companion and no build directory of our own is involved. The build is pinned
# by the size and SHA-256 in its manifest, so a changed file is refused.
#
# Usage:  rebuild-from-catalogue.command [BUILD] [PLUGIN_DIR]
#
# BUILD          build name ("2026-12-07") or a path to a local build directory.
#                Default: the newest build named by the dataset manifest.
# PLUGIN_DIR     the game's Plugins folder, where the plugin is installed afterwards.
# Either may be given as an argument or as an environment variable:
#   MQL_BUILD=2026-12-07  MQL_PLUGINS=/path/to/Plugins  ./rebuild-from-catalogue.command
#
# Further environment variables:
#   MQL_DATASET          local checkout of lotro-data-catalogue
#                        (default ~/Developer/Lotro/lotro-data-catalogue)
#   MQL_CATALOGUE_URL    base URL used when the checkout has no such build
#                        (default the repository's raw main branch)
#   MQL_CACHE            where downloads, the neutral catalogue and the Lua files
#                        are staged (default ~/.cache/llb-plugin)
#   MQL_EXPORTER         local checkout of lotro-dat-exporter, which owns the
#                        Lua writer (default ~/Developer/Lotro/lotro-dat-exporter)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
DATASET="${MQL_DATASET:-$HOME/Developer/Lotro/lotro-data-catalogue}"
REMOTE="${MQL_CATALOGUE_URL:-https://raw.githubusercontent.com/Sirhexalot/lotro-data-catalogue/main}"
CACHE_ROOT="${MQL_CACHE:-$HOME/.cache/llb-plugin}"
EXPORTER="${MQL_EXPORTER:-$HOME/Developer/Lotro/lotro-dat-exporter}"
BUILD="${1:-${MQL_BUILD:-}}"
PLUGIN_DIR="${2:-${MQL_PLUGINS:-}}"
VENV="$ROOT/.venv"
TARGET="$ROOT/plugin/MagicQuestLog/Data"

# A build directory is taken as it is; anything else is a build name.
LOCAL_BUILD=""
REMOTE_BUILD=""
if [ -n "$BUILD" ] && [ -d "$BUILD" ]; then
	LOCAL_BUILD="$(cd "$BUILD" && pwd)"
	BUILD_NAME="$(basename "$LOCAL_BUILD")"
	BUILD_DIR="$CACHE_ROOT/$BUILD_NAME"
	SOURCE="directory $LOCAL_BUILD"
else
	if [ -z "$BUILD" ]; then
		if [ -f "$DATASET/manifest.json" ]; then
			BUILD="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["latest"])' "$DATASET/manifest.json")"
		else
			BUILD="$(curl -fsSL "$REMOTE/manifest.json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["latest"])')"
		fi
	fi
	BUILD_NAME="$BUILD"
	BUILD_DIR="$CACHE_ROOT/$BUILD_NAME"
	if [ -d "$DATASET/$BUILD_NAME" ]; then
		LOCAL_BUILD="$DATASET/$BUILD_NAME"
		SOURCE="directory $LOCAL_BUILD"
	else
		REMOTE_BUILD="$REMOTE/$BUILD_NAME"
		SOURCE="$REMOTE_BUILD (download)"
	fi
fi

if [ ! -f "$EXPORTER/llb/writers/lua_writer.py" ]; then
	echo "ERROR: the Lua writer is missing: $EXPORTER/llb/writers/lua_writer.py" >&2
	echo "Set MQL_EXPORTER to a checkout of lotro-dat-exporter." >&2
	exit 1
fi
mkdir -p "$BUILD_DIR"

echo "build:   $BUILD_NAME"
echo "source:  $SOURCE"
echo "cache:   $BUILD_DIR"
echo "writer:  $EXPORTER (llb.writers.lua_writer)"

echo "1/4 fetch and verify the build manifest"
if [ -n "$LOCAL_BUILD" ] && [ -f "$LOCAL_BUILD/manifest.json" ]; then
	cp "$LOCAL_BUILD/manifest.json" "$BUILD_DIR/build-manifest.json"
else
	curl -fsSL "$REMOTE_BUILD/manifest.json" -o "$BUILD_DIR/build-manifest.json"
fi
python3 - "$BUILD_DIR/build-manifest.json" "$BUILD_NAME" <<'PY'
import json, sys
manifest = json.load(open(sys.argv[1], encoding='utf-8'))
if manifest.get('kind') != 'catalogue-build' or manifest.get('build') != sys.argv[2]:
    raise SystemExit('ERROR: %s is not the manifest of build %s'
                     % (sys.argv[1], sys.argv[2]))
if 'quests' not in manifest.get('groups', {}):
    raise SystemExit('ERROR: build %s has no quest group' % sys.argv[2])
PY

echo "2/4 fetch and unpack the quest group (catalogue plus detail files)"
python3 - "$BUILD_DIR/build-manifest.json" "$BUILD_DIR" "$LOCAL_BUILD" "$REMOTE_BUILD" <<'PY'
import gzip, hashlib, json, shutil, sys, urllib.request
from pathlib import Path

manifest_path = Path(sys.argv[1])
build_dir = Path(sys.argv[2])
local = Path(sys.argv[3]) if sys.argv[3] else None
remote = sys.argv[4]
build_dir.mkdir(parents=True, exist_ok=True)
data = build_dir / 'neutral'
data.mkdir(parents=True, exist_ok=True)
manifest = json.loads(manifest_path.read_text(encoding='utf-8'))

def fetch(name):
    target = build_dir / name
    if local is not None and (local / name).is_file():
        shutil.copyfile(local / name, target)
        return target
    if not remote:
        raise SystemExit('ERROR: %s is neither in %s nor downloadable' % (name, local))
    urllib.request.urlretrieve(remote + '/' + name, target)
    return target

for entry in manifest['files']:
    if entry['group'] != 'quests':
        continue
    name = entry['name']
    packed = fetch(name)
    payload = packed.read_bytes()
    if len(payload) != entry['size'] or hashlib.sha256(payload).hexdigest() != entry['sha256']:
        packed.unlink()
        raise SystemExit('ERROR: %s does not match its manifest entry' % name)
    raw = data / name[:-3] if name.endswith('.gz') else data / name
    raw.write_bytes(gzip.decompress(payload) if name.endswith('.gz') else payload)
    if hashlib.sha256(raw.read_bytes()).hexdigest() != entry['uncompressed_sha256']:
        raise SystemExit('ERROR: %s does not unpack to the expected bytes' % name)
    print('  ok', name)
PY

python3 - "$BUILD_DIR/neutral/catalogue.json" <<'PY'
import json, sys
catalogue = json.load(open(sys.argv[1], encoding='utf-8'))
if catalogue.get('kind') != 'catalogue' or catalogue.get('schema') not in (2, 3):
    raise SystemExit('ERROR: unsupported neutral catalogue schema: %r'
                     % catalogue.get('schema'))
print('  ok neutral catalogue schema %s' % catalogue['schema'])
PY

echo "3/4 write the Lua catalogue"
rm -rf "$BUILD_DIR/lua"
(cd "$EXPORTER" && python3 -m llb.writers.lua_writer \
	--catalogue "$BUILD_DIR/neutral" --output "$BUILD_DIR/lua")

echo "4/4 install into the plugin"
mkdir -p "$TARGET"
python3 "$HERE/build_structure_index.py" "$BUILD_DIR/neutral" "$TARGET"
# Only generated files are replaced. A character's old Data/Progress.lua is
# personal and stays untouched.
for stale in "$TARGET"/Quests_*.lua "$TARGET"/Deeds_*.lua "$TARGET"/QuestDetails_*.lua; do
	[ -f "$stale" ] || continue
	if [ "$(head -1 "$stale")" != "-- Generated by Magic Quest Log; do not edit." ]; then
		echo "ERROR: refusing to replace $stale: not generated by this plugin." >&2
		exit 1
	fi
	rm -f "$stale"
done
cp "$BUILD_DIR/lua"/*.lua "$BUILD_DIR/lua/manifest.json" "$TARGET"/
python3 - "$TARGET/manifest.json" "$ROOT/plugin/MagicQuestLog/MagicQuestLog.plugin" <<'PY'
import json, re, sys
path, plugin = sys.argv[1], sys.argv[2]
manifest = json.load(open(path, encoding='utf-8'))
match = re.search(r'<Version>([^<]+)</Version>', open(plugin, encoding='utf-8').read())
if match is None:
    raise SystemExit('ERROR: no plugin version in %s' % plugin)
manifest['plugin_version'] = match.group(1).strip()
open(path, 'w', encoding='utf-8', newline='\n').write(
    json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
PY

if [ ! -x "$VENV/bin/python" ]; then
	echo "Setting up a Python environment with lupa once ($VENV)..."
	python3 -m venv "$VENV"
	"$VENV/bin/python" -m pip install --quiet --upgrade pip lupa
fi
MQL_NEUTRAL="$BUILD_DIR/neutral" "$VENV/bin/python" "$HERE/verify_catalog.py"
"$VENV/bin/python" "$HERE/test_plugin.py"

python3 - "$TARGET/manifest.json" "$BUILD_DIR/build-manifest.json" <<'PY'
import json, sys
plugin = json.load(open(sys.argv[1], encoding='utf-8'))
build = json.load(open(sys.argv[2], encoding='utf-8'))
print('published build: %s (%s)' % (build['build'], build['generated_utc']))
print('counts (from the plugin manifest):')
for locale, data in plugin['locales'].items():
    c = data['counts']
    print('  %s: %d tasks, %d deeds, %d with a target position, %d hidden'
          % (locale, c['quests'], c['deeds'], c['quests_with_targets'],
             c['quests_hidden']))
PY

if [ -z "$PLUGIN_DIR" ]; then
	echo "Installation skipped: no plugin directory given."
	exit 0
fi
if [ ! -d "$PLUGIN_DIR" ]; then
	echo "ERROR: $PLUGIN_DIR does not exist." >&2
	exit 1
fi
KEEP="$(mktemp -d)"
if [ -f "$PLUGIN_DIR/MagicQuestLog/Data/Progress.lua" ]; then
	cp "$PLUGIN_DIR/MagicQuestLog/Data/Progress.lua" "$KEEP/Progress.lua"
fi
rm -rf "$PLUGIN_DIR/MagicQuestLog"
cp -R "$ROOT/plugin/MagicQuestLog" "$PLUGIN_DIR/"
if [ -f "$KEEP/Progress.lua" ] && [ ! -f "$PLUGIN_DIR/MagicQuestLog/Data/Progress.lua" ]; then
	cp "$KEEP/Progress.lua" "$PLUGIN_DIR/MagicQuestLog/Data/Progress.lua"
fi
rm -rf "$KEEP"
echo
echo "Done. Restart the game to load the new catalogue, then /mql."
echo "(Reloading inside a running session usually fails because the catalogue is large.)"
