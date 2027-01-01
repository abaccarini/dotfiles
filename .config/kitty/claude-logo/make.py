"""Makes claude-logo.ttf: the Claude logo, followed by the frames of its animation.

In the animation each arm of the logo grows and shrinks at its own rate. To change it, edit the
values below and run this with a Python that has fontTools, then restart kitty:

    python3 make.py
"""

import math
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

SOURCE = "/Applications/kitty.app/Contents/Resources/kitty/fonts/SymbolsNerdFontMono-Regular.ttf"
LOGO = 0xEC82
OUTPUT = Path(__file__).resolve().with_name("claude-logo.ttf")
# The first character is the logo, and the frames follow it. load.py and tab_bar.py rely on this.
FIRST = 0xFC000
FRAMES = 80
SHORTEST = 0.4  # of an arm's full length
# How often each arm grows and shrinks while the frames play once, and where in that it starts.
# Arms with the same rate start a third apart, so the logo as a whole keeps its size.
ARMS = [(4, 0), (5, 2), (3, 1), (4, 2), (5, 1), (2, 1)]
ARMS += [(3, 2), (5, 0), (2, 2), (4, 1), (3, 0), (2, 0)]
TIP = 90  # the length of an arm's round end, which keeps its shape


def main() -> None:
    source = TTFont(SOURCE)
    logo = source["glyf"][source.getBestCmap()[LOGO]]
    points = [(float(x), float(y)) for x, y in logo.coordinates]
    center = _center(points)
    arms = _arms(points, center)
    assert len(arms) == len(ARMS), f"the logo has {len(arms)} arms"

    glyphs = [_glyph(points, logo.flags, points)]
    for frame in range(FRAMES):
        moved = list(points)
        for (rate, start), arm in zip(ARMS, arms):
            turn = rate * frame / FRAMES + start / 3
            length = 1 - (1 - SHORTEST) * (1 - math.cos(2 * math.pi * turn)) / 2
            for i, x, y, along, base, full in arm:
                tip = base + full - TIP
                if along > tip:
                    shift = (length - 1) * full
                else:
                    shift = (along - base) * (length - 1) * full / (full - TIP)
                moved[i] = (points[i][0] + x * shift, points[i][1] + y * shift)
        glyphs.append(_glyph(moved, logo.flags, points))
    _save(glyphs, source["head"].unitsPerEm)


def _center(points):
    """The center of the logo's area."""
    area = cx = cy = 0.0
    for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
        cross = x0 * y1 - x1 * y0
        area += cross / 2
        cx += (x0 + x1) * cross / 6
        cy += (y0 + y1) * cross / 6
    return cx / area, cy / area


def _arms(points, center):
    """For each arm the points to move: index, direction, distance along it, and the arm's ends."""
    size = len(points)
    far = [math.dist(p, center) for p in points]
    starts = [i for i in range(size) if far[i] > 520 >= far[i - 1]]
    runs = []
    for start in starts:
        end = start
        while far[(end + 1) % size] > 520:
            end += 1
        runs.append((start, end))
    valleys = []
    for (_, end), (start, _) in zip(runs, runs[1:] + [(runs[0][0] + size, 0)]):
        valleys.append(min(range(end + 1, start), key=lambda i: far[i % size]))
    arms = []
    for k, (start, end) in enumerate(runs):
        before, after = valleys[k - 1] - (size if k == 0 else 0), valleys[k]
        longest = max(far[i % size] for i in range(start, end + 1))
        outer = [points[i % size] for i in range(start, end + 1) if far[i % size] > 0.93 * longest]
        x = sum(p[0] for p in outer) / len(outer) - center[0]
        y = sum(p[1] for p in outer) / len(outer) - center[1]
        x, y = x / math.hypot(x, y), y / math.hypot(x, y)

        def along(i):
            return (points[i % size][0] - center[0]) * x + (points[i % size][1] - center[1]) * y

        base = max(along(before), along(after))
        full = max(along(i) for i in range(start, end + 1)) - base
        arms.append([(i % size, x, y, along(i), base, full) for i in range(before + 1, after) if along(i) > base])
    return arms


def _glyph(points, flags, box):
    pen = TTGlyphPen(None)
    first = next(i for i in range(len(points)) if flags[i] & 1)
    order = [(first + i) % len(points) for i in range(len(points))]
    pen.moveTo(points[first])
    curve = []
    for i in order[1:] + [first]:
        curve.append(points[i])
        if flags[i] & 1:
            pen.lineTo(curve[0]) if len(curve) == 1 else pen.qCurveTo(*curve)
            curve = []
    pen.closePath()
    # kitty sizes and centers an icon by its outline's box. Two invisible corners keep that the same.
    for corner in (min(x for x, _ in box), min(y for _, y in box)), (max(x for x, _ in box), max(y for _, y in box)):
        pen.moveTo(corner)
        pen.lineTo(corner)
        pen.closePath()
    return pen.glyph()


def _save(glyphs, units_per_em):
    names = [".notdef"] + [f"logo{i}" for i in range(len(glyphs))]
    font = FontBuilder(units_per_em, isTTF=True)
    font.setupGlyphOrder(names)
    font.setupCharacterMap({FIRST + i: name for i, name in enumerate(names[1:])})
    font.setupGlyf(dict(zip(names, [TTGlyphPen(None).glyph()] + glyphs)))
    font.setupHorizontalMetrics({name: (units_per_em, 0) for name in names})
    font.setupHorizontalHeader(ascent=1638, descent=-410)
    font.setupOS2(sTypoAscender=1638, sTypoDescender=-410, usWinAscent=1638, usWinDescent=410)
    font.setupNameTable(
        {
            "copyright": "Based on the Claude logo in Codicons by Microsoft (CC BY 4.0), as in Nerd Fonts.",
            "familyName": "Claude Logo",
            "styleName": "Regular",
            "uniqueFontIdentifier": "ClaudeLogo-Regular",
            "fullName": "Claude Logo",
            "psName": "ClaudeLogo-Regular",
            "version": "Version 1.0",
        }
    )
    font.setupPost()
    font.font["head"].created = font.font["head"].modified = 3881606400  # the same file every time
    font.font.recalcTimestamp = False
    font.save(OUTPUT)
    print(f"{OUTPUT}: {len(glyphs)} characters from U+{FIRST:X}")


if __name__ == "__main__":
    main()
