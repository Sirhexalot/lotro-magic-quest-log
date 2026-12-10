#!/usr/bin/env python3
"""The shipped textures, checked as files the client can actually load.

The client paints no SVG and samples plugin textures poorly, so each texture is
built at the exact pixel size it is drawn at. This checks the part a headless
test can prove:

- every texture is an uncompressed 32-bit Targa with 8 alpha bits, the format
  the plugin ships and the client reads,
- the corner pixels are transparent, so the icon sits on the game's own
  background instead of a black box,
- the two plugin marks are present at their sizes and drawn in the wordmark's
  gold (#d6b35a), and the .plugin file names the manager icon.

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

EXPECTED = {'pluginicon.tga': 64, 'start.tga': 24}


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
