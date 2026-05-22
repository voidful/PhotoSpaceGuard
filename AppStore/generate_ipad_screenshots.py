from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import math
import shutil
import zipfile


W, H = 2048, 2732
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "AppStore" / "UploadScreenshots" / "iPad-2048x2732-valid-only"
PREVIEW_DIR = ROOT / "AppStore" / "Screenshots" / "iPad-13"
ICON = ROOT / "PhotoSpaceGuard" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
FONT_MEDIUM = "/System/Library/Fonts/STHeiti Medium.ttc"
FONT_LIGHT = "/System/Library/Fonts/STHeiti Light.ttc"


def font(size: int, medium: bool = True) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_MEDIUM if medium else FONT_LIGHT, size=size)


F = {
    "title": font(104),
    "subtitle": font(46, False),
    "h1": font(74),
    "h2": font(52),
    "body": font(38, False),
    "body_bold": font(38),
    "small": font(30, False),
    "number": font(84),
    "chip": font(28),
}

PAL = {
    "bg0": (7, 23, 29),
    "bg1": (14, 58, 63),
    "mint": (112, 225, 211),
    "aqua": (48, 205, 238),
    "gold": (244, 199, 105),
    "orange": (237, 151, 77),
    "violet": (142, 155, 243),
    "white": (246, 254, 255),
    "muted": (180, 202, 204),
}


def bg() -> Image.Image:
    img = Image.new("RGB", (W, H), PAL["bg0"])
    px = img.load()
    for y in range(H):
        ny = y / H
        for x in range(W):
            nx = x / W
            glow1 = max(0, 1 - math.hypot(nx - 0.14, ny - 0.08) * 1.65)
            glow2 = max(0, 1 - math.hypot(nx - 0.88, ny - 0.34) * 1.85)
            glow3 = max(0, 1 - math.hypot(nx - 0.44, ny - 0.88) * 1.4)
            base = [PAL["bg0"][i] * (1 - ny) + PAL["bg1"][i] * ny for i in range(3)]
            for i in range(3):
                base[i] += PAL["mint"][i] * glow1 * 0.16
                base[i] += PAL["aqua"][i] * glow2 * 0.11
                base[i] += PAL["gold"][i] * glow3 * 0.07
            px[x, y] = tuple(int(min(255, v)) for v in base)
    return img


def solid(color, base=(14, 44, 48)):
    if len(color) == 4:
        a = color[3] / 255
        return tuple(int(color[i] * a + base[i] * (1 - a)) for i in range(3)) + (255,)
    return color


def glass(d, box, radius=50, fill=(255, 255, 255, 28), outline=(160, 244, 230, 105), width=4):
    d.rounded_rectangle(box, radius=radius, fill=solid(fill), outline=solid(outline), width=width)


def txt(d, xy, s, f, fill=PAL["white"], anchor=None, align="left", spacing=12):
    d.multiline_text(xy, s, font=f, fill=fill, anchor=anchor, align=align, spacing=spacing)


def wrap(d, s, f, maxw):
    line = ""
    lines = []
    for ch in s:
        test = line + ch
        if d.textbbox((0, 0), test, font=f)[2] <= maxw or not line:
            line = test
        else:
            lines.append(line)
            line = ch
    if line:
        lines.append(line)
    return "\n".join(lines)


def pill(d, box, label, color, text_color=PAL["white"], icon=None):
    d.rounded_rectangle(box, radius=(box[3] - box[1]) // 2, fill=solid(color))
    prefix = f"{icon}  " if icon else ""
    txt(d, ((box[0] + box[2]) // 2, (box[1] + box[3]) // 2 - 2), prefix + label, F["body_bold"], text_color, anchor="mm")


def add_brand(img):
    d = ImageDraw.Draw(img, "RGBA")
    if ICON.exists():
        icon = Image.open(ICON).convert("RGBA").resize((118, 118))
        mask = Image.new("L", (118, 118), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, 118, 118), radius=28, fill=255)
        img.paste(icon, (118, 98), mask)
    txt(d, (260, 120), "整理相簿", F["h2"], PAL["white"])


def header(img, title, subtitle):
    d = ImageDraw.Draw(img, "RGBA")
    add_brand(img)
    txt(d, (118, 285), wrap(d, title, F["title"], 1180), F["title"])
    txt(d, (122, 420), wrap(d, subtitle, F["subtitle"], 1240), F["subtitle"], PAL["muted"], spacing=14)


def thumb(d, box, seed=0, selected=False, label=None):
    colors = [PAL["mint"], PAL["aqua"], PAL["gold"], PAL["orange"], PAL["violet"]]
    color = colors[seed % len(colors)]
    x0, y0, x1, y1 = box
    d.rounded_rectangle(box, radius=28, fill=color)
    d.polygon([(x0 + 28, y1 - 28), (x0 + 110, y0 + 110), (x0 + 212, y1 - 28)], fill=(246, 254, 255, 150))
    d.polygon([(x0 + 145, y1 - 28), (x0 + 245, y0 + 88), (x1 - 26, y1 - 28)], fill=(246, 254, 255, 185))
    d.ellipse((x0 + 42, y0 + 42, x0 + 90, y0 + 90), fill=(246, 254, 255, 200))
    if selected:
        d.rounded_rectangle(box, radius=28, outline=PAL["orange"], width=9)
        d.ellipse((x1 - 58, y0 + 16, x1 - 16, y0 + 58), fill=PAL["orange"])
        txt(d, (x1 - 37, y0 + 34), "✓", font(30), anchor="mm")
    if label:
        d.rounded_rectangle((x0 + 16, y1 - 54, x1 - 16, y1 - 16), radius=19, fill=(0, 0, 0, 120))
        txt(d, ((x0 + x1) // 2, y1 - 36), label, F["chip"], anchor="mm")


def frame(d):
    box = (110, 690, W - 110, H - 110)
    glass(d, box, radius=70, fill=(12, 28, 31, 225))
    return box


def shot01():
    img = bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    header(img, "一鍵清出空間", "掃描後直接開始檢查。你確認前什麼都不會刪。")
    x0, y0, x1, y1 = frame(d)
    txt(d, (x0 + 70, y0 + 70), "可以開始檢查", F["h1"])
    statw = (x1 - x0 - 220) // 3
    labels = [("可省", "6.37 GB"), ("待看", "271"), ("已留下", "148")]
    for i, (a, b) in enumerate(labels):
        bx = x0 + 70 + i * (statw + 40)
        glass(d, (bx, y0 + 210, bx + statw, y0 + 510), radius=34, fill=(255, 255, 255, 38))
        txt(d, (bx + 52, y0 + 275), a, F["body"], PAL["muted"])
        txt(d, (bx + 52, y0 + 365), b, F["number"])
    pill(d, (x0 + 70, y0 + 600, x1 - 70, y0 + 750), "開始快速檢查", PAL["mint"], (8, 35, 39), "▣")
    pill(d, (x0 + 70, y0 + 815, x1 - 70, y0 + 945), "看詳細建議", (74, 108, 112, 220), (185, 225, 255), "☰")
    txt(d, (x0 + 95, y0 + 1065), "✋  不自動刪     ⌫  最近刪除     ▤  有紀錄", F["body_bold"], PAL["mint"])
    return img


def shot02():
    img = bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    header(img, "滑一下就整理", "右滑留下，左滑準備刪除。iPad 上一樣清楚。")
    x0, y0, x1, y1 = frame(d)
    glass(d, (x0 + 90, y0 + 90, x0 + 910, y0 + 1240), radius=54, fill=(28, 36, 39, 235), outline=(120, 189, 205, 120))
    thumb(d, (x0 + 145, y0 + 150, x0 + 855, y0 + 670), seed=2, label="50.4 MB")
    txt(d, (x0 + 145, y0 + 745), "和附近內容很像", F["h2"])
    txt(d, (x0 + 145, y0 + 825), "冗餘高、效用低、風險低。", F["body"], PAL["muted"])
    pill(d, (x0 + 145, y0 + 1010, x0 + 460, y0 + 1135), "留下", PAL["mint"], (8, 35, 39), "❤")
    pill(d, (x0 + 520, y0 + 1010, x0 + 855, y0 + 1135), "準備刪除", PAL["orange"], PAL["white"], "⌫")
    glass(d, (x0 + 980, y0 + 90, x1 - 90, y0 + 1240), radius=54, fill=(255, 255, 255, 34))
    txt(d, (x0 + 1040, y0 + 160), "快速檢查", F["h1"])
    rows = [("右滑", "留下，之後不再打擾", PAL["mint"]), ("左滑", "準備刪除，稍後一次處理", PAL["orange"]), ("返回", "已選擇的內容會保存", (160, 215, 255))]
    yy = y0 + 330
    for a, b, c in rows:
        d.ellipse((x0 + 1040, yy + 8, x0 + 1110, yy + 78), fill=c)
        txt(d, (x0 + 1150, yy), a, F["h2"])
        txt(d, (x0 + 1150, yy + 70), b, F["body"], PAL["muted"])
        yy += 210
    return img


def shot03():
    img = bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    header(img, "不是只找重複", "四軸資訊價值讓建議更有差異化。")
    x0, y0, x1, y1 = frame(d)
    cards = [
        ("新奇度", "照片流中是否突兀", PAL["aqua"]),
        ("冗餘度", "附近是否很多相似內容", PAL["mint"]),
        ("效用", "收藏、編輯、品質與代表性", PAL["gold"]),
        ("風險", "避免重要或敏感內容誤刪", PAL["orange"]),
    ]
    for i, (title, sub, color) in enumerate(cards):
        col = i % 2
        row = i // 2
        bx = x0 + 80 + col * ((x1 - x0 - 220) // 2 + 60)
        by = y0 + 105 + row * 440
        bw = (x1 - x0 - 220) // 2
        glass(d, (bx, by, bx + bw, by + 340), radius=42, fill=(255, 255, 255, 36), outline=color + (140,))
        d.ellipse((bx + 52, by + 70, bx + 152, by + 170), fill=color)
        txt(d, (bx + 190, by + 70), title, F["h2"])
        txt(d, (bx + 190, by + 148), wrap(d, sub, F["body"], bw - 245), F["body"], PAL["muted"])
    txt(d, (x0 + 95, y0 + 1040), "只有「冗餘高或異常高、效用低、風險低」才會排到前面。", F["body_bold"])
    return img


def shot04():
    img = bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    header(img, "整組一次選", "進到詳細建議後，可以自由勾選可刪與不可刪。")
    x0, y0, x1, y1 = frame(d)
    txt(d, (x0 + 70, y0 + 70), "選擇照片與影片", F["h1"])
    pill(d, (x0 + 70, y0 + 180, x0 + 430, y0 + 295), "全選這組", (60, 115, 121, 220), PAL["white"], "☑")
    pill(d, (x0 + 470, y0 + 180, x0 + 720, y0 + 295), "清空", (50, 72, 76, 220), PAL["white"], "×")
    size = 250
    gap = 34
    startx = x0 + 75
    starty = y0 + 380
    idx = 0
    for r in range(3):
        for c in range(6):
            thumb(d, (startx + c * (size + gap), starty + r * (size + gap), startx + c * (size + gap) + size, starty + r * (size + gap) + size), seed=idx, selected=idx in [1, 4, 7, 11, 14])
            idx += 1
    glass(d, (x0 + 70, y0 + 1265, x1 - 70, y0 + 1465), radius=34, fill=(255, 255, 255, 34))
    txt(d, (x0 + 120, y0 + 1320), "已選 5 項，預估可省 680 MB", F["body_bold"])
    txt(d, (x0 + 120, y0 + 1385), "系統只給建議，最後由你決定。", F["body"], PAL["muted"])
    return img


def shot05():
    img = bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    header(img, "你確認才會刪", "按下刪除後，照片會進入 Apple 照片的最近刪除。")
    x0, y0, x1, y1 = frame(d)
    txt(d, (x0 + 70, y0 + 80), "準備刪除", F["h1"])
    txt(d, (x0 + 70, y0 + 175), "27 項 · 預估可省 1.58 GB", F["body"], PAL["muted"])
    glass(d, (x0 + 70, y0 + 290, x1 - 70, y0 + 600), radius=38, fill=(255, 255, 255, 34), outline=PAL["gold"] + (135,))
    txt(d, (x0 + 125, y0 + 355), "刪除後會進入照片 App「最近刪除」", F["body_bold"], PAL["gold"])
    txt(d, (x0 + 125, y0 + 430), "你仍可在系統保留期限內還原。App 不會永久清除。", F["body"], PAL["muted"])
    for i in range(8):
        thumb(d, (x0 + 78 + i * 205, y0 + 735, x0 + 238 + i * 205, y0 + 895), seed=i + 20, selected=True)
    pill(d, (x0 + 70, y0 + 1040, x1 - 70, y0 + 1195), "刪除選取項目", PAL["orange"], PAL["white"], "⌫")
    txt(d, ((x0 + x1) // 2, y0 + 1295), "不輸入確認文字，不自動刪。一次清楚完成。", F["small"], PAL["muted"], anchor="mm")
    return img


def shot06():
    img = bg().convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    header(img, "本機分析更安心", "不預設上傳照片、不用第三方 AI、不做廣告追蹤。")
    x0, y0, x1, y1 = frame(d)
    rows = [
        ("只在本機分析", "照片和影片不會因為掃描而上傳。", "I"),
        ("你確認前不會刪", "每次清理都由你手動選擇並按下刪除。", "H"),
        ("使用系統最近刪除", "刪除後可到照片 App 找回。", "T"),
        ("有操作紀錄", "重要動作保存在本機紀錄中。", "L"),
    ]
    y = y0 + 105
    for title, sub, icon in rows:
        glass(d, (x0 + 90, y, x1 - 90, y + 260), radius=38, fill=(255, 255, 255, 34))
        d.rounded_rectangle((x0 + 135, y + 60, x0 + 235, y + 160), radius=28, fill=PAL["mint"])
        txt(d, (x0 + 185, y + 111), icon, F["body_bold"], (8, 35, 39), anchor="mm")
        txt(d, (x0 + 285, y + 55), title, F["h2"])
        txt(d, (x0 + 285, y + 135), sub, F["body"], PAL["muted"])
        y += 315
    return img


def make_preview(files):
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    thumbs = [Image.open(p).convert("RGB").resize((204, 273)) for p in files]
    sheet = Image.new("RGB", (3 * 204, 2 * 273), (10, 24, 28))
    for i, im in enumerate(thumbs):
        sheet.paste(im, ((i % 3) * 204, (i // 3) * 273))
    sheet.save(PREVIEW_DIR / "preview-contact-sheet.jpg", quality=92)


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    shots = [
        ("01-ipad-home-one-tap.png", shot01),
        ("02-ipad-swipe-review.png", shot02),
        ("03-ipad-four-axis.png", shot03),
        ("04-ipad-group-select.png", shot04),
        ("05-ipad-delete-confirm.png", shot05),
        ("06-ipad-local-privacy.png", shot06),
    ]
    written = []
    for name, fn in shots:
        img = fn().convert("RGB")
        path = OUT / name
        img.save(path, "PNG", optimize=True)
        written.append(path)
        print(path)
    make_preview(written)
    zip_path = OUT.with_suffix(".zip")
    if zip_path.exists():
        zip_path.unlink()
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as z:
        for p in written:
            z.write(p, p.name)
    print(zip_path)


if __name__ == "__main__":
    main()
