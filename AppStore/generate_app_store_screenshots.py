from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math
import random


W, H = 1284, 2778
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "AppStore" / "Screenshots" / "iPhone-6.7"
ICON = ROOT / "PhotoSpaceGuard" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
FONT_MEDIUM = "/System/Library/Fonts/STHeiti Medium.ttc"
FONT_LIGHT = "/System/Library/Fonts/STHeiti Light.ttc"


def font(size: int, medium: bool = True) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_MEDIUM if medium else FONT_LIGHT, size=size)


F = {
    "title": font(94),
    "subtitle": font(45, False),
    "h1": font(72),
    "h2": font(52),
    "body": font(38, False),
    "body_bold": font(38),
    "small": font(30, False),
    "small_bold": font(30),
    "number": font(86),
    "chip": font(29),
}

PAL = {
    "bg0": (7, 23, 29),
    "bg1": (14, 58, 63),
    "bg2": (37, 96, 90),
    "mint": (112, 225, 211),
    "aqua": (48, 205, 238),
    "gold": (244, 199, 105),
    "orange": (237, 151, 77),
    "violet": (142, 155, 243),
    "white": (246, 254, 255),
    "muted": (176, 199, 202),
    "dim": (118, 139, 143),
    "card": (22, 29, 32),
}


def gradient_bg() -> Image.Image:
    img = Image.new("RGB", (W, H), PAL["bg0"])
    px = img.load()
    for y in range(H):
        for x in range(W):
            nx = x / W
            ny = y / H
            glow1 = max(0, 1 - math.hypot(nx - 0.20, ny - 0.10) * 1.8)
            glow2 = max(0, 1 - math.hypot(nx - 0.78, ny - 0.38) * 2.0)
            glow3 = max(0, 1 - math.hypot(nx - 0.40, ny - 0.82) * 1.6)
            base = [PAL["bg0"][i] * (1 - ny) + PAL["bg1"][i] * ny for i in range(3)]
            for i in range(3):
                base[i] += PAL["mint"][i] * glow1 * 0.18
                base[i] += PAL["aqua"][i] * glow2 * 0.10
                base[i] += PAL["gold"][i] * glow3 * 0.08
            px[x, y] = tuple(int(min(255, v)) for v in base)
    return img


def solid(color, bg=(16, 39, 43)):
    if len(color) == 4:
        alpha = color[3] / 255
        return tuple(int(color[i] * alpha + bg[i] * (1 - alpha)) for i in range(3)) + (255,)
    return color


def glass_card(draw: ImageDraw.ImageDraw, box, radius=44, fill=(255, 255, 255, 26), outline=(160, 244, 230, 110), width=3):
    draw.rounded_rectangle(box, radius=radius, fill=solid(fill), outline=solid(outline), width=width)


def text(draw, xy, value, f, fill=PAL["white"], anchor=None, align="left", spacing=12):
    draw.multiline_text(xy, value, font=f, fill=fill, anchor=anchor, align=align, spacing=spacing)


def fit_text(draw, value, f, max_width: int) -> str:
    line = ""
    lines = []
    for ch in value:
        test = line + ch
        if draw.textbbox((0, 0), test, font=f)[2] <= max_width or not line:
            line = test
        else:
            lines.append(line)
            line = ch
    if line:
        lines.append(line)
    return "\n".join(lines)


def pill(draw, box, label, color, icon=None, text_color=PAL["white"], radius=56):
    draw.rounded_rectangle(box, radius=radius, fill=solid(color))
    cx = (box[0] + box[2]) // 2
    cy = (box[1] + box[3]) // 2
    prefix = f"{icon}  " if icon else ""
    text(draw, (cx, cy - 3), prefix + label, F["body_bold"], text_color, anchor="mm")


def top_brand(draw):
    if ICON.exists():
        icon = Image.open(ICON).convert("RGBA").resize((112, 112))
        mask = Image.new("L", (112, 112), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, 112, 112), radius=26, fill=255)
        base = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        base.paste(icon, (90, 94), mask)
        return base
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def draw_header(img, title, subtitle):
    d = ImageDraw.Draw(img, "RGBA")
    img.alpha_composite(top_brand(d))
    text(d, (230, 108), "整理相簿", F["h2"], PAL["white"])
    text(d, (90, 270), fit_text(d, title, F["title"], 1080), F["title"], PAL["white"], spacing=10)
    text(d, (92, 500), fit_text(d, subtitle, F["subtitle"], 1060), F["subtitle"], PAL["muted"], spacing=14)


def draw_phone_shell(d, top=760, bottom=2580):
    x0, y0, x1, y1 = 80, top, W - 80, bottom
    glass_card(d, (x0, y0, x1, y1), radius=70, fill=(13, 28, 31, 205), outline=(160, 244, 230, 100), width=4)
    return x0, y0, x1, y1


def thumb(draw, box, seed=1, selected=False, label=None):
    random.seed(seed)
    x0, y0, x1, y1 = box
    colors = [
        (88, 183, 214),
        (125, 228, 211),
        (242, 198, 105),
        (236, 151, 77),
        (138, 154, 239),
    ]
    bg = random.choice(colors)
    draw.rounded_rectangle(box, radius=30, fill=bg)
    draw.polygon([(x0 + 30, y1 - 34), (x0 + 105, y0 + 120), (x0 + 190, y1 - 34)], fill=(246, 254, 255, 120))
    draw.polygon([(x0 + 145, y1 - 34), (x0 + 235, y0 + 92), (x1 - 28, y1 - 34)], fill=(246, 254, 255, 160))
    draw.ellipse((x0 + 48, y0 + 42, x0 + 98, y0 + 92), fill=(246, 254, 255, 180))
    if selected:
        draw.rounded_rectangle(box, radius=30, outline=PAL["orange"], width=10)
        draw.ellipse((x1 - 58, y0 + 16, x1 - 16, y0 + 58), fill=PAL["orange"])
        text(draw, (x1 - 37, y0 + 34), "✓", font(30), PAL["white"], anchor="mm")
    if label:
        draw.rounded_rectangle((x0 + 18, y1 - 58, x1 - 18, y1 - 16), radius=21, fill=(0, 0, 0, 115))
        text(draw, ((x0 + x1) // 2, y1 - 39), label, F["chip"], PAL["white"], anchor="mm")


def screenshot_01():
    img = gradient_bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    draw_header(img, "一鍵清出空間", "掃描後直接開始檢查。你確認前什麼都不會刪。")
    x0, y0, x1, y1 = draw_phone_shell(d, 800, 2580)
    text(d, (x0 + 64, y0 + 70), "可以開始檢查", F["h1"], PAL["white"])
    card_y = y0 + 210
    glass_card(d, (x0 + 60, card_y, x0 + 500, card_y + 350), radius=34, fill=(255, 255, 255, 35))
    text(d, (x0 + 105, card_y + 68), "可省", F["body"], PAL["muted"])
    text(d, (x0 + 105, card_y + 168), "6.37 GB", F["number"], PAL["white"])
    glass_card(d, (x0 + 548, card_y, x1 - 60, card_y + 350), radius=34, fill=(255, 255, 255, 35))
    text(d, (x0 + 595, card_y + 68), "待看", F["body"], PAL["muted"])
    text(d, (x0 + 595, card_y + 168), "271", F["number"], PAL["white"])
    pill(d, (x0 + 60, card_y + 440, x1 - 60, card_y + 585), "開始快速檢查", PAL["mint"], "▣", (8, 35, 39))
    pill(d, (x0 + 60, card_y + 650, x1 - 60, card_y + 765), "看詳細建議", (72, 105, 109, 210), "☰", (184, 225, 255), radius=44)
    y = card_y + 900
    for icon, label, color in [("✋", "不自動刪", PAL["mint"]), ("⌫", "最近刪除", PAL["orange"]), ("▤", "有紀錄", (159, 207, 255))]:
        text(d, (x0 + 115, y), icon, F["body_bold"], color)
        text(d, (x0 + 190, y), label, F["body_bold"], color)
        y += 95
    return img


def screenshot_02():
    img = gradient_bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    draw_header(img, "滑一下就整理", "右滑留下，左滑準備刪除。動作清楚，不用猜。")
    x0, y0, x1, y1 = draw_phone_shell(d, 760, 2610)
    glass_card(d, (x0 + 90, y0 + 80, x1 - 90, y0 + 1160), radius=54, fill=(28, 36, 39, 235), outline=(120, 189, 205, 120))
    thumb(d, (x0 + 155, y0 + 145, x1 - 155, y0 + 760), seed=3, label="50.4 MB")
    text(d, (x0 + 155, y0 + 835), "看起來和附近內容很像", F["h2"], PAL["white"])
    text(d, (x0 + 155, y0 + 920), "四軸判斷：冗餘高、效用低、風險低。", F["body"], PAL["muted"])
    pill(d, (x0 + 70, y0 + 1260, x0 + 500, y0 + 1400), "留下", PAL["mint"], "❤", (8, 35, 39))
    pill(d, (x1 - 500, y0 + 1260, x1 - 70, y0 + 1400), "準備刪除", PAL["orange"], "⌫", PAL["white"])
    text(d, ((x0 + x1) // 2, y0 + 1470), "右滑留下 · 左滑準備刪除", F["small"], PAL["muted"], anchor="mm")
    text(d, ((x0 + x1) // 2, y0 + 1570), "↶  上一張", F["body"], (160, 215, 255), anchor="mm")
    return img


def screenshot_03():
    img = gradient_bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    draw_header(img, "不是只找重複", "用四軸資訊價值排序，找出真正值得檢查的照片影片。")
    x0, y0, x1, y1 = draw_phone_shell(d, 800, 2580)
    labels = [
        ("新奇度", "照片流中是否突兀", PAL["aqua"]),
        ("冗餘度", "附近是否很多相似內容", PAL["mint"]),
        ("效用", "收藏、編輯、品質與代表性", PAL["gold"]),
        ("風險", "避免重要或敏感內容誤刪", PAL["orange"]),
    ]
    y = y0 + 95
    for title, sub, color in labels:
        glass_card(d, (x0 + 70, y, x1 - 70, y + 250), radius=36, fill=(255, 255, 255, 32), outline=color + (130,), width=3)
        d.ellipse((x0 + 105, y + 62, x0 + 205, y + 162), fill=color)
        text(d, (x0 + 240, y + 58), title, F["h2"], PAL["white"])
        text(d, (x0 + 240, y + 135), sub, F["body"], PAL["muted"])
        y += 305
    text(d, (x0 + 82, y + 30), "只有「冗餘高或異常高、效用低、風險低」才會排到前面。", F["body_bold"], PAL["white"])
    return img


def screenshot_04():
    img = gradient_bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    draw_header(img, "整組一次選", "進到詳細建議後，可以自由勾選可刪與不可刪。")
    x0, y0, x1, y1 = draw_phone_shell(d, 765, 2625)
    text(d, (x0 + 70, y0 + 72), "選擇照片與影片", F["h1"], PAL["white"])
    pill(d, (x0 + 70, y0 + 190, x0 + 450, y0 + 305), "全選這組", (60, 115, 121, 220), "☑", PAL["white"], radius=42)
    pill(d, (x0 + 490, y0 + 190, x0 + 780, y0 + 305), "清空", (50, 72, 76, 220), "×", PAL["white"], radius=42)
    y = y0 + 380
    idx = 0
    for row in range(3):
        x = x0 + 75
        for col in range(3):
            selected = idx in [1, 3, 5, 7]
            thumb(d, (x, y, x + 285, y + 285), seed=idx + 8, selected=selected)
            x += 330
            idx += 1
        y += 335
    glass_card(d, (x0 + 70, y + 35, x1 - 70, y + 240), radius=34, fill=(255, 255, 255, 30), outline=(255, 255, 255, 70))
    text(d, (x0 + 115, y + 85), "已選 4 項，預估可省 420 MB", F["body_bold"], PAL["white"])
    text(d, (x0 + 115, y + 145), "系統只給建議，最後由你決定。", F["body"], PAL["muted"])
    return img


def screenshot_05():
    img = gradient_bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    draw_header(img, "你確認才會刪", "按下刪除後，照片會進入 Apple 照片的最近刪除。")
    x0, y0, x1, y1 = draw_phone_shell(d, 790, 2565)
    text(d, (x0 + 70, y0 + 80), "準備刪除", F["h1"], PAL["white"])
    text(d, (x0 + 70, y0 + 175), "27 項 · 預估可省 1.58 GB", F["body"], PAL["muted"])
    glass_card(d, (x0 + 70, y0 + 290, x1 - 70, y0 + 605), radius=36, fill=(255, 255, 255, 34), outline=PAL["gold"] + (135,), width=3)
    text(d, (x0 + 120, y0 + 360), "刪除後會進入照片 App「最近刪除」", F["body_bold"], PAL["gold"])
    text(d, (x0 + 120, y0 + 435), "你仍可在系統保留期限內還原。App 不會永久清除。", F["body"], PAL["muted"])
    for i in range(5):
        thumb(d, (x0 + 75 + i * 195, y0 + 720, x0 + 235 + i * 195, y0 + 880), seed=21 + i, selected=True)
    pill(d, (x0 + 70, y0 + 1030, x1 - 70, y0 + 1195), "刪除選取項目", PAL["orange"], "⌫", PAL["white"])
    text(d, ((x0 + x1) // 2, y0 + 1295), "不輸入確認文字，不自動刪。一次清楚完成。", F["small"], PAL["muted"], anchor="mm")
    return img


def screenshot_06():
    img = gradient_bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    draw_header(img, "本機分析更安心", "不預設上傳照片、不用第三方 AI、不做廣告追蹤。")
    x0, y0, x1, y1 = draw_phone_shell(d, 800, 2580)
    rows = [
        ("只在本機分析", "照片和影片不會因為掃描而上傳。", "iPhone"),
        ("你確認前不會刪", "每次清理都由你手動選擇並按下刪除。", "Hand"),
        ("使用系統最近刪除", "刪除後可到照片 App 找回。", "Trash"),
        ("有操作紀錄", "重要動作保存在本機紀錄中。", "Log"),
    ]
    y = y0 + 105
    for title, sub, icon in rows:
        glass_card(d, (x0 + 70, y, x1 - 70, y + 260), radius=38, fill=(255, 255, 255, 32), outline=(160, 244, 230, 85))
        d.rounded_rectangle((x0 + 112, y + 55, x0 + 212, y + 155), radius=28, fill=(112, 225, 211, 210))
        text(d, (x0 + 162, y + 106), icon[0], F["body_bold"], (8, 35, 39), anchor="mm")
        text(d, (x0 + 250, y + 52), title, F["h2"], PAL["white"])
        text(d, (x0 + 250, y + 132), sub, F["body"], PAL["muted"])
        y += 310
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    shots = [
        ("01-home-one-tap.png", screenshot_01),
        ("02-swipe-review.png", screenshot_02),
        ("03-four-axis.png", screenshot_03),
        ("04-group-select.png", screenshot_04),
        ("05-delete-confirm.png", screenshot_05),
        ("06-local-privacy.png", screenshot_06),
    ]
    for name, fn in shots:
        img = fn().convert("RGB")
        img.save(OUT / name, "PNG", optimize=True)
        print(OUT / name)


if __name__ == "__main__":
    main()
