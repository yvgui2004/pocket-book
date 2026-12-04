"""Generate Pocket Book launcher icons from one drawing.

Run from the repo root: python tools/make_icons.py
Requires Pillow. The source of truth is the drawing below; re-run after edits.
"""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"

INK = (31, 58, 95, 255)       # #1F3A5F deep ink blue
PAPER = (247, 244, 236, 255)  # #F7F4EC warm paper
RULE = (179, 38, 30, 255)     # #B3261E ledger red
LINE = (38, 50, 56, 255)      # #263238 soft ink
WHITE = (255, 255, 255, 255)

LEGACY_SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
FG_SIZES = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}


def draw_page(draw: ImageDraw.ImageDraw, box, radius, rule_w, line_h):
    x0, y0, x1, y1 = box
    draw.rounded_rectangle(box, radius=radius, fill=PAPER)
    rule_x = x0 + (x1 - x0) * 0.20
    draw.rounded_rectangle(
        (rule_x - rule_w / 2, y0 + (y1 - y0) * 0.12,
         rule_x + rule_w / 2, y1 - (y1 - y0) * 0.12),
        radius=rule_w / 2,
        fill=RULE,
    )
    line_x = x0 + (x1 - x0) * 0.34
    widths = [0.58, 0.50, 0.42]
    for i, w in enumerate(widths):
        y = y0 + (y1 - y0) * (0.25 + i * 0.24)
        draw.rounded_rectangle(
            (line_x, y, line_x + (x1 - x0) * w, y + line_h),
            radius=line_h / 2,
            fill=LINE,
        )


def legacy_master() -> Image.Image:
    img = Image.new("RGBA", (1024, 1024), INK)
    draw = ImageDraw.Draw(img)
    draw_page(draw, (152, 132, 872, 892), 96, 18, 36)
    return img


def foreground_master() -> Image.Image:
    img = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    # Keep the whole mark inside the 66/108 adaptive safe zone.
    draw_page(draw, (76, 76, 356, 356), 40, 7, 14)
    return img


def monochrome_master() -> Image.Image:
    mask = Image.new("L", (432, 432), 0)
    draw = ImageDraw.Draw(mask)
    x0, y0, x1, y1 = 76, 76, 356, 356
    draw.rounded_rectangle((x0, y0, x1, y1), radius=40, fill=255)
    rule_x = x0 + (x1 - x0) * 0.20
    draw.rounded_rectangle(
        (rule_x - 4, y0 + 34, rule_x + 4, y1 - 34),
        radius=4,
        fill=0,
    )
    line_x = x0 + (x1 - x0) * 0.34
    for i, w in enumerate([0.58, 0.50, 0.42]):
        y = y0 + (y1 - y0) * (0.25 + i * 0.24)
        draw.rounded_rectangle(
            (line_x, y, line_x + (x1 - x0) * w, y + 14),
            radius=7,
            fill=0,
        )
    return Image.merge("RGBA", (Image.new("L", mask.size, 255),) * 3 + (mask,))


def save_resized(src: Image.Image, dest: Path, size: int, *, round_mask=False):
    img = src.resize((size, size), Image.Resampling.LANCZOS)
    if round_mask:
        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).ellipse((0, 0, size - 1, size - 1), fill=255)
        img = img.copy()
        img.putalpha(mask)
    dest.parent.mkdir(parents=True, exist_ok=True)
    img.save(dest, optimize=True)


def main():
    legacy = legacy_master()
    fg = foreground_master()
    mono = monochrome_master()

    for density, size in LEGACY_SIZES.items():
        base = RES / f"mipmap-{density}"
        save_resized(legacy, base / "ic_launcher.png", size)
        save_resized(legacy, base / "ic_launcher_round.png", size, round_mask=True)

    for density, size in FG_SIZES.items():
        save_resized(fg, RES / f"mipmap-{density}" / "ic_launcher_foreground.png", size)
        save_resized(
            mono,
            RES / f"drawable-{density}" / "ic_launcher_monochrome.png",
            size,
        )

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    adaptive = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
"""
    (anydpi / "ic_launcher.xml").write_text(adaptive, encoding="utf-8")
    (anydpi / "ic_launcher_round.xml").write_text(adaptive, encoding="utf-8")

    values = RES / "values"
    values.mkdir(parents=True, exist_ok=True)
    (values / "colors.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#1F3A5F</color>
</resources>
""",
        encoding="utf-8",
    )
    print("icons written to", RES)


if __name__ == "__main__":
    main()
