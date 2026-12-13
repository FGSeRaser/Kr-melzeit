"""Zeichnet das App-Icon von Krümelzeit (Mond + Sterne) in allen Android-Größen."""
import math
import os
import sys

import cairocffi as cairo

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons")
SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def star(ctx, cx, cy, r, color):
    ctx.save()
    ctx.set_source_rgba(*color)
    ctx.move_to(cx, cy - r)
    for i in range(1, 10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        ctx.line_to(cx + rr * math.cos(a), cy + rr * math.sin(a))
    ctx.close_path()
    ctx.fill()
    ctx.restore()


def moon(ctx, s, color):
    """Mondsichel: großer Kreis minus versetzter Kreis."""
    ctx.save()
    ctx.push_group()
    cx, cy, r = s * 0.46, s * 0.54, s * 0.27
    ctx.set_source_rgba(*color)
    ctx.arc(cx, cy, r, 0, 2 * math.pi)
    ctx.fill()
    ctx.set_operator(cairo.OPERATOR_DEST_OUT)
    ctx.set_source_rgba(0, 0, 0, 1)
    ctx.arc(cx + r * 0.55, cy - r * 0.38, r * 0.86, 0, 2 * math.pi)
    ctx.fill()
    ctx.pop_group_to_source()
    ctx.paint()
    ctx.restore()


def launcher(size):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surf)
    s = size
    rad = s * 0.22
    ctx.new_sub_path()
    ctx.arc(s - rad, rad, rad, -math.pi / 2, 0)
    ctx.arc(s - rad, s - rad, rad, 0, math.pi / 2)
    ctx.arc(rad, s - rad, rad, math.pi / 2, math.pi)
    ctx.arc(rad, rad, rad, math.pi, 3 * math.pi / 2)
    ctx.close_path()
    g = cairo.LinearGradient(0, 0, s, s)
    g.add_color_stop_rgb(0, 0xF9 / 255, 0xC4 / 255, 0xA8 / 255)
    g.add_color_stop_rgb(1, 0xE8 / 255, 0x82 / 255, 0x6A / 255)
    ctx.set_source(g)
    ctx.fill()
    moon(ctx, s, (1, 1, 1, 1))
    star(ctx, s * 0.72, s * 0.30, s * 0.085, (1, 0.84, 0.45, 1))
    star(ctx, s * 0.78, s * 0.58, s * 0.05, (1, 1, 1, 0.9))
    star(ctx, s * 0.25, s * 0.24, s * 0.04, (1, 1, 1, 0.85))
    return surf


def status(size):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surf)
    moon(ctx, size, (1, 1, 1, 1))
    star(ctx, size * 0.74, size * 0.28, size * 0.11, (1, 1, 1, 1))
    return surf


def main():
    for name, px in SIZES.items():
        d = os.path.join(OUT, f"mipmap-{name}")
        os.makedirs(d, exist_ok=True)
        launcher(px).write_to_png(os.path.join(d, "ic_launcher.png"))
        d2 = os.path.join(OUT, f"drawable-{name}")
        os.makedirs(d2, exist_ok=True)
        status(px // 2).write_to_png(os.path.join(d2, "ic_stat_baby.png"))
    launcher(512).write_to_png(os.path.join(OUT, "icon_512.png"))
    print("Icons erzeugt in", OUT)


if __name__ == "__main__":
    sys.exit(main())
