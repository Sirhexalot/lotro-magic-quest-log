"""Render the vendored icons into LOTRO plugin textures (.tga).

Most icons come from Lucide, ISC licensed (see icon-sources/NOTICE). The plugin's
two marks (plugin manager and start icon) are the project's own book-and-quill
logo, vendored from the website as icon-sources/llb-mark.svg. Either way the shape
is kept and only recoloured and sized, because the client paints no SVG: it loads
32-bit Targa textures by plugin-relative path.

Two rules matter for how they look in the game:

* every icon is rendered at exactly the pixel size it is drawn at. The client
  samples plugin textures poorly, so shrinking a large icon produces jagged edges.
* the alpha is taken from a black stroke on white. ImageMagick's SVG renderer
  ignores transparency and always paints an opaque background, and this way both
  renderers produce the same mask.

An icon that has to stay readable on a light and on a dark background cannot be
one colour. The entrance mark is therefore drawn in three masks, painted one over
the other: a dark outline, a light body and the gold inner edge. Its tones are
the same values Theme.lua records (EdgeDark, EntranceFace, Gold).

ImageMagick is used first; a few Lucide icons contain compact arc flags
("a3 3 0 01-3-3") that its parser rejects, and those fall back to macOS Quick
Look. The fallback is the only macOS-only part.

Run:  python3 MagicQuestLog/tools/build_icons.py
"""
from pathlib import Path
import re
import shutil
import subprocess
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / 'icon-sources'
TARGET = ROOT / 'plugin/MagicQuestLog/Resources'

# file name -> (lucide slug, pixel size, stroke colour in the game)
ICONS = {
    'quests': ('scroll-text', 18, '#e8e0c8'),
    'deeds': ('trophy', 18, '#e8e0c8'),
    'search': ('search', 16, '#c8c8c8'),
    'clear': ('x', 14, '#c8c8c8'),
    'mappin': ('map-pin', 18, '#f0d18c'),
    'closed': ('chevron-right', 11, '#c8c8c8'),
    'open': ('chevron-down', 11, '#c8c8c8'),
    'todo': ('circle', 12, '#9a9a9a'),
    'done': ('circle-check', 12, '#5af05a'),
    'todobig': ('circle', 18, '#9a9a9a'),
    'donebig': ('circle-check', 18, '#5af05a'),
}

# The project's own mark, not a Lucide icon: the open journal and quill of the
# website's wordmark (web/lotro-log-book-mark.svg#marke), drawn with the stroke
# weight of the site's favicon (web/favicon.svg). Gold #d6b35a is the colour the
# wordmark is drawn in. One drawing for both sizes: at 64 px it stays clear, and
# at the start icon's 24 px the same weight reads better than a lighter one.
MARKS = {
    'start': ('llb-mark', 24, '#d6b35a'),
    'pluginicon': ('llb-mark', 64, '#d6b35a'),
}

# Marks built from several masks, painted in this order. The entrance marker has
# to hold on a light Shire map and on a dark hall: its dark outline separates it
# from the light ground, its near-white body from the dark one, and the gold line
# between them keeps the plugin's colour and gives it a shape that is not a ring.
# The drawing is 19 px wide and 20 px high inside the 24 px hit area.
LAYERED = {
    'entrance': (24, [
        ('entrance-outline', '#0b0c0d'),  # Theme.EdgeDark
        ('entrance-body', '#f6f0e0'),     # Theme.EntranceFace
        ('entrance-core', '#d6b35a'),     # Theme.Gold
    ]),
    # The same arch for a record that is not counted (chronicle, session play,
    # ruled-out alternative): the grey the site dims such rows with
    # (web/gemeinsam.css, --schwach #b3b6b9 = Theme.Weak).
    'entrance_gray': (24, [
        ('entrance-outline', '#0b0c0d'),
        ('entrance-body', '#f6f0e0'),
        ('entrance-core', '#b3b6b9'),
    ]),
}

INK = 8  # alpha above this counts as drawn, for cropping


def declare_size(text, attribute, size):
    """Set width/height on the root element, adding it where the SVG has none.

    Only the plain attribute counts: stroke-width="5.5" must not be taken for it.
    """
    pattern = r'(?<![-\w])%s="[\d.]+"' % attribute
    if re.search(pattern, text):
        return re.sub(pattern, '%s="%d"' % (attribute, size), text, count=1)
    return text.replace('<svg ', '<svg %s="%d" ' % (attribute, size), 1)


def sized_copy(name, slug, size, stroke='#000000'):
    """Black stroke on nothing, and the SVG itself declared at the target size."""
    source = SOURCES / (slug + '.svg')
    assert source.is_file(), 'missing icon source: %s' % source
    text = source.read_text(encoding='utf-8')
    assert 'currentColor' in text, 'unexpected icon: no currentColor stroke'
    text = text.replace('currentColor', stroke)
    text = declare_size(text, 'width', size)
    text = declare_size(text, 'height', size)
    copy = SOURCES / (name + '.plain.svg')
    copy.write_text(text, encoding='utf-8')
    return copy


def plain_copy(slug, size, name=None):
    """A copy of the mask SVG, declared at the target size, without recolouring.

    The layered marks carry black shapes already; only the declared size matters
    so the renderer draws at exactly the pixels the texture has.
    """
    source = SOURCES / (slug + '.svg')
    assert source.is_file(), 'missing icon source: %s' % source
    text = source.read_text(encoding='utf-8')
    text = declare_size(text, 'width', size)
    text = declare_size(text, 'height', size)
    copy = SOURCES / ((name or slug) + '.plain.svg')
    copy.write_text(text, encoding='utf-8')
    return copy


def mask_of(slug, size):
    """Alpha mask of a black-on-white SVG source."""
    svg = plain_copy(slug, size)
    try:
        mask = with_magick(svg, size)
        if mask is None:
            big = plain_copy(slug, size * 8, slug + '.big')
            try:
                mask = with_quicklook(big, size)
            finally:
                big.unlink(missing_ok=True)
    finally:
        svg.unlink(missing_ok=True)
    assert mask is not None, 'no renderer produced ' + slug
    return mask


def to_alpha(grey):
    """Black stroke on white -> opaque stroke on transparent background."""
    return grey.point(lambda value: 255 - value)


def with_magick(svg, size):
    """Alpha mask, or None when ImageMagick cannot parse this icon."""
    tga = svg.with_suffix('.magick.tga')
    try:
        subprocess.run(['magick', str(svg), '-resize', '%dx%d' % (size, size),
                        '-colorspace', 'Gray', 'tga:%s' % tga],
                       check=True, capture_output=True)
        with Image.open(tga) as image:
            image.load()
            grey = image.convert('L')
        assert grey.size == (size, size), 'renderer returned %s' % (grey.size,)
        return to_alpha(grey)
    except subprocess.CalledProcessError:
        return None
    finally:
        tga.unlink(missing_ok=True)


def with_quicklook(svg, size):
    """Alpha mask through macOS Quick Look.

    Quick Look renders at the size the SVG declares and pads the thumbnail to a
    square, so the drawn shape is cropped to its ink and only then fitted.
    """
    scratch = SOURCES / 'quicklook'
    scratch.mkdir(exist_ok=True)
    try:
        subprocess.run(['qlmanage', '-t', '-s', str(size * 8), '-o', str(scratch), str(svg)],
                       check=True, capture_output=True)
        rendered = scratch / (svg.name + '.png')
        assert rendered.is_file(), 'Quick Look produced nothing for ' + svg.name
        with Image.open(rendered) as raw:
            alpha = to_alpha(raw.convert('L'))
        ink = alpha.point(lambda value: 255 if value > INK else 0).getbbox()
        assert ink is not None, 'Quick Look drew nothing for ' + svg.name
        return alpha.crop(ink).resize((size, size), Image.LANCZOS)
    finally:
        shutil.rmtree(scratch, ignore_errors=True)


def tga32(image):
    """Uncompressed 32-bit Targa, bottom-left origin: the format the plugins ship.

    ImageMagick and Pillow both write a top-left origin flag; the client's own
    texture files use the classic bottom-left one, so it is written by hand.
    """
    width, height = image.size
    header = bytearray(18)
    header[2] = 2                       # uncompressed true colour
    header[12:14] = width.to_bytes(2, 'little')
    header[14:16] = height.to_bytes(2, 'little')
    header[16] = 32                     # bits per pixel
    header[17] = 8                      # 8 alpha bits, bottom-left origin
    body = bytearray()
    for y in range(height - 1, -1, -1):
        for x in range(width):
            red, green, blue, alpha = image.getpixel((x, y))
            body += bytes((blue, green, red, alpha))
    return bytes(header) + bytes(body)


def render(name, slug, size, colour):
    svg = sized_copy(name, slug, size)
    try:
        # Quick Look ignores currentColor and pads to square, so it gets a copy
        # declared larger and is only used when ImageMagick cannot parse the icon.
        mask = with_magick(svg, size)
        if mask is None:
            big = sized_copy(name + '.big', slug, size * 8)
            try:
                mask = with_quicklook(big, size)
            finally:
                big.unlink(missing_ok=True)
        image = Image.new('RGBA', (size, size), colour)
        image.putalpha(mask)
        solid = image.getchannel('A').getextrema()
        assert solid[1] > 200, 'icon %s stayed empty' % name
        assert solid[0] < 60, 'icon %s has no transparency' % name
        target = TARGET / (name + '.tga')
        target.write_bytes(tga32(image))
    finally:
        svg.unlink(missing_ok=True)
    return target


def render_layered(name, layers, size):
    """Paint several masks over each other: outline, body, then the core.

    Each layer is its own SVG source, so the shape of one pass can be thinner
    than the one under it. The result is one 32-bit Targa with alpha outside.
    """
    image = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    for slug, colour in layers:
        sprite = Image.new('RGBA', (size, size), colour)
        sprite.putalpha(mask_of(slug, size))
        image = Image.alpha_composite(image, sprite)
    solid = image.getchannel('A').getextrema()
    assert solid[1] > 200, 'icon %s stayed empty' % name
    assert solid[0] < 60, 'icon %s has no transparency' % name
    corners = [image.getpixel(corner)[3] for corner in
               ((0, 0), (size - 1, 0), (0, size - 1), (size - 1, size - 1))]
    assert corners == [0, 0, 0, 0], 'icon %s paints its corner' % name
    target = TARGET / (name + '.tga')
    target.write_bytes(tga32(image))
    return target


def main():
    TARGET.mkdir(parents=True, exist_ok=True)
    for name, (slug, size, colour) in sorted(ICONS.items()):
        target = render(name, slug, size, colour)
        print('%-10s %-12s %2dpx  %s' % (name, slug, size, target.name))
    for name, (slug, size, colour) in sorted(MARKS.items()):
        target = render(name, slug, size, colour)
        print('%-10s %-12s %2dpx  %s' % (name, slug, size, target.name))
    for name, (size, layers) in sorted(LAYERED.items()):
        target = render_layered(name, layers, size)
        print('%-10s %-12s %2dpx  %s' % (name, '+'.join(slug.split('-')[1] for slug, _ in layers),
                                         size, target.name))
    return 0


if __name__ == '__main__':
    sys.exit(main())
