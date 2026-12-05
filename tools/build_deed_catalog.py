#!/usr/bin/env python3
"""Shared deed catalog generator for the plugin and the website.

Reads our own DAT export and writes the Deeds_*.lua files (plus the manifest)
into the given output directory. The quests are processed as well because a
deed's "where its quests happen" hints come from them, but only the deed files
are written. The plugin and the website both call this one entry point, so the
deed mapping, the duplicate replacements and the filters cannot drift apart.

    python3 tools/build_deed_catalog.py --output ~/.cache/llb-php/deed-catalog
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

HIER = Path(__file__).resolve().parent
sys.path.insert(0, str(HIER))
from build_catalog_from_export import build  # noqa: E402

HAUS = Path.home()
# The DAT export lives next to the repositories now; iCloud stays the archive.
# MQL_DATA points at a different copy (e.g. a fresh export) without editing code.
DATA = Path(os.environ.get('MQL_DATA', HAUS / 'Developer/Lotro/lotro-data'))
EXPORT = DATA / 'full-dat-en-de-fr-2026-11-03'
LORE = HAUS / 'Applications/LOTRO-Companion-Test/LotRO Companion/app/data/lore'
MOORMAP = DATA / 'moormap/Defaults.lua'


def neueste_rewards(export: Path) -> Path | None:
    # The base export is the catalog's reference. `rewards-stats-*` adds stat
    # fields, four extra frames and four other German item names; taking it
    # silently would change the catalogue against the frozen reference.
    kandidaten = sorted(path for path in export.parent.glob('rewards-*/rewards.json')
                        if 'rewards-stats-' not in str(path))
    return kandidaten[-1] if kandidaten else None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--export', type=Path, default=EXPORT)
    parser.add_argument('--enums', type=Path, default=None)
    parser.add_argument('--lore', type=Path, default=LORE)
    parser.add_argument('--moormap', type=Path, default=MOORMAP)
    parser.add_argument('--landblocks', type=Path, default=None)
    parser.add_argument('--npcs', type=Path, default=None)
    parser.add_argument('--did-positions', type=Path, default=None)
    parser.add_argument('--placed-entities', type=Path, default=None)
    parser.add_argument('--rewards', type=Path, default=None)
    parser.add_argument('--overrides', type=Path, default=HIER / 'overrides.json')
    args = parser.parse_args()

    export = args.export
    if not export.is_dir():
        raise SystemExit('export missing: %s' % export)
    enums = args.enums or export.parent / 'enums/enum-names.json'
    landblocks = args.landblocks or (args.lore / 'landblocks.xml')
    npcs = args.npcs or export.parent / 'npcs-2026-11-03'
    did = args.did_positions or export.parent / 'did-positions-2026-11-03/positions.jsonl'
    placed = args.placed_entities or export.parent / 'placed-2026-11-03/raw.jsonl'
    rewards = args.rewards or neueste_rewards(export)

    overrides = json.loads(args.overrides.read_text(encoding='utf-8')) if args.overrides.is_file() else {}
    args.output.mkdir(parents=True, exist_ok=True)
    report = build(
        export, enums, args.output,
        args.moormap if args.moormap and args.moormap.is_file() else None,
        overrides,
        landblocks if landblocks.is_file() else None,
        npcs if npcs.is_dir() else None,
        did if did.is_file() else None,
        args.lore if args.lore.is_dir() else None,
        placed if placed.is_file() else None,
        rewards if rewards and rewards.is_file() else None,
        only='deeds',
        catalogue_dir=args.output,
        write_lua_files=False,
    )
    print('catalogue: %s' % (args.output / 'catalogue.json'))
    for locale, data in report['locales'].items():
        print('  %s: %d deeds' % (locale, data['counts']['deeds']))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
