"""Regenerates every icon and app-sized brand image from the brand pack in docs/brand/source/ (Build 0.8).

  pip install pillow cairosvg
  python3 tools/brand/make_icons.py

Writes: Android launcher icons (square, round, adaptive foreground, monochrome), the native splash marks, the admin
web icons, favicon and og image, the app brand assets and the README banner. See docs/brand/README.md.
"""
import os
from pathlib import Path

import cairosvg
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "docs" / "brand" / "source"
RES = ROOT / "apps/mobile/android/app/src/main/res"
WEB = ROOT / "apps/admin_web/web"
MOBILE = ROOT / "apps/mobile/assets/brand"
ADMIN = ROOT / "apps/admin_web/assets/brand"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def mask(im, shape, radius=0.22):
    m = Image.new("L", im.size, 0)
    d = ImageDraw.Draw(m)
    box = [0, 0, im.size[0] - 1, im.size[1] - 1]
    d.ellipse(box, fill=255) if shape == "circle" else d.rounded_rectangle(box, radius=int(im.size[0] * radius), fill=255)
    out = im.copy()
    out.putalpha(m)
    return out


def png(path, im):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)


def main():
    icon = Image.open(SRC / "ic_launcher_512.png").convert("RGBA")
    white_svg = (SRC / "rental_mark_on_light.svg").read_text().replace("#0F1B3D", "#FFFFFF")
    tmp = Path("/tmp/rental_mark_on_dark.png")
    cairosvg.svg2png(bytestring=white_svg.encode(), write_to=str(tmp), output_width=512, output_height=512)
    mark = Image.open(tmp).convert("RGBA")

    for name, f in DENSITIES.items():
        px = int(48 * f)
        small = icon.resize((px, px), Image.LANCZOS)
        png(RES / f"mipmap-{name}/ic_launcher.png", mask(small, "rounded"))
        png(RES / f"mipmap-{name}/ic_launcher_round.png", mask(small, "circle"))
        fpx = int(108 * f)
        fg = Image.new("RGBA", (fpx, fpx), (0, 0, 0, 0))
        ms = int(fpx * 0.72)
        fg.alpha_composite(mark.resize((ms, ms), Image.LANCZOS), ((fpx - ms) // 2, (fpx - ms) // 2))
        png(RES / f"mipmap-{name}/ic_launcher_foreground.png", fg)
        mono = Image.new("RGBA", fg.size, (255, 255, 255, 0))
        mono.putalpha(fg.split()[3])
        png(RES / f"mipmap-{name}/ic_launcher_monochrome.png", mono)
    png(RES / "drawable-nodpi/splash_mark.png", mark.resize((288, 288), Image.LANCZOS))
    v31 = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    v31.alpha_composite(mark.resize((300, 300), Image.LANCZOS), (66, 66))
    png(RES / "drawable-nodpi/splash_icon_v31.png", v31)

    png(WEB / "icons/Icon-192.png", mask(icon.resize((192, 192), Image.LANCZOS), "rounded"))
    png(WEB / "icons/Icon-512.png", mask(icon, "rounded"))
    png(WEB / "icons/Icon-maskable-192.png", icon.resize((192, 192), Image.LANCZOS))
    png(WEB / "icons/Icon-maskable-512.png", icon)
    png(WEB / "favicon.png", mask(icon.resize((64, 64), Image.LANCZOS), "rounded").resize((32, 32), Image.LANCZOS))
    png(WEB / "og_image.png", Image.open(SRC / "og_image_1200x630.png"))

    png(MOBILE / "landing_background.png", Image.open(SRC / "landing_background_navy_1080x1920.png"))
    png(MOBILE / "auth_header_banner.png", Image.open(SRC / "auth_header_banner_1080x520.png"))
    png(MOBILE / "rental_mark_on_dark.png", mark)
    png(MOBILE / "rental_logo_horizontal.png", Image.open(SRC / "rental_logo_horizontal_no_tagline_on_light.png"))
    for out, src in [("onboarding_find", "onboarding_1_find"), ("onboarding_book_and_pay", "onboarding_2_book_and_pay"),
                     ("onboarding_safe_handover", "onboarding_3_safe_handover")]:
        svg = SRC / f"{src}.svg"
        if svg.exists():
            cairosvg.svg2png(url=str(svg), write_to=str(tmp), output_width=1200, output_height=1200)
            im = Image.open(tmp)
        else:
            im = Image.open(SRC / f"{src}.png")
        png(MOBILE / f"{out}.png", im.convert("RGBA").resize((900, 900), Image.LANCZOS))

    png(ADMIN / "rental_logo_horizontal.png", Image.open(SRC / "rental_logo_horizontal_no_tagline_on_light.png"))
    png(ADMIN / "admin_sidebar_mark.png", Image.open(SRC / "admin_sidebar_mark_collapsed.png"))
    png(ADMIN / "admin_login_hero.png", Image.open(SRC / "admin_login_hero_1280x900.png"))
    png(ROOT / "docs/assets/readme_banner.png", Image.open(SRC / "readme_banner_1600x400.png"))
    print("brand images regenerated")


if __name__ == "__main__":
    main()
