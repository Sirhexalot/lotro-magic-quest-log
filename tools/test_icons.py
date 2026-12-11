#!/usr/bin/env python3
"""The shipped textures, checked as files the client can actually load.

The client paints no SVG and samples plugin textures poorly, so each texture is
built at the exact pixel size it is drawn at. This checks the part a headless
test can prove:

- every texture is an uncompressed 32-bit Targa with 8 alpha bits, the format
  the plugin ships and the client reads,
- the corner pixels are transparent, so the icon sits on the game's own
  background instead of a black box — the client only honours that alpha when
  the control is painted with BlendMode.AlphaBlend (see Texture.lua),
- the three marker forms carry the site's four state colours and its dark ring
  contour, and no two roles share a drawing,
- the two plugin marks are present at their sizes and drawn in the wordmark's
  gold (#d6b35a), and the entrance marks carry their dark outline, light face and
  gold (or grey) line in an open arch, and the .plugin file names the manager icon.

Run:  .venv/bin/python tools/test_icons.py
"""
from pathlib import Path
import re
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / 'plugin/MagicQuestLog'
RESOURCES = PLUGIN / 'Resources'
GOLD = (214, 179, 90)
OUTLINE = (11, 12, 13)
FACE = (246, 240, 224)
# The state palette of the companion site (web/gemeinsam.css): gold = open,
# blue = started, green = done, grey = not counted. Every marker texture carries
# its state's tone and the site ring's dark contour #211a12.
STATE = {'open': (240, 166, 60), 'running': (127, 166, 201),
         'done': (127, 187, 114), 'gray': (179, 182, 185)}
CONTOUR = (33, 26, 18)
MARKER_ROLES = {'giver': 24, 'marker': 26, 'stack': 26}

EXPECTED = {'pluginicon.tga': 64, 'start.tga': 24}

# The entrance mark is drawn from three masks: a dark outline, a near-white body
# and the gold line between them. It has to hold on a light Shire map and on a
# dark hall, so it is checked as a two-tone drawing, not as one flat colour.
ENTRANCE = {'size': 24, 'tones': {'outline': OUTLINE, 'face': FACE, 'gold': GOLD},
            'smallest_tone': 10, 'drawing': (18, 20)}


def header(path):
    raw = path.read_bytes()
    assert len(raw) > 18, '%s is too short for a Targa header' % path.name
    return {
        'type': raw[2],
        'width': int.from_bytes(raw[12:14], 'little'),
        'height': int.from_bytes(raw[14:16], 'little'),
        'depth': raw[16],
        'descriptor': raw[17],
    }


def main():
    textures = sorted(RESOURCES.glob('*.tga'))
    assert textures, 'no textures in %s' % RESOURCES
    for path in textures:
        head = header(path)
        assert head['type'] == 2, '%s is not uncompressed true colour' % path.name
        assert head['depth'] == 32, '%s is %d bit, not 32' % (path.name, head['depth'])
        assert head['descriptor'] == 8, '%s: alpha/descriptor byte %d, not 8' % (
            path.name, head['descriptor'])
        with Image.open(path) as image:
            image.load()
            assert image.mode == 'RGBA', '%s reads as %s' % (path.name, image.mode)
            assert image.size == (head['width'], head['height']), path.name
            width, height = image.size
            corners = [image.getpixel(corner)[3] for corner in
                       ((0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1))]
            assert corners == [0, 0, 0, 0], '%s has a painted corner: %s' % (path.name, corners)
            alpha = image.getchannel('A').getextrema()
            assert alpha[0] == 0 and alpha[1] > 200, '%s is empty or fully opaque: %s' % (
                path.name, alpha)
    print('PASS: %d textures are 32-bit Targa with alpha and transparent corners'
          % len(textures))

    for name, size in sorted(EXPECTED.items()):
        path = RESOURCES / name
        assert path.is_file(), 'missing texture ' + name
        head = header(path)
        assert (head['width'], head['height']) == (size, size), '%s is %dx%d, not %dx%d' % (
            name, head['width'], head['height'], size, size)
        with Image.open(path) as image:
            image.load()
            pixels = image.load()
            opaque = [pixels[x, y][:3] for y in range(size) for x in range(size)
                      if pixels[x, y][3] > 250]
            assert opaque, '%s has no solid pixel' % name
            wrong = [pixel for pixel in opaque if pixel != GOLD]
            assert not wrong, '%s is not drawn in the wordmark gold: %s' % (
                name, sorted(set(wrong))[:3])
    print('PASS: pluginicon.tga 64 px and start.tga 24 px, drawn in #d6b35a')

    # The map markers: three forms (ring with dot, ring with number core, doubled
    # ring) in the site's four state colours, each with the dark contour that holds
    # it on a light map. Different roles must be different drawings.
    for role, size in sorted(MARKER_ROLES.items()):
        for state, colour in sorted(STATE.items()):
            name = '%s_%s.tga' % (role, state)
            path = RESOURCES / name
            assert path.is_file(), 'missing marker texture ' + name
            head = header(path)
            assert (head['width'], head['height']) == (size, size), '%s is %dx%d, not %dx%d' % (
                name, head['width'], head['height'], size, size)
            with Image.open(path) as image:
                image.load()
                rgba = image.convert('RGBA')
                pixels = rgba.load()
                counts = {}
                for y in range(size):
                    for x in range(size):
                        if pixels[x, y][3] > 200:
                            counts[pixels[x, y][:3]] = counts.get(pixels[x, y][:3], 0) + 1
                assert counts.get(colour, 0) >= 20, '%s lacks its state colour %s: %s' % (
                    name, colour, sorted(counts, key=counts.get, reverse=True)[:3])
                assert counts.get(CONTOUR, 0) >= 20, '%s lacks the dark contour' % name
    for state in sorted(STATE):
        forms = [(RESOURCES / ('%s_%s.tga' % (role, state))).read_bytes()
                 for role in sorted(MARKER_ROLES)]
        assert len(set(forms)) == 3, 'the %s markers share one drawing' % state
    print('PASS: 12 marker textures: 3 forms x 4 state colours, each with its dark contour')

    # The entrance mark: an open arch, not a filled square, with its three tones.
    path = RESOURCES / 'entrance.tga'
    assert path.is_file(), 'missing texture entrance.tga'
    head = header(path)
    size = ENTRANCE['size']
    assert (head['width'], head['height']) == (size, size), '%s is %dx%d, not %dx%d' % (
        path.name, head['width'], head['height'], size, size)
    with Image.open(path) as image:
        image.load()
        rgba = image.convert('RGBA')
        alpha = rgba.getchannel('A')
        corners = [alpha.getpixel(corner) for corner in
                   ((0, 0), (size - 1, 0), (0, size - 1), (size - 1, size - 1))]
        assert corners == [0, 0, 0, 0], 'the entrance mark paints its corner: %s' % corners
        assert alpha.getextrema()[1] == 255, 'the entrance mark has no opaque pixel'
        solid = alpha.point(lambda value: 255 if value > 127 else 0)
        box = solid.getbbox()
        assert box is not None, 'the entrance mark is empty'
        width, height = box[2] - box[0], box[3] - box[1]
        small_w, tall_h = ENTRANCE['drawing']
        assert small_w <= width <= tall_h, 'the drawing is %d px wide' % width
        assert small_w <= height <= tall_h, 'the drawing is %d px high' % height
        assert alpha.getpixel((12, 10)) < 20, 'the archway is filled in, not open'
        pixels = rgba.load()
        counts = {}
        for y in range(size):
            for x in range(size):
                if pixels[x, y][3] > 200:
                    counts[pixels[x, y][:3]] = counts.get(pixels[x, y][:3], 0) + 1
        for name, colour in sorted(ENTRANCE['tones'].items()):
            count = counts.get(colour, 0)
            assert count >= ENTRANCE['smallest_tone'], 'the %s tone is missing (%d px): %s' % (
                name, count, sorted(counts)[:4])
        assert max(counts.values()) < size * size / 2, 'the mark is a block, not an arch'
    print('PASS: entrance.tga 24 px: open arch, dark outline, light face, gold line, transparent outside')

    # The same arch for a record that is not counted: a grey line, no gold.
    with Image.open(RESOURCES / 'entrance_gray.tga') as image:
        image.load()
        rgba = image.convert('RGBA')
        pixels = rgba.load()
        counts = {}
        for y in range(24):
            for x in range(24):
                if pixels[x, y][3] > 200:
                    counts[pixels[x, y][:3]] = counts.get(pixels[x, y][:3], 0) + 1
        assert counts.get(STATE['gray'], 0) >= 10, 'the grey arch has no grey line: %s' % (
            sorted(counts, key=counts.get, reverse=True)[:3])
        assert counts.get(GOLD, 0) == 0, 'the grey arch still carries the gold line'
        assert counts.get(FACE, 0) >= 10 and counts.get(OUTLINE, 0) >= 10, 'the grey arch lost its body'
    print('PASS: entrance_gray.tga 24 px: the same arch with the grey line of an uncounted record')

    plugin_file = PLUGIN / 'MagicQuestLog.plugin'
    text = plugin_file.read_text(encoding='utf-8')
    icon = re.search(r'<Icon>([^<]+)</Icon>', text)
    assert icon is not None, '.plugin names no icon'
    assert icon.group(1) == 'Resources/pluginicon.tga', icon.group(1)
    assert (PLUGIN / icon.group(1)).is_file(), 'the .plugin icon is missing'
    version = re.search(r'<Version>([^<]+)</Version>', text)
    assert version is not None and version.group(1) == '0.7.0', version
    print('PASS: .plugin points at Resources/pluginicon.tga, version 0.7.0')
    return 0


if __name__ == '__main__':
    sys.exit(main())
