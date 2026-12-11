"""Draw the map markers into 32-bit Targa textures the client can blend.

The companion site draws its markers with CSS, not with textures (web/style.css
`.punkt` and `.schritt`): a filled dot for a quest giver, a ring with the step
number for an objective, a wider ring with a count for a stack. Only the *map
images* come from the client's DAT archives (dat/MapExport.java, hole_karten.py);
the plugin loads the same maps by resource id.

So the shapes here are the project's own, but they follow the site's geometry and
palette:

* the ring is a 3 px band with a 2 px near-black contour, the site's
  `border: 3px solid ...; box-shadow: 0 0 0 2px #211a12`
  (web/style.css, `.schritt`),
* the band carries the *state* colour of the site's dots
  (web/gemeinsam.css: --offen #f0a63c, --laufend #7fa6c9, --fertig #7fbb72,
  --schwach #b3b6b9),
* the role is the form: a dot inside the ring for a quest giver, a ring with a
  number for an objective, a doubled ring with a count for a stack.

Every texture is drawn at the exact pixel size the client shows (26 px for a ring,
24 px for the giver and the entrance arch), because the client samples plugin
textures poorly. The alpha channel is real: the client draws a control's
background image with BlendMode.Normal by default, which ignores alpha, so
Map.lua now paints these with BlendMode.AlphaBlend (see Texture.lua).

Run:  .venv/bin/python tools/build_markers.py
"""
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_icons import tga32  # noqa: E402  (same Targa writer, same header)

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / 'plugin/MagicQuestLog/Resources'

# The site's state palette. Names and values are copied, never re-invented:
# web/gemeinsam.css lines 77-79 (dark theme) and 65 (--schwach, the dim tone).
STATE = {
    'open': (240, 166, 60),     # --offen  #f0a63c
    'running': (127, 166, 201),  # --laufend #7fa6c9
    'done': (127, 187, 114),    # --fertig  #7fbb72
    'gray': (179, 182, 185),    # --schwach #b3b6b9
}
CONTOUR = (33, 26, 18)   # #211a12, the site ring's shadow
FACE = (246, 240, 224)   # #f6f0e0, Theme.EntranceFace (light number on the core)

GIVER = 24
MARKER = 26
SUPERSAMPLE = 8


def disc(draw, radius, colour, centre, scale):
    """A filled circle, coordinates in texture pixels."""
    r = radius * scale
    c = centre * scale
    draw.ellipse((c - r, c - r, c + r, c + r), fill=colour)


def layered(size, layers):
    """Paint discs from the largest to the smallest, then resample once.

    Supersampling is what gives the 2 px contour a clean edge: a 26 px ring drawn
    directly would be one hard pixel wide and jagged on the map.
    """
    scale = SUPERSAMPLE
    canvas = Image.new('RGBA', (size * scale, size * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    centre = size / 2
    for radius, colour in layers:
        disc(draw, radius, colour, centre, scale)
    small = canvas.resize((size, size), Image.BOX)
    corners = [small.getpixel(corner)[3] for corner in
               ((0, 0), (size - 1, 0), (0, size - 1), (size - 1, size - 1))]
    assert corners == [0, 0, 0, 0], 'a %d px marker paints its corner: %s' % (size, corners)
    solid = small.getchannel('A').getextrema()
    assert solid[1] > 200 and solid[0] == 0, 'a marker is empty or opaque: %s' % (solid,)
    return small


def roles(size, colour):
    """The three ring forms of one state, as layer stacks."""
    if size == GIVER:
        # A quest giver: ring with a filled dot, the site's `.punkt` inside a rim.
        return {'giver': [(11.4, CONTOUR), (9.6, colour), (6.6, CONTOUR), (3.8, colour)]}
    # A target: a 3 px state band around a dark core that carries the step number.
    target = [(12.4, CONTOUR), (10.4, colour), (7.0, CONTOUR)]
    # A stack: the same ring doubled, so it never reads as a single step. The
    # count sits in the dark core.
    stack = [(12.4, CONTOUR), (10.4, colour), (8.8, CONTOUR), (7.6, colour), (6.0, CONTOUR)]
    return {'marker': target, 'stack': stack}


def main():
    TARGET.mkdir(parents=True, exist_ok=True)
    written = []
    for state, colour in sorted(STATE.items()):
        for size, forms in ((GIVER, roles(GIVER, colour)), (MARKER, roles(MARKER, colour))):
            for role, layers in sorted(forms.items()):
                image = layered(size, layers)
                name = '%s_%s.tga' % (role, state)
                (TARGET / name).write_bytes(tga32(image))
                written.append((name, size))
    for name, size in written:
        print('%-18s %2dpx  %s' % (name, size, 'ring with dot' if name.startswith('giver')
                                   else 'doubled ring' if name.startswith('stack')
                                   else 'ring with number'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
