"""App Store 商店截圖（iPhone 6.9 吋橫式 2868x1320）：遊戲原圖拉近、疊上標題，出五張 JPG 和一張總覽。
重跑，在專案根目錄：
  1. 出原圖：godot --path . --fixed-fps 120 --audio-driver Dummy --resolution 320x180 res://tests/store.tscn -- <原圖資料夾>
  2. 疊標題：python tools/store/make_store_shots.py <原圖資料夾>
截圖上不准寫「免費」「付費」「價格」（Apple 2.3.7）。
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.stdout.reconfigure(encoding="utf-8")
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tools/ios/store/6.9"
SHEET = Path(__file__).parent / "總覽（不用上傳）.jpg"
FONT = ImageFont.truetype(str(ROOT / "assets/fonts/Cubic_11.ttf"), 12)
W, H = 2868, 1320
INK, WHITE, YELLOW, GREEN = (84, 56, 71), (255, 255, 255), (255, 214, 74), (158, 232, 90)
BIG, SMALL = 20, 8  # 一顆字型像素放大幾倍
ROW = 17  # 兩句排成一排時放大幾倍（大場面中間都是重點，標題只能放最上面那條）

# 檔名, 原圖, 裁切（左, 上, 寬；原圖 3128x1440）, 標題位置（左, 上）, 標題兩行, 小字（None 就是兩句排成一排、不放小字）
SHOTS = [
    ("01-按住黏著放手飛出去", "swing", (330, 130, 2100), (1330, 540), [("按住黏著", WHITE), ("放手飛出去", YELLOW)], "一根手指就能玩"),
    ("02-從鋸齒中間穿過去", "saws", (560, 180, 2300), (1370, 560), [("鋸齒中間", WHITE), ("穿過去", YELLOW)], "擦到一點也算撞到"),
    ("03-飛得夠快整隻翻過去", "flip", (560, 240, 1900), (1330, 560), [("飛得夠快", WHITE), ("整隻翻過去", GREEN)], "再快一點，轉兩圈"),
    ("04-底下全是荊棘", "thorns", (500, 334, 2400), (1300, 400), [("別盪太低", WHITE), ("底下全是刺", YELLOW)], "舌頭越長，掃得越低"),
    ("05-破了紀錄整隻歡呼", "over", (0, 0, 3128), (580, 26), [("破了紀錄", WHITE), ("整隻歡呼", GREEN)], None),
]


def pixel_text(im, xy, text, size, fill):
    """用 12 點的像素字放大，外面描一圈深色，跟遊戲裡的字一樣。"""
    w = int(FONT.getlength(text)) + 8
    m = Image.new("1", (w, 20), 0)
    ImageDraw.Draw(m).text((3, 3), text, font=FONT, fill=1)
    m = m.convert("L")
    edge = m.filter(ImageFilter.MaxFilter(3))
    drop = Image.new("L", edge.size, 0)
    drop.paste(edge, (0, 1))
    for mask, color in ((drop, INK), (edge, INK), (m, fill)):
        big = mask.resize((w * size, 20 * size), Image.NEAREST)
        im.paste(color, (int(xy[0]) - 3 * size, int(xy[1]) - 3 * size), big)


def make(raw, crop, at, lines, sub):
    x, y, w = crop
    h = round(w * H / W)
    if y + h > raw.height or x + w > raw.width:
        raise SystemExit(f"裁切 {crop} 超出原圖 {raw.size}")
    im = raw.crop((x, y, x + w, y + h)).resize((W, H), Image.LANCZOS)
    if sub is None:
        for n, (text, color) in enumerate(lines):
            pixel_text(im, (at[0] + n * 53 * ROW, at[1]), text, ROW, color)
        return im
    for n, (text, color) in enumerate(lines):
        pixel_text(im, (at[0], at[1] + n * 14 * BIG), text, BIG, color)
    pixel_text(im, (at[0], at[1] + len(lines) * 14 * BIG + 20), sub, SMALL, WHITE)
    return im


def main(raw_dir):
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.jpg"):
        old.unlink()
    sw, gap = 1000, 20
    sh = round(sw * H / W)
    sheet = Image.new("RGB", (sw * 2 + gap * 3, sh * 3 + gap * 4), (245, 245, 245))
    for n, (name, raw, crop, at, lines, sub) in enumerate(SHOTS):
        im = make(Image.open(raw_dir / f"{raw}.png").convert("RGB"), crop, at, lines, sub)
        im.save(OUT / f"{name}.jpg", quality=95, subsampling=0)
        sheet.paste(im.resize((sw, sh), Image.LANCZOS), (gap + n % 2 * (sw + gap), gap + n // 2 * (sh + gap)))
        print(name, im.size)
    sheet.save(SHEET, quality=90)


main(Path(sys.argv[1]))
