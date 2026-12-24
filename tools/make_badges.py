"""成就徽章：十五顆圓牌，中間是數字或遊戲裡的圖。
輸出 assets/art/badges.png，每格 40x40，上排是拿到的、下排是還沒拿到的（灰底剪影）。
順序和 scripts/game/achievements.gd 的 LIST 一樣，兩邊要一起改。
用法：python tools/make_badges.py，再跑 godot --headless --path . --import
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).parent.parent
ART = ROOT / "assets/art"
FONT = ImageFont.truetype(str(ROOT / "assets/fonts/Cubic_11.ttf"), 12)
CELL = 40
FROG_CELL = 48
ICON_MAX = 27
INK = (84, 56, 71)
SHADOW = (130, 120, 84, 255)
# 牌子的顏色：底、亮邊、暗邊
METALS = {
    "銅": ((205, 127, 72), (240, 178, 120), (150, 84, 48)),
    "銀": ((190, 204, 214), (236, 243, 247), (128, 144, 160)),
    "金": ((250, 200, 60), (255, 238, 150), (200, 136, 30)),
    "灰": ((186, 180, 130), (200, 194, 146), (160, 152, 106)),
}
# 牌色, 中間放什麼（# 開頭是文字，其他是圖）
BADGES = [
    ("銅", "#10"), ("銅", "#50"), ("銀", "#100"), ("銀", "#200"), ("金", "#500"),
    ("銅", "翻身"), ("銀", "#x2"), ("金", "#x10"), ("銅", "鋸齒"), ("銀", "#5"),
    ("銀", "花"), ("銅", "死掉"), ("銅", "#-3"), ("銀", "#100"), ("銅", "藤蔓"),
]


def art(name):
    return Image.open(ART / name).convert("RGBA")


def frog(row, col):
    x, y = col * FROG_CELL, row * FROG_CELL
    return art("frog.png").crop((x, y, x + FROG_CELL, y + FROG_CELL))


def icon(kind):
    if kind.startswith("#"):
        text = kind[1:]
        im = Image.new("RGBA", (int(FONT.getlength(text)) + 2, 14))
        d = ImageDraw.Draw(im)
        d.fontmode = "1"
        d.text((1, 0), text, font=FONT, fill=INK)
        return im
    if kind == "鋸齒":
        return art("saw.png")
    if kind == "花":
        return art("flower.png")
    if kind == "翻身":
        return frog(4, 6).rotate(180)
    if kind == "死掉":
        return frog(11, 5)
    if kind == "藤蔓":
        im = Image.new("RGBA", (17, 26))
        im.alpha_composite(art("vine.png").crop((0, 0, 17, 14)), (0, 0))
        im.alpha_composite(art("flower.png"), (0, 9))
        return im
    raise SystemExit(f"不認得的圖：{kind}")


def fit(im):
    """裁掉空白，太大就縮到放得進牌子。"""
    im = im.crop(im.getbbox())
    k = min(1, ICON_MAX / max(im.size))
    if k == 1:
        return im
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.NEAREST)


def badge(metal, kind):
    base, light, dark = METALS[metal]
    im = Image.new("RGBA", (CELL, CELL))
    d = ImageDraw.Draw(im)
    d.ellipse((1, 1, 38, 38), fill=INK)
    d.ellipse((3, 3, 36, 36), fill=dark)
    d.ellipse((3, 3, 35, 34), fill=base)
    d.arc((5, 5, 33, 33), 190, 290, fill=light, width=2)
    pic = fit(icon(kind))
    if metal == "灰":
        pic = Image.composite(Image.new("RGBA", pic.size, SHADOW), Image.new("RGBA", pic.size), pic.getchannel("A"))
    im.alpha_composite(pic, ((CELL - pic.width) // 2, (CELL - pic.height) // 2))
    return im


sheet = Image.new("RGBA", (len(BADGES) * CELL, CELL * 2))
for i, (metal, kind) in enumerate(BADGES):
    sheet.alpha_composite(badge(metal, kind), (i * CELL, 0))
    sheet.alpha_composite(badge("灰", kind), (i * CELL, CELL))
sheet.save(ART / "badges.png")
print("徽章", sheet.size, len(BADGES), "顆")
