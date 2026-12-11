#!/usr/bin/env python3
"""From-scratch font builder for the GS55 watch face.

The pm and small bitmap fonts are generated here from segment
specifications: each glyph starts as a greyscale mask (segment
polygons from the master 90x170 starburst cell in
segment-sheet-spec.json), is composited onto transparent black
(white ink, alpha = mask), cropped to its ink box, and written out
with BMFont .fnt metrics. The time/sec fonts are NOT generated:
they are the first build's DSEG bitmap files, copied verbatim (see
the time/sec section below). The bezel labels use the watch's
built-in system font, no files.

Segment sets:
- digits use the 7-segment subset (middle = G1+G2 together)
- PM letters and the small font use 14-segment sets; the small font
  sets are Mohammed's own, from the sheet he coloured in (see
  segment-sets-final.json)
"""
from PIL import Image, ImageDraw
import json, pathlib

ROOT = pathlib.Path.home() / "workspace/garmin-watchface"
OUT = ROOT / "project/resources/fonts"
OUT.mkdir(parents=True, exist_ok=True)
spec = json.loads((ROOT / "segment-sheet-spec.json").read_text())
SEGS = spec["segments"]

DIGITS7 = {
    '0': "A B C D E F", '1': "B C", '2': "A B G1 G2 D E",
    '3': "A B G1 G2 C D", '4': "F G1 G2 B C", '5': "A F G1 G2 C D",
    '6': "A F G1 G2 E C D", '7': "A B C", '8': "A B C D E F G1 G2",
    '9': "A B C D F G1 G2",
}
PM_SETS = {'A': "A B C E F G1 G2", 'P': "A B E F G1 G2",
           'M': "F B E C I K"}
SMALL_SETS = json.loads((ROOT / "segment-sets-final.json").read_text())

def to_rgba(mask):
    """White ink on transparent black, alpha = mask (PIL text style)."""
    black = Image.new("RGBA", mask.size, (0, 0, 0, 0))
    white = Image.new("RGBA", mask.size, (255, 255, 255, 255))
    return Image.composite(white, black, mask)

def seg_mask(seg_names, ink_w, ink_h, pad=14, slant=0.0, grow=1.0,
             design_w=None):
    """Render master-cell segments into an ink box (supersampled x8 and
    box-downscaled for clean edges), centred on a padded canvas.
    - slant: italic lean applied to the polygons in master space
      (x += slant * (170 - y)); design_w is the upright design width
      the master cell maps to, while ink_w is the (wider) box the
      slanted result is allowed to occupy, so nothing is clipped.
    - grow: each polygon is scaled about its own centroid, making the
      strokes thicker (and slightly longer, like real bold segments).
    Returns (mask, cx, cy), the ink box origin on the canvas."""
    S = 8
    dw = design_w if design_w else ink_w
    sx, sy = dw / 90.0 * S, ink_h / 170.0 * S
    big = Image.new("L", (ink_w * S, ink_h * S), 0)
    d = ImageDraw.Draw(big)
    for s in seg_names:
        poly = SEGS[s]
        cx = sum(p[0] for p in poly) / len(poly)
        cy = sum(p[1] for p in poly) / len(poly)
        pts = [((cx + (p[0] - cx) * grow + slant * (170 - p[1])) * sx,
                (cy + (p[1] - cy) * grow) * sy) for p in poly]
        d.polygon(pts, fill=255)
    small = big.resize((ink_w, ink_h), Image.BOX)
    m = Image.new("L", (ink_w + 2 * pad, ink_h + 2 * pad), 0)
    m.paste(small, (pad, pad))
    return m, pad, pad

def shear(mask, k):
    """Italic slant: top of the glyph leans right by k * height.
    PIL AFFINE maps output coords to input coords; a feature at input
    (xi, yi) lands at output (xi + k*(h - yi), yi) with the data below."""
    w, h = mask.size
    return mask.transform((w, h), Image.AFFINE,
                          (1, k, -k * h, 0, 1, 0), Image.BILINEAR)

def finish(mask, cx, cy, x0, y0):
    """Crop mask to ink; return (rgba glyph, xoffset, yoffset)."""
    bbox = mask.point(lambda v: 255 if v > 16 else 0).getbbox()
    l, t, r, b = bbox
    g = mask.crop(bbox)
    return to_rgba(g), x0 + l - cx, y0 + t - cy

def seg_glyph(ch, sets, ink_w, ink_h, x0, y0, slant=0.0, grow=1.0,
              design_w=None):
    m, cx, cy = seg_mask(sets[ch].split(), ink_w, ink_h, slant=slant,
                         grow=grow, design_w=design_w)
    return finish(m, cx, cy, x0, y0)

def write_font(name, face, size, line_height, base, glyphs):
    """glyphs: list of (char, rgba, xoffset, yoffset, xadvance)."""
    x, placed = 0, []
    H = max(g.height for _, g, *_ in glyphs)
    for ch, g, xo, yo, adv in glyphs:
        placed.append((ch, g, x, xo, yo, adv))
        x += g.width + 1
    atlas = Image.new("RGBA", (x - 1, H), (0, 0, 0, 0))
    for ch, g, gx, xo, yo, adv in placed:
        atlas.paste(g, (gx, 0), g)
    atlas.save(OUT / f"{name}.png")
    lines = [
        f'info face="{face}" size={size} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0',
        f'common lineHeight={line_height} base={base} scaleW={atlas.width} scaleH={H} pages=1 packed=0 alphaChnl=0 redChnl=0 greenChnl=0 blueChnl=0',
        f'page id=0 file="{name}.png"',
        f'chars count={len(placed)}',
    ]
    for ch, g, gx, xo, yo, adv in placed:
        lines.append(f'char id={ord(ch)} x={gx} y=0 width={g.width} height={g.height} xoffset={xo} yoffset={yo} xadvance={adv} page=0 chnl=15')
    (OUT / f"{name}.fnt").write_text("\n".join(lines) + "\n")
    print("font", name, "atlas", atlas.size, "glyphs", len(placed))

# --- time / seconds fonts: DSEG7 Classic Bold (STRAIGHT), converted
# from the official TTF by make_dseg_straight.py into
# dseg-straight-fonts/, copied verbatim here. History: the first
# build's BoldItalic files were restored at Mohammed's word (2026-12-11
# 16:17 EST, "worked best", and they drew seconds fine), then he asked
# for the same digits STRAIGHT (16:22 EST) - so the italic files were
# replaced by conversions of the non-italic Bold TTF at identical
# metrics (lineHeight 48/25, advances 30/7 and 16). The italic
# originals remain preserved in first-build-fonts/.
import shutil
for _f in ("time.fnt", "time.png", "sec.fnt", "sec.png"):
    shutil.copy(ROOT / "dseg-straight-fonts" / _f, OUT / _f)
print("time/sec fonts copied from dseg-straight-fonts/")

# --- PM font: A/P/M, advance 12, ink 10x18, lineHeight 20 ---
glyphs = []
for ch in "APM":
    g, xo, yo = seg_glyph(ch, PM_SETS, 10, 18, 1, 0, grow=1.2)
    glyphs.append((ch, g, xo, yo, 12))
write_font("pm", "SegPM", 20, 20, 20, glyphs)

# --- small font: Mohammed's segment sets, 14 px tall (his call,
# 2026-12-11 16:10 EST; was 17). Ink 7x14, advance 9 (scaled
# proportionally from 9x17 / 11).
glyphs = []
for ch in list("0123456789") + list("ACDEFHIMNORSTUW") + ["%", "-", "°"]:
    g, xo, yo = seg_glyph(ch, SMALL_SETS, 7, 14, 1, 0, grow=1.2)
    glyphs.append((ch, g, xo, yo, 9))
write_font("small", "SegSmall", 14, 14, 14, glyphs)
print("all fonts built")
