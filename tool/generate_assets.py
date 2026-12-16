#!/usr/bin/env python3
"""Generate Coser brand assets:
1. App icon (white background, red globe outline with simplified continents, central red medical cross)
   for Android adaptive/legacy icons and iOS AppIcon.appiconset.
2. Stylized linguist launch illustration (original stylized artwork, subtle wink, navy/red/white palette)
   for in-app splash and native launch screens.
"""

import json
import math
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

RED = (211, 47, 47, 255)        # #D32F2F emergency red
NAVY = (15, 30, 54, 255)        # #0F1E36 dark navy
NAVY_MID = (32, 56, 94, 255)
WARM_SKIN = (245, 224, 206, 255)
SKIN_SHADE = (228, 198, 174, 255)
HAIR_SILVER = (218, 224, 232, 255)
WHITE = (255, 255, 255, 255)
OFF_WHITE = (248, 250, 252, 255)
TEAL = (13, 115, 119, 255)
TRANSPARENT = (0, 0, 0, 0)


def draw_coser_icon(size: int, padding_ratio: float = 0.08, transparent_bg: bool = False) -> Image.Image:
    """Render high-res supersampled Coser icon: red globe outline + simplified continents + central red cross."""
    scale = 4
    s = size * scale
    bg = TRANSPARENT if transparent_bg else WHITE
    img = Image.new("RGBA", (s, s), bg)
    draw = ImageDraw.Draw(img)

    cx = s / 2.0
    cy = s / 2.0
    r = s * (0.5 - padding_ratio)
    stroke = max(3, int(round(r * 0.082)))
    thin_stroke = max(2, int(round(r * 0.045)))

    # Subtle latitude/longitude grid lines inside globe (clipped visually by circle)
    # Equator & two parallels
    for dy_ratio in (-0.42, 0.42):
        y = cy + r * dy_ratio
        half_w = math.sqrt(max(0.0, r * r - (r * dy_ratio) ** 2))
        draw.line([(cx - half_w + stroke * 0.5, y), (cx + half_w - stroke * 0.5, y)], fill=RED, width=thin_stroke)

    # Two meridian arcs (left and right ellipses)
    for rx_ratio in (0.48,):
        rx = r * rx_ratio
        draw.arc(
            [cx - rx, cy - r, cx + rx, cy + r],
            start=0,
            end=360,
            fill=RED,
            width=thin_stroke,
        )

    # Simplified continent outlines in red (clean bold shapes that survive 48px)
    # Americas (left)
    americas = [
        (cx - r * 0.62, cy - r * 0.48),
        (cx - r * 0.34, cy - r * 0.56),
        (cx - r * 0.28, cy - r * 0.28),
        (cx - r * 0.44, cy - r * 0.08),
        (cx - r * 0.36, cy + r * 0.20),
        (cx - r * 0.44, cy + r * 0.56),
        (cx - r * 0.60, cy + r * 0.34),
        (cx - r * 0.54, cy + r * 0.06),
        (cx - r * 0.68, cy - r * 0.20),
    ]
    draw.polygon(americas, outline=RED, fill=None)
    # Make continent outline bold
    for i in range(len(americas)):
        p1 = americas[i]
        p2 = americas[(i + 1) % len(americas)]
        draw.line([p1, p2], fill=RED, width=thin_stroke)

    # Europe / Africa / Asia simplified silhouette (right)
    eurasia_africa = [
        (cx + r * 0.14, cy - r * 0.60),
        (cx + r * 0.54, cy - r * 0.54),
        (cx + r * 0.72, cy - r * 0.18),
        (cx + r * 0.52, cy + r * 0.04),
        (cx + r * 0.42, cy + r * 0.50),
        (cx + r * 0.22, cy + r * 0.56),
        (cx + r * 0.16, cy + r * 0.18),
        (cx + r * 0.26, cy - r * 0.06),
        (cx + r * 0.12, cy - r * 0.28),
    ]
    for i in range(len(eurasia_africa)):
        p1 = eurasia_africa[i]
        p2 = eurasia_africa[(i + 1) % len(eurasia_africa)]
        draw.line([p1, p2], fill=RED, width=thin_stroke)

    # Outer globe circle outline (bold red)
    draw.ellipse(
        [cx - r, cy - r, cx + r, cy + r],
        outline=RED,
        width=stroke,
    )

    # Central prominent red medical cross with clean white halo for high contrast at 48px
    arm_len = r * 0.56
    arm_thick = r * 0.24
    halo = r * 0.075
    corner_r = int(round(arm_thick * 0.18))

    # White halo behind cross
    draw.rounded_rectangle(
        [cx - arm_thick / 2 - halo, cy - arm_len / 2 - halo, cx + arm_thick / 2 + halo, cy + arm_len / 2 + halo],
        radius=corner_r + int(halo),
        fill=WHITE,
    )
    draw.rounded_rectangle(
        [cx - arm_len / 2 - halo, cy - arm_thick / 2 - halo, cx + arm_len / 2 + halo, cy + arm_thick / 2 + halo],
        radius=corner_r + int(halo),
        fill=WHITE,
    )

    # Red medical cross
    draw.rounded_rectangle(
        [cx - arm_thick / 2, cy - arm_len / 2, cx + arm_thick / 2, cy + arm_len / 2],
        radius=corner_r,
        fill=RED,
    )
    draw.rounded_rectangle(
        [cx - arm_len / 2, cy - arm_thick / 2, cx + arm_len / 2, cy + arm_thick / 2],
        radius=corner_r,
        fill=RED,
    )

    return img.resize((size, size), Image.Resampling.LANCZOS)


def draw_linguist_portrait(size: int = 1024) -> Image.Image:
    """Original stylized vector-inspired portrait of a warm, intelligent linguist
    with a subtle reassuring wink ('I've got you covered'), in red, white, and dark navy.
    """
    scale = 2
    s = size * scale
    img = Image.new("RGBA", (s, s), TRANSPARENT)
    draw = ImageDraw.Draw(img)

    cx = s * 0.5
    cy = s * 0.5

    # Circular badge backdrop in soft off-white with crisp navy border
    badge_r = s * 0.44
    draw.ellipse(
        [cx - badge_r, cy - badge_r, cx + badge_r, cy + badge_r],
        fill=OFF_WHITE,
        outline=NAVY,
        width=int(s * 0.014),
    )

    # Subtle red medical/globe accent arc on top-right of badge
    draw.arc(
        [cx - badge_r * 1.05, cy - badge_r * 1.05, cx + badge_r * 1.05, cy + badge_r * 1.05],
        start=290,
        end=355,
        fill=RED,
        width=int(s * 0.016),
    )

    # Shoulders / scholarly navy blazer
    draw.pieslice(
        [cx - badge_r * 0.86, cy + badge_r * 0.34, cx + badge_r * 0.86, cy + badge_r * 1.50],
        start=180,
        end=360,
        fill=NAVY,
    )

    # Crisp white shirt V-collar
    collar = [
        (cx - s * 0.085, cy + s * 0.165),
        (cx, cy + s * 0.30),
        (cx + s * 0.085, cy + s * 0.165),
    ]
    draw.polygon(collar, fill=WHITE)

    # Subtle red tie / lapel accent
    tie = [
        (cx - s * 0.022, cy + s * 0.195),
        (cx + s * 0.022, cy + s * 0.195),
        (cx + s * 0.032, cy + s * 0.31),
        (cx, cy + s * 0.34),
        (cx - s * 0.032, cy + s * 0.31),
    ]
    draw.polygon(tie, fill=RED)

    # Neck
    draw.rounded_rectangle(
        [cx - s * 0.055, cy + s * 0.09, cx + s * 0.055, cy + s * 0.21],
        radius=int(s * 0.025),
        fill=SKIN_SHADE,
    )

    # Ears
    ear_y = cy - s * 0.02
    ear_r = s * 0.036
    draw.ellipse([cx - s * 0.175 - ear_r, ear_y - ear_r, cx - s * 0.175 + ear_r, ear_y + ear_r], fill=SKIN_SHADE)
    draw.ellipse([cx + s * 0.175 - ear_r, ear_y - ear_r, cx + s * 0.175 + ear_r, ear_y + ear_r], fill=SKIN_SHADE)

    # Head oval
    head_rx = s * 0.17
    head_ry = s * 0.205
    head_cy = cy - s * 0.045
    draw.ellipse(
        [cx - head_rx, head_cy - head_ry, cx + head_rx, head_cy + head_ry],
        fill=WARM_SKIN,
        outline=NAVY,
        width=int(s * 0.008),
    )

    # Silver-grey scholarly swept hair (top and temples)
    hair_top = [
        (cx - head_rx * 1.03, head_cy - head_ry * 0.15),
        (cx - head_rx * 0.96, head_cy - head_ry * 0.72),
        (cx - head_rx * 0.45, head_cy - head_ry * 1.06),
        (cx + head_rx * 0.30, head_cy - head_ry * 1.08),
        (cx + head_rx * 0.92, head_cy - head_ry * 0.78),
        (cx + head_rx * 1.03, head_cy - head_ry * 0.12),
        (cx + head_rx * 0.88, head_cy - head_ry * 0.38),
        (cx + head_rx * 0.42, head_cy - head_ry * 0.66),
        (cx - head_rx * 0.36, head_cy - head_ry * 0.64),
        (cx - head_rx * 0.86, head_cy - head_ry * 0.36),
    ]
    draw.polygon(hair_top, fill=HAIR_SILVER, outline=NAVY)
    for i in range(len(hair_top)):
        draw.line([hair_top[i], hair_top[(i + 1) % len(hair_top)]], fill=NAVY, width=int(s * 0.006))

    # Eyebrows (expressive, warm)
    eye_y = head_cy - s * 0.015
    left_eye_x = cx - s * 0.068
    right_eye_x = cx + s * 0.068
    draw.arc(
        [left_eye_x - s * 0.036, eye_y - s * 0.056, left_eye_x + s * 0.036, eye_y - s * 0.018],
        start=200,
        end=340,
        fill=NAVY,
        width=int(s * 0.009),
    )
    draw.arc(
        [right_eye_x - s * 0.036, eye_y - s * 0.062, right_eye_x + s * 0.036, eye_y - s * 0.022],
        start=200,
        end=340,
        fill=NAVY,
        width=int(s * 0.009),
    )

    # Classic round scholar glasses in dark navy
    glass_r = s * 0.048
    glass_w = int(s * 0.008)
    draw.ellipse(
        [left_eye_x - glass_r, eye_y - glass_r * 0.85, left_eye_x + glass_r, eye_y + glass_r * 0.85],
        outline=NAVY,
        width=glass_w,
    )
    draw.ellipse(
        [right_eye_x - glass_r, eye_y - glass_r * 0.85, right_eye_x + glass_r, eye_y + glass_r * 0.85],
        outline=NAVY,
        width=glass_w,
    )
    # Glasses bridge & temples
    draw.line([(left_eye_x + glass_r, eye_y), (right_eye_x - glass_r, eye_y)], fill=NAVY, width=glass_w)
    draw.line([(left_eye_x - glass_r, eye_y - s * 0.006), (cx - head_rx * 0.98, eye_y - s * 0.014)], fill=NAVY, width=glass_w)
    draw.line([(right_eye_x + glass_r, eye_y - s * 0.006), (cx + head_rx * 0.98, eye_y - s * 0.014)], fill=NAVY, width=glass_w)

    # Left eye: warm, attentive dark navy eye with catchlight
    pupil_r = s * 0.015
    draw.ellipse(
        [left_eye_x - pupil_r, eye_y - pupil_r, left_eye_x + pupil_r, eye_y + pupil_r],
        fill=NAVY,
    )
    draw.ellipse(
        [left_eye_x - pupil_r * 0.45, eye_y - pupil_r * 0.55, left_eye_x + pupil_r * 0.05, eye_y - pupil_r * 0.05],
        fill=WHITE,
    )

    # Right eye: subtle, friendly reassuring wink ("I've got you covered")
    draw.arc(
        [right_eye_x - s * 0.026, eye_y - s * 0.016, right_eye_x + s * 0.026, eye_y + s * 0.022],
        start=195,
        end=345,
        fill=NAVY,
        width=int(s * 0.010),
    )

    # Simple friendly nose
    draw.arc(
        [cx - s * 0.018, head_cy + s * 0.01, cx + s * 0.022, head_cy + s * 0.068],
        start=20,
        end=150,
        fill=NAVY_MID,
        width=int(s * 0.007),
    )

    # Warm confident smile
    draw.arc(
        [cx - s * 0.062, head_cy + s * 0.058, cx + s * 0.062, head_cy + s * 0.132],
        start=18,
        end=162,
        fill=NAVY,
        width=int(s * 0.010),
    )

    # Small red medical cross badge on blazer lapel
    bx = cx + s * 0.115
    by = cy + s * 0.27
    br = s * 0.044
    draw.ellipse([bx - br, by - br, bx + br, by + br], fill=WHITE, outline=RED, width=int(s * 0.007))
    ca = br * 0.58
    ct = br * 0.24
    draw.rectangle([bx - ct, by - ca, bx + ct, by + ca], fill=RED)
    draw.rectangle([bx - ca, by - ct, bx + ca, by + ct], fill=RED)

    # Re-stroke circular badge cleanly on top to clip blazer bottom neatly
    mask = Image.new("L", (s, s), 0)
    mdraw = ImageDraw.Draw(mask)
    mdraw.ellipse([cx - badge_r, cy - badge_r, cx + badge_r, cy + badge_r], fill=255)
    out = Image.new("RGBA", (s, s), TRANSPARENT)
    out.paste(img, (0, 0), mask)
    odraw = ImageDraw.Draw(out)
    odraw.ellipse(
        [cx - badge_r, cy - badge_r, cx + badge_r, cy + badge_r],
        outline=NAVY,
        width=int(s * 0.014),
    )
    odraw.arc(
        [cx - badge_r * 1.0, cy - badge_r * 1.0, cx + badge_r * 1.0, cy + badge_r * 1.0],
        start=295,
        end=350,
        fill=RED,
        width=int(s * 0.018),
    )

    return out.resize((size, size), Image.Resampling.LANCZOS)


def main():
    assets_img_dir = os.path.join(ROOT, "assets", "images")
    os.makedirs(assets_img_dir, exist_ok=True)

    # 1. Master app icon and portrait illustration
    draw_coser_icon(1024, padding_ratio=0.09, transparent_bg=False).save(
        os.path.join(assets_img_dir, "coser_icon.png")
    )
    draw_linguist_portrait(1024).save(
        os.path.join(assets_img_dir, "coser_splash_portrait.png")
    )

    # 2. Android legacy + adaptive icons
    android_res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    android_densities = {
        "mipmap-mdpi": (48, 108),
        "mipmap-hdpi": (72, 162),
        "mipmap-xhdpi": (96, 216),
        "mipmap-xxhdpi": (144, 324),
        "mipmap-xxxhdpi": (192, 432),
    }
    for folder, (legacy_px, adaptive_px) in android_densities.items():
        d = os.path.join(android_res, folder)
        os.makedirs(d, exist_ok=True)
        draw_coser_icon(legacy_px, padding_ratio=0.08, transparent_bg=False).save(
            os.path.join(d, "ic_launcher.png")
        )
        # Adaptive icon foreground uses 108dp canvas with 66dp safe area => ~0.22 padding
        draw_coser_icon(adaptive_px, padding_ratio=0.22, transparent_bg=True).save(
            os.path.join(d, "ic_launcher_foreground.png")
        )

    # Adaptive icon XMLs
    anydpi_dir = os.path.join(android_res, "mipmap-anydpi-v26")
    os.makedirs(anydpi_dir, exist_ok=True)
    adaptive_xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"""
    for fname in ("ic_launcher.xml", "ic_launcher_round.xml"):
        with open(os.path.join(anydpi_dir, fname), "w", encoding="utf-8") as f:
            f.write(adaptive_xml)

    drawable_dir = os.path.join(android_res, "drawable")
    os.makedirs(drawable_dir, exist_ok=True)
    with open(os.path.join(drawable_dir, "ic_launcher_background.xml"), "w", encoding="utf-8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">\n'
            '    <solid android:color="#FFFFFF" />\n'
            '</shape>\n'
        )

    # Android launch icon drawable (centered cleanly on pure white launch background)
    draw_coser_icon(256, padding_ratio=0.10, transparent_bg=False).save(
        os.path.join(drawable_dir, "launch_logo.png")
    )
    launch_bg_xml = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@android:color/white" />
    <item>
        <bitmap
            android:gravity="center"
            android:src="@drawable/launch_logo" />
    </item>
</layer-list>
"""
    for sub in ("drawable", "drawable-v21"):
        p = os.path.join(android_res, sub)
        if os.path.isdir(p):
            with open(os.path.join(p, "launch_background.xml"), "w", encoding="utf-8") as f:
                f.write(launch_bg_xml)

    # 3. iOS AppIcon.appiconset
    ios_icon_dir = os.path.join(
        ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset"
    )
    os.makedirs(ios_icon_dir, exist_ok=True)
    ios_specs = [
        ("Icon-App-20x20@1x.png", 20),
        ("Icon-App-20x20@2x.png", 40),
        ("Icon-App-20x20@3x.png", 60),
        ("Icon-App-29x29@1x.png", 29),
        ("Icon-App-29x29@2x.png", 58),
        ("Icon-App-29x29@3x.png", 87),
        ("Icon-App-40x40@1x.png", 40),
        ("Icon-App-40x40@2x.png", 80),
        ("Icon-App-40x40@3x.png", 120),
        ("Icon-App-60x60@2x.png", 120),
        ("Icon-App-60x60@3x.png", 180),
        ("Icon-App-76x76@1x.png", 76),
        ("Icon-App-76x76@2x.png", 152),
        ("Icon-App-83.5x83.5@2x.png", 167),
        ("Icon-App-1024x1024@1x.png", 1024),
    ]
    for filename, px in ios_specs:
        # iOS requires opaque PNGs without alpha for AppIcon
        icon_rgba = draw_coser_icon(px, padding_ratio=0.09, transparent_bg=False)
        icon_rgba.convert("RGB").save(os.path.join(ios_icon_dir, filename))

    # iOS LaunchImage
    ios_launch_dir = os.path.join(
        ROOT, "ios", "Runner", "Assets.xcassets", "LaunchImage.imageset"
    )
    if os.path.isdir(ios_launch_dir):
        for fname, px in [("LaunchImage.png", 128), ("LaunchImage@2x.png", 256), ("LaunchImage@3x.png", 384)]:
            draw_coser_icon(px, padding_ratio=0.10, transparent_bg=False).save(
                os.path.join(ios_launch_dir, fname)
            )

    print("Generated Coser brand assets for Flutter, Android, and iOS successfully.")


if __name__ == "__main__":
    main()
