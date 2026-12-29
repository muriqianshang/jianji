# -*- coding: utf-8 -*-
"""Generate the JianJi app icon (1024x1024, full-bleed, iOS masks the corners)."""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 1024
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "JianJi", "JianJi",
                       "Assets.xcassets", "AppIcon.appiconset")


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def diag_gradient(size, top_left, bottom_right):
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2.0 * (size - 1))
            px[x, y] = lerp(top_left, bottom_right, t)
    return img


def radial_glow(size, center, radius, color, strength=1.0):
    """Return an RGBA layer with a soft radial highlight."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = layer.load()
    cx, cy = center
    for y in range(size):
        dy = (y - cy) / radius
        for x in range(size):
            d = math.hypot((x - cx) / radius, dy)
            if d < 1.0:
                a = int(255 * strength * (1.0 - d) ** 2.2)
                px[x, y] = (color[0], color[1], color[2], a)
    return layer


def main():
    os.makedirs(OUT_DIR, exist_ok=True)

    # Background: deep teal -> ink green diagonal gradient
    bg = diag_gradient(SIZE, (16, 122, 108), (8, 40, 46)).convert("RGBA")

    # Soft top-left glow for depth
    bg = Image.alpha_composite(bg, radial_glow(SIZE, (250, 190), 900, (120, 235, 210), 0.22))

    canvas = bg

    # Coin shadow
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    cx, cy = 512, 505
    r = 286
    sd.ellipse([cx - r, cy - r + 34, cx + r, cy + r + 34], fill=(4, 24, 26, 120))
    shadow = shadow.filter(ImageFilter.GaussianBlur(46))
    canvas = Image.alpha_composite(canvas, shadow)

    # Coin body (warm off-white)
    coin = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    cd = ImageDraw.Draw(coin)
    cd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(248, 251, 247, 255))
    # Inner ring
    inner = r - 46
    cd.ellipse([cx - inner, cy - inner, cx + inner, cy + inner],
               outline=(214, 231, 221, 255), width=14)
    canvas = Image.alpha_composite(canvas, coin)

    # Subtle specular sheen on coin (top-left arc)
    sheen = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    shd = ImageDraw.Draw(sheen)
    shd.ellipse([cx - r + 34, cy - r + 30, cx + r - 90, cy + r - 150],
                fill=(255, 255, 255, 70))
    sheen = sheen.filter(ImageFilter.GaussianBlur(60))
    # Mask sheen to the coin circle
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    sheen.putalpha(Image.composite(sheen.getchannel("A"), Image.new("L", (SIZE, SIZE), 0), mask))
    canvas = Image.alpha_composite(canvas, sheen)

    # Yen glyph
    draw = ImageDraw.Draw(canvas)
    font = None
    for fname in ("segoeuib.ttf", "arialbd.ttf", "msyhbd.ttc"):
        path = os.path.join("C:\\Windows\\Fonts", fname)
        if os.path.exists(path):
            try:
                font = ImageFont.truetype(path, 360)
                break
            except Exception:
                continue
    if font is None:
        font = ImageFont.load_default()
    text = "\u00a5"  # ¥
    box = draw.textbbox((0, 0), text, font=font)
    tw, th = box[2] - box[0], box[3] - box[1]
    tx = cx - tw / 2 - box[0]
    ty = cy - th / 2 - box[1] - 6
    draw.text((tx, ty), text, font=font, fill=(13, 78, 70, 255))

    # Small accent dot under the coin? No - keep it minimal.

    out = canvas.convert("RGB")
    out126 = out.resize((1024, 1024), Image.LANCZOS)
    out126.save(os.path.join(OUT_DIR, "AppIcon-1024.png"), "PNG")
    out126.save(os.path.join(OUT_DIR, "AppIcon-1024.jpg"), "JPEG", quality=95)

    # Preview copy outside the asset catalog (for README / cover)
    preview_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "preview")
    os.makedirs(preview_dir, exist_ok=True)
    out126.save(os.path.join(preview_dir, "appicon-preview.png"), "PNG")

    # Rounded preview (what it looks like on a home screen)
    rounded = out126.convert("RGBA")
    m = Image.new("L", (1024, 1024), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, 1023, 1023], radius=228, fill=255)
    rounded.putalpha(m)
    rounded.save(os.path.join(preview_dir, "appicon-rounded.png"), "PNG")
    print("icon written to", OUT_DIR)


if __name__ == "__main__":
    main()
