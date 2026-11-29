#!/usr/bin/env python3
"""ゆきかき夜明けのアイコン（1024x1024、透過なし）。夜明け前の紺の空・雪の交差点・かいた黒い道・オレンジの除雪車と回転灯の光。
使い方: python3 scripts/make-icon-plow.py（Pillow が要る）"""
import os
from PIL import Image, ImageDraw, ImageFilter

S = 2048
OUT = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon.png")


def main():
    img = Image.new("RGB", (S, S))
    d = ImageDraw.Draw(img)
    # 空：上は紺、下の地平は桃色の夜明け
    for y in range(S):
        t = y / S
        if t < 0.6:
            k = t / 0.6
            c = tuple(int(a + (b - a) * k) for a, b in zip((17, 26, 46), (44, 62, 99)))
        else:
            k = (t - 0.6) / 0.4
            c = tuple(int(a + (b - a) * k) for a, b in zip((44, 62, 99), (247, 198, 199)))
        d.line([(0, y), (S, y)], fill=c)
    # 雪の地面（真上から見た交差点を、少し斜めに）
    snow = (246, 249, 252)
    d.rounded_rectangle((220, 220, 1828, 1828), radius=360, fill=snow)
    shade = (211, 223, 236)
    # 道（十字）：雪に埋もれた所は淡い青、かいた所は黒
    d.rounded_rectangle((820, 220, 1228, 1828), radius=200, fill=shade)
    d.rounded_rectangle((220, 820, 1828, 1228), radius=200, fill=shade)
    asphalt = (58, 66, 83)
    d.rounded_rectangle((880, 860, 1168, 1828), radius=144, fill=asphalt)
    d.rounded_rectangle((220, 880, 1168, 1168), radius=144, fill=asphalt)
    # 雪の土手の粒
    for x in range(300, 1150, 120):
        d.ellipse((x, 840, x + 70, 880), fill=(255, 255, 255))
        d.ellipse((x, 1168, x + 70, 1208), fill=(255, 255, 255))
    # 家（右上）：雪の屋根と窓の灯り
    d.rounded_rectangle((1340, 360, 1700, 700), radius=40, fill=(182, 90, 74))
    d.rounded_rectangle((1370, 390, 1670, 670), radius=30, fill=(255, 255, 255))
    glow = Image.new("RGB", (S, S), (0, 0, 0))
    g = ImageDraw.Draw(glow)
    g.ellipse((1380, 520, 1560, 700), fill=(255, 212, 126))
    # 回転灯の光
    g.ellipse((780, 1260, 1260, 1740), fill=(255, 179, 107))
    glow = glow.filter(ImageFilter.GaussianBlur(90))
    from PIL import ImageChops
    img = ImageChops.add(img, glow.point(lambda v: int(v * 0.55)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((1440, 580, 1520, 640), radius=8, fill=(255, 212, 126))
    # 除雪車（上向き）：オレンジの車体・紺の運転席・銀のブレード
    body = (255, 138, 42)
    d.rounded_rectangle((870, 1300, 1178, 1720), radius=60, fill=(201, 95, 18))
    d.rounded_rectangle((870, 1280, 1178, 1690), radius=60, fill=body)
    d.rounded_rectangle((920, 1330, 1128, 1470), radius=30, fill=(29, 42, 64))
    d.polygon([(800, 1250), (1248, 1200), (1260, 1250), (812, 1300)], fill=(185, 194, 207))
    d.ellipse((990, 1530, 1058, 1598), fill=(255, 241, 214))
    # 降る雪
    import random
    rnd = random.Random(29)
    for _ in range(70):
        x, y, r = rnd.randint(0, S), rnd.randint(0, S), rnd.randint(6, 16)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255))
    img = img.resize((1024, 1024), Image.LANCZOS)
    img.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
