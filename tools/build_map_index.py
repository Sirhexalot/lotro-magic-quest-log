"""Write Data/MapIndex.lua: texture and frame of every game map.

Source is the neutral map definitions the client's own UI layout produced
(``lotro-data/map-definitions.json``, read through ``tools/game_maps.py``), not
MoorMap. Only the image resource id is what both tables share, and that is all
the map window needs: the client loads the map texture under that id.

Frames become MoorMap's linear form, so a position maps straight to a pixel:

    X = lon * hf + ho      (rightwards, 0 … width)
    Y = lat * vf + vo      (downwards, 0 … height)

``hf``/``ho`` are MoorMap's HFactor/HOffset, ``vf``/``vo`` its VFactor/VOffset.
For a world map they derive from its frame and factor; for the Eriador overview
(no world frame in the source) ``game_maps.py`` fits the frame from the links to
its child maps, exactly as the catalogue does when it attributes a position.

The output is deterministic: sorted by map id, no build date. Data/manifest.json
is left alone; this is not one of the catalogues from rebuild-from-catalogue.
"""
from __future__ import annotations

import argparse
import hashlib
import html
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import game_maps  # noqa: E402

ROOT = HERE.parent
DEFAULT_OUT = ROOT / 'plugin' / 'MagicQuestLog' / 'Data' / 'MapIndex.lua'


def lua_string(value) -> str:
    text = str(value)
    text = text.replace('\\', '\\\\').replace('"', '\\"')
    return '"%s"' % text.replace('\n', '\\n').replace('\r', '\\r')


def number(value: float) -> str:
    """Fixed precision, no trailing zeros, never -0: deterministic across Python."""
    text = ('%.4f' % value).rstrip('0').rstrip('.')
    return '0' if text in ('-0', '') else text


def display_name(value) -> str:
    text = game_maps.clean_name(html.unescape(value or '').replace('\\q', '"'))
    return text


def entries(map_file=None):
    """The map table in id order, each row already reduced to the fields we ship."""
    path = pathlib.Path(map_file or game_maps.DEFAULT_MAPS)
    raw = {item['id']: item for item in
           json.loads(path.read_text(encoding='utf-8'))['maps']}
    maps = game_maps.GameMaps(map_file=path)
    rows = []
    for ident in sorted(maps.maps):
        entry = maps.maps[ident]
        names = entry.get('namen') or {}
        translated = [display_name(names.get('de')), display_name(names.get('en')),
                      display_name(names.get('fr'))]
        # A missing translation falls back to the one that exists, never to an
        # empty title. Maps the game data itself leaves unnamed keep three empty
        # names; the window then says "unnamed map" instead of inventing one.
        existing = next((name for name in translated if name), '')
        translated = [name or existing for name in translated]
        row = {
            'key': ident,
            'image': entry['image'],
            'names': translated,
            'width': raw[ident]['width'],
            'height': raw[ident]['height'],
            'parent': entry['parent'] or 0,
            'region': entry['region'],
            'frame': False,
        }
        if entry.get('bounds'):
            west, east = entry['west'], entry['east']
            south, north = entry['south'], entry['north']
            if east > west and north > south:
                width, height = raw[ident]['width'], raw[ident]['height']
                hf = width / (east - west)
                vf = -height / (north - south)
                row.update(frame=True, hf=hf, ho=-west * hf, vf=vf, vo=north * -vf)
        rows.append(row)
    return rows


INTERIOR_LIMIT = 25.0


def interiors(map_file=None):
    """The rooms and caves: name and frame, no texture.

    A point on one of these boxes is no landscape place: the room's own
    coordinate is all the game gives, so the marker stands for the entrance and
    the window says that the target lies inside. Interiors larger than a room or
    cave are left out (``game_maps.interior_at`` uses the same limit), so an
    oversized frame cannot swallow a landscape point. The client's dungeon-door
    links are not read: they name entrances in another coordinate space and do
    not sit near the room's own frame.
    """
    path = pathlib.Path(map_file or game_maps.DEFAULT_MAPS)
    raw = json.loads(path.read_text(encoding='utf-8'))['interiors']
    rows = []
    for item in sorted(raw, key=lambda entry: entry['id']):
        west, south, east, north = item['west'], item['south'], item['east'], item['north']
        if east <= west or north <= south:
            continue
        if east - west > INTERIOR_LIMIT or north - south > INTERIOR_LIMIT:
            continue
        names = item.get('name') or {}
        translated = [display_name(names.get('de')), display_name(names.get('en')),
                      display_name(names.get('fr'))]
        existing = next((name for name in translated if name), '')
        rows.append({
            'key': item['id'],
            'names': [name or existing for name in translated],
            'west': west, 'south': south, 'east': east, 'north': north,
        })
    return rows


def source_hash(map_file=None) -> str:
    path = pathlib.Path(map_file or game_maps.DEFAULT_MAPS)
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(map_file=None) -> str:
    rows = entries(map_file)
    rooms = interiors(map_file)
    usable = sum(1 for row in rows if row['frame'])
    lines = [
        '-- Map index for the map window: texture and frame of every game map.',
        '-- Generated by tools/build_map_index.py; do not edit.',
        '-- Source: lotro-data/map-definitions.json (sha256 %s).' % source_hash(map_file),
        '-- %d maps, %d with a frame that places points; f=1 marks those.' % (len(rows), usable),
        '-- X = lon * hf + ho, Y = lat * vf + vo; X rightwards, Y downwards, image pixels.',
        '-- The Eriador overview frame is fitted from its child links by tools/game_maps.py;',
        '-- the other overviews carry only image and name (f=0), like Middle-earth itself.',
        '-- %d interiors (inns, caves, dungeons, rooms) follow as name and frame only:' % len(rooms),
        '-- a point inside one is no landscape place, so the map marks its entrance.',
        'MagicQuestLog = MagicQuestLog or {};',
        'MagicQuestLog.Data = MagicQuestLog.Data or {};',
        'MagicQuestLog.Data.mapIndex = {',
    ]
    for row in rows:
        fields = [
            'im=0x%08X' % row['image'],
            'imd=%d' % row['image'],
            'n={%s}' % ','.join(lua_string(name) for name in row['names']),
            'w=%d' % row['width'],
            'h=%d' % row['height'],
            'p=%d' % row['parent'],
            'r=%d' % row['region'],
            'f=%d' % (1 if row['frame'] else 0),
        ]
        if row['frame']:
            fields.extend([
                'hf=%s' % number(row['hf']),
                'ho=%s' % number(row['ho']),
                'vf=%s' % number(row['vf']),
                'vo=%s' % number(row['vo']),
            ])
        lines.append('\t[%d]={%s};' % (row['key'], ','.join(fields)))
    lines.append('};')
    lines.append('MagicQuestLog.Data.mapInteriors = {')
    for row in rooms:
        fields = [
            'nm={%s}' % ','.join(lua_string(name) for name in row['names']),
            'w=%s' % number(row['west']),
            's=%s' % number(row['south']),
            'e=%s' % number(row['east']),
            'n=%s' % number(row['north']),
        ]
        lines.append('\t[%d]={%s};' % (row['key'], ','.join(fields)))
    lines.append('};')
    lines.append('')
    return '\n'.join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--out', type=pathlib.Path, default=DEFAULT_OUT,
                        help='target file (default: %(default)s)')
    parser.add_argument('--map', type=pathlib.Path, default=None,
                        help='map-definitions.json (default: MQL_MAP_DATA or ~/Developer/Lotro/lotro-data)')
    args = parser.parse_args(argv)
    text = build(args.map)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(text, encoding='utf-8')
    usable = text.count(',f=1,')
    until = text.index('\nMagicQuestLog.Data.mapInteriors = {')
    rows = len([line for line in text[:until].splitlines() if line.startswith('\t[')])
    rooms = len([line for line in text[until:].splitlines() if line.startswith('\t[')])
    print('%s: %d maps, %d with a frame, %d interiors, %d bytes'
          % (args.out, rows, usable, rooms, len(text.encode('utf-8'))))
    return 0


if __name__ == '__main__':
    sys.exit(main())
