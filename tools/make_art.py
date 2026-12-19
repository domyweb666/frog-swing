"""把生圖原稿變成遊戲用的像素圖。

生出來的「像素圖」其實沒有對齊格子，直接放進遊戲會糊。這支做四件事：
去背 → 縮到指定的格數（每格取最多的那個顏色）→ 收到固定色票 → 補一格粗的外框。
一顆像素存成 1x1，遊戲裡放大 3 倍。

用法：python tools/make_art.py [原稿資料夾] [輸出資料夾]
不給參數就用專案裡的「素材原圖」。青蛙另外由 make_frog.py 產生。
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

OUTLINE = (0x54, 0x38, 0x47)


def rgb(s):
    return [tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) for c in s.split()]


GREEN = rgb("73bf2e 9ce659 558022 e4fd8b")
PALETTES = {
    "leaf": GREEN,
    "log": GREEN + rgb("c98b4b a06a35 e3b778 f4dca4"),
    "flower": rgb("fad23f ffee9c f09a28 d8721e"),
    "saw": rgb("dfe6ec b4c0cc 8a97a8 e0503a a83226"),
    "spike": rgb("9a5fb0 c08ad2 6d3f86 dfe6ec b4c0cc 8a97a8"),
    "stump": GREEN + rgb("c98b4b a06a35 e3b778 7c4f2a e0503a ffffff"),
    "thorns": rgb("6d3f86 9a5fb0 4a2858 e6cdee"),
    "clouds": rgb("e9fbda d6f3cf"),
    "far": rgb("c3ecc9 a9dfc0 95d3b4"),
    "near": rgb("82de8c 6fcf7f 5cbd72 c9efb4 b7d9a0"),
}


def load(path):
    """讀圖並去背：有透明就用透明，沒有就拿四個角的顏色當背景色。"""
    im = Image.open(path).convert("RGBA")
    a = np.array(im).astype(np.int32)
    if (a[..., 3] < 16).mean() > 0.02:
        mask = a[..., 3] > 127
    else:
        key = a[2, 2, :3]
        mask = np.abs(a[..., :3] - key).sum(-1) > 110
        # 洋紅背景會在邊緣留粉紅，紅藍都遠高於綠的也算背景
        if key[0] > 200 and key[2] > 200 and key[1] < 90:
            r, g, b = a[..., 0], a[..., 1], a[..., 2]
            mask &= ~((r > 150) & (b > 150) & (g < 90))
    return a[..., :3], mask


def nearest(colours, palette):
    """用加權距離找最近的色票（人眼對綠色比較敏感）。"""
    p = np.array(palette)
    d = colours[..., None, :] - p
    return ((d * d) * np.array([2, 4, 3])).sum(-1).argmin(-1)


def pixelize(col, mask, size, palette, cover=0.5, outline=True):
    """縮成 size 格。每格裡先投票決定有沒有東西，再投票決定顏色。"""
    w, h = size
    H, W = mask.shape
    pal = list(palette)
    if outline and OUTLINE not in pal:
        pal.append(OUTLINE)
    idx = nearest(col, pal)
    out = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        y0, y1 = int(y * H / h), max(int((y + 1) * H / h), int(y * H / h) + 1)
        for x in range(w):
            x0, x1 = int(x * W / w), max(int((x + 1) * W / w), int(x * W / w) + 1)
            m = mask[y0:y1, x0:x1]
            if m.mean() < cover:
                continue
            votes = np.bincount(idx[y0:y1, x0:x1][m], minlength=len(pal))
            out[y, x, :3] = pal[int(votes.argmax())]
            out[y, x, 3] = 255
    return out


def add_outline(px, sides="lrtb"):
    """實體邊緣的那一圈改成外框色。sides 沒列到的邊（會接起來的）不描。"""
    solid = px[..., 3] > 0
    pad = np.pad(solid, 1)
    if "l" not in sides:
        pad[:, 0] = pad[:, 1]
    if "r" not in sides:
        pad[:, -1] = pad[:, -2]
    if "t" not in sides:
        pad[0] = pad[1]
    if "b" not in sides:
        pad[-1] = pad[-2]
    inner = pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    edge = solid & ~inner
    px[edge, :3] = OUTLINE
    return px


def drop_specks(px, least=6):
    """清掉離群的零星像素。"""
    lab, n = ndimage.label(px[..., 3] > 0, np.ones((3, 3)))
    for i in range(1, n + 1):
        if (lab == i).sum() < least:
            px[lab == i] = 0
    return px


def crop(col, mask):
    lab, n = ndimage.label(mask)
    if n > 1:
        sizes = ndimage.sum(mask, lab, range(1, n + 1))
        mask = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s > sizes.max() * 0.01])
    ys, xs = np.where(mask)
    s = np.s_[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    return col[s], mask[s]


def save(px, out, name):
    Image.fromarray(px, "RGBA").save(out / f"{name}.png")
    print(f"{name}: {px.shape[1]}x{px.shape[0]}")


def sprite(src, out, name, palette, size, sides="lrtb"):
    col, mask = crop(*load(src))
    px = pixelize(col, mask, size, PALETTES[palette])
    save(drop_specks(add_outline(px, sides)), out, name)


DIGITS = {
    "0": "01110 11011 11011 11011 11011 11011 01110",
    "1": "00110 01110 00110 00110 00110 00110 01111",
    "2": "11110 00011 00011 01110 11000 11000 11111",
    "3": "11110 00011 00011 01110 00011 00011 11110",
    "4": "11011 11011 11011 11111 00011 00011 00011",
    "5": "11111 11000 11000 11110 00011 00011 11110",
    "6": "01110 11000 11000 11110 11011 11011 01110",
    "7": "11111 00011 00011 00110 00110 01100 01100",
    "8": "01110 11011 11011 01110 11011 11011 01110",
    "9": "01110 11011 11011 01111 00011 00011 01110",
    "m": "00000 00000 00000 11110 10101 10101 10101",
}


def grow(mask, n=1, corners=True):
    return ndimage.binary_dilation(mask, np.ones((3, 3)) if corners else None, iterations=n)


def paint(shape, steps):
    """steps：由下往上疊的 (遮罩, 顏色)。"""
    px = np.zeros((*shape, 4), np.uint8)
    for m, c in steps:
        px[m] = (*c, 255)
    return px


def digits(out):
    """0 到 9 和 m，白字深色框，右下多一格影子。每格 14x18。"""
    sheet = np.zeros((18, 14 * len(DIGITS), 4), np.uint8)
    for i, rows in enumerate(DIGITS.values()):
        bits = np.array([[c == "1" for c in row] for row in rows.split()])
        m = np.zeros((18, 14), bool)
        m[1:15, 1:11] = np.kron(bits, np.ones((2, 2), bool))
        edge = grow(m)
        drop = np.roll(edge, 2, 0) | np.roll(edge, 1, 0)
        sheet[:, i * 14:(i + 1) * 14] = paint(m.shape, [(drop | edge, OUTLINE), (m, (255, 255, 255))])
    save(sheet, out, "digits")


def title(out, text="青蛙擺盪"):
    font = ImageFont.truetype("C:/Windows/Fonts/NotoSansTC-VF.ttf", 46)  # SIL OFL 授權
    font.set_variation_by_axes([800])
    m = np.zeros((66, 50 * len(text) + 16), bool)
    for i, (ch, tilt) in enumerate(zip(text, (5, -4, 4, -5))):
        im = Image.new("L", (64, 64), 0)
        ImageDraw.Draw(im).text((32, 32), ch, 255, font=font, anchor="mm")
        im = im.rotate(tilt, Image.BICUBIC)
        y = 1 + (i % 2) * 3 - 2
        cell = np.array(im) > 120
        x = 8 + i * 50 - 7
        ys = slice(max(y, 0), min(y + 64, 66))
        m[ys, x:x + 64] |= cell[ys.start - y:ys.stop - y]
    inner = grow(m, 1, False)
    white = grow(inner, 2)
    edge = grow(white, 1)
    drop = edge | np.roll(edge, 1, 0) | np.roll(edge, 2, 0)
    rows = np.arange(m.shape[0])[:, None]
    save(paint(m.shape, [(drop, OUTLINE), (white, (255, 255, 255)), (inner, OUTLINE), (m, GREEN[0]),
                         (m & (rows < 27), GREEN[1])]), out, "title")


def vote(size, pick, ss=8):
    """pick(x, y) 回傳色票索引（-1 是空的），每格切細投票後縮成像素。座標原點在圖中心。"""
    w, h = size
    ys, xs = np.mgrid[0:h * ss, 0:w * ss]
    idx = pick((xs + 0.5) / ss - w / 2, (ys + 0.5) / ss - h / 2)
    out = np.full((h, w), -1)
    for y in range(h):
        for x in range(w):
            c = np.bincount(idx[y * ss:(y + 1) * ss, x * ss:(x + 1) * ss].ravel() + 1)
            out[y, x] = c.argmax() - 1
    return out


def saw(out):
    """鋸齒要對準碰撞大小，直接照半徑算：12 個齒、深色外框、紅色軸心。"""
    pal = [OUTLINE] + PALETTES["saw"]

    def pick(x, y):
        rad, ang = np.hypot(x, y), np.arctan2(y, x)
        wave = np.abs((ang / (2 * np.pi) * 12) % 1 - 0.5) * 2
        rim = 8.6 + 4.2 * wave
        i = np.full(x.shape, -1)
        i[rad < rim] = 0
        i[rad < rim - 1.5] = 1
        i[(rad < rim - 1.5) & (x + y > 4)] = 2
        i[rad < 6.2] = 2
        i[(rad < 6.2) & (x + y > 2)] = 3
        i[rad < 4.4] = 0
        i[rad < 3.4] = 4
        i[(rad < 3.4) & (x + y > 1.5)] = 5
        return i

    idx = vote((25, 25), pick)
    save(paint(idx.shape, [(idx == i, c) for i, c in enumerate(pal)]), out, "saw")


def flower(out):
    """抓取點：六瓣黃花。"""
    pal = [OUTLINE] + PALETTES["flower"]

    def pick(x, y):
        i = np.full(x.shape, -1)
        petals = [(5.0 * np.cos(a), 5.0 * np.sin(a)) for a in np.arange(6) * np.pi / 3 + np.pi / 6]
        for grow_by, c in ((3.3, 0), (2.2, 1)):
            for px, py in petals:
                i[np.hypot(x - px, y - py) < grow_by] = c
        for px, py in petals:
            i[np.hypot(x - px + 0.7, y - py + 0.9) < 1.0] = 2
        i[np.hypot(x, y) < 3.3] = 4
        i[np.hypot(x + 0.4, y + 0.4) < 2.3] = 3
        return i

    idx = vote((17, 17), pick)
    save(paint(idx.shape, [(idx == i, c) for i, c in enumerate(pal)]), out, "flower")


def vine(out):
    """一段 24 格高的藤蔓，上下可以一直接下去。"""
    leaf = ["..ooo.", ".ohhgo", "ohgggo", "ogglo.", ".ooo.."]
    key = {"o": OUTLINE, "h": GREEN[1], "g": GREEN[0], "l": GREEN[2]}
    px = np.zeros((24, 17, 4), np.uint8)
    for x, c in zip(range(6, 11), "ohglo"):
        px[:, x] = (*key[c], 255)
    for top, flip in ((3, False), (15, True)):
        for dy, row in enumerate(leaf):
            row = row[::-1] if flip else row
            for dx, c in enumerate(row):
                if c != ".":
                    px[top + dy, dx + (1 if flip else 10)] = (*key[c], 255)
    save(px, out, "vine")


def tube(px, x0, x1, y0, y1, pal):
    """圓柱：左邊一條亮帶、右邊一條暗帶，四周一格外框。pal 是 (亮, 底, 暗)。"""
    w = x1 - x0
    for x in range(x0, x1):
        t = (x - x0) / (w - 1)
        c = pal[0] if 0.14 < t < 0.34 else pal[2] if t > 0.74 else pal[1]
        px[y0:y1, x] = (*c, 255)
    px[y0:y1, [x0, x1 - 1]] = (*OUTLINE, 255)
    px[y0, x0:x1] = (*OUTLINE, 255)
    if y1 <= px.shape[0]:  # 超出圖的代表還要往下接，底邊不描
        px[y1 - 1, x0:x1] = (*OUTLINE, 255)


def spike(out):
    """地刺柱：紫色圓柱加三根鋼刺。遊戲裡會把最底下一排往下拉長。"""
    mid, hi, lo, steel, steel2, _ = PALETTES["spike"]
    px = np.zeros((60, 25, 4), np.uint8)
    tube(px, 2, 23, 16, 61, (hi, mid, lo))
    tube(px, 0, 25, 8, 17, (hi, mid, lo))
    for c in (4, 12, 20):
        for y in range(9):
            half = y * 0.45
            for x in range(25):
                d = abs(x - c)
                if d <= half + 0.6:
                    edge = d > half - 0.5
                    px[y, x] = (*(OUTLINE if edge else steel if x <= c else steel2), 255)
    save(px, out, "spike")


def stump(out):
    """起始樹樁：平的草地頂面，下面是樹幹。第 1 排是青蛙踩的地方。"""
    pal = PALETTES["stump"]
    wood, wood_lo, wood_hi, crack, red, white = pal[4:10]
    px = np.zeros((62, 80, 4), np.uint8)
    tube(px, 4, 76, 8, 63, (wood_hi, wood, wood_lo))
    rng = np.random.default_rng(7)
    for _ in range(26):  # 樹皮的短直紋
        x, y, n = rng.integers(8, 72), rng.integers(16, 54), rng.integers(3, 8)
        px[y:y + n, x] = (*(crack if x > 56 else wood_lo), 255)
    # 草皮：下緣長短不一往下垂
    hang = [3, 4, 5, 5, 4, 3, 2, 3, 4, 4, 3, 2]
    for x in range(80):
        b = 8 + hang[(x // 2) % len(hang)]
        px[0:b, x] = (*GREEN[0], 255)
        px[1:4, x] = (*GREEN[1], 255)
        px[b - 2:b, x] = (*GREEN[2], 255)
        px[b, x] = (*OUTLINE, 255)
    px[0] = (*OUTLINE, 255)
    px[0:12, [0, 79]] = (*OUTLINE, 255)
    # 小紅菇
    cap = ["..ooooo..", ".orrwrro.", "orwrrrrro", "orrrrwrro", "ooooooooo", "..owwwo..", "..owwwo..", "..ooooo.."]
    key = {"o": OUTLINE, "r": red, "w": white}
    for dy, row in enumerate(cap):
        for dx, c in enumerate(row):
            if c != ".":
                px[33 + dy, 14 + dx] = (*key[c], 255)
    save(px, out, "stump")


def thorns(out):
    """底部荊棘：高高低低的尖刺，尖端淡色。左右邊都落在兩根刺中間，接起來沒有縫。"""
    mid, hi, dark, tip = PALETTES["thorns"]
    tops = [4, 1, 6, 2, 7, 0, 5, 3]
    w, h = 12 * len(tops), 24
    px = np.zeros((h, w, 4), np.uint8)
    for x in range(w):
        i, dx = x // 12, x % 12 - 5.5
        for y in range(h):
            half = (y - tops[i]) * 0.42
            if y >= tops[i] and abs(dx) < half + 0.6:
                if abs(dx) > half - 0.5 and y < 20:
                    c = OUTLINE
                elif y < tops[i] + 5:
                    c = tip
                else:
                    c = hi if dx < -half * 0.2 else mid
                px[y, x] = (*c, 255)
            if y >= 17 + (x // 3) % 2:
                px[y, x] = (*(OUTLINE if y == 17 + (x // 3) % 2 else dark), 255)
    save(px, out, "thorns")


def rings(out):
    """圈住下一個接點：ring_on 搆得到、ring_off 還太遠。"""
    yy, xx = np.mgrid[0:31, 0:31] - 15
    d = np.hypot(xx, yy)
    on = (d > 11.2) & (d < 13.6)
    save(paint(d.shape, [(grow(on, 1, False), OUTLINE), (on, (0xFF, 0x7B, 0xA5))]), out, "ring_on")
    save(paint(d.shape, [((d > 11.6) & (d < 12.7), (255, 255, 255))]), out, "ring_off")


def layer(src, out, name, palette, height):
    """背景層：240 格寬，只留剪影，下面補滿，左右翻面接起來就不會有縫。"""
    col, mask = load(src)
    ys = np.where(mask.mean(1) > 0.01)[0]
    col, mask = col[ys.min():], mask[ys.min():]
    px = pixelize(col, mask, (240, height), PALETTES[palette], outline=False)
    for x in range(240):
        filled = np.where(px[:, x, 3] > 0)[0]
        if len(filled) == 0:
            continue
        for y in range(filled[0], height):
            if px[y, x, 3] == 0:
                px[y, x] = px[y - 1, x]
    save(px, out, name)


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent.parent / "素材原圖"
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).parent.parent / "assets" / "art"
    out.mkdir(parents=True, exist_ok=True)
    digits(out)
    title(out)
    rings(out)
    saw(out)
    flower(out)
    vine(out)
    spike(out)
    stump(out)
    thorns(out)
    sprite(src / "anchor_leaf.png", out, "anchor_leaf", "leaf", (38, 16))
    sprite(src / "anchor_log.png", out, "anchor_log", "log", (48, 16))
    layer(src / "bg_clouds.png", out, "bg_clouds", "clouds", 56)
    layer(src / "bg_far.png", out, "bg_far", "far", 72)
    layer(src / "bg_near.png", out, "bg_near", "near", 48)


if __name__ == "__main__":
    main()
