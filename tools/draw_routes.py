"""把生成器留的路線和障礙物畫成圖，檢查障礙物是不是放在路線外面。

用法：
  godot --headless --path . res://tests/probe.tscn -- out=sim/畫圖.jsonl seeds=1 seed=4242 segs=46 gen=1 draw=1
  python tools/draw_routes.py sim/畫圖.jsonl docs/障礙位置示意.png

每一列是連續六段。綠粗線是參考路線，淡綠是窗口裡早放晚放、早按晚按的八條，
藍線是上一段按得偏早偏晚的人會走的路，橘線是每次都 45 度放手會飛的路，紅色是鋸齒和地刺。
"""
import json
import sys

from PIL import Image, ImageDraw, ImageFont

SCALE = 0.5
ROWS = [(0, 5), (8, 13), (20, 25), (40, 45)]
ROW_H = int(720 * SCALE) + 46
GROUND_Y = 690.0
THORN_Y = GROUND_Y - 33.0
FONT_PATH = "C:/Windows/Fonts/msjh.ttc"


def main():
    src, out = sys.argv[1], sys.argv[2]
    with open(src, encoding="utf-8") as f:
        segs = [json.loads(line) for line in f if line.strip()]
    seed = segs[0]["seed"]
    segs = [d for d in segs if d["seed"] == seed and "draw" in d]
    font = ImageFont.truetype(FONT_PATH, 18)
    small = ImageFont.truetype(FONT_PATH, 14)
    width = 0
    rows = []
    for lo, hi in ROWS:
        part = [d for d in segs if lo <= d["i"] <= hi]
        if not part:
            continue
        x0 = part[0]["draw"]["from"][0] - 260.0
        x1 = part[-1]["draw"]["to"][0] + 320.0
        rows.append((lo, hi, part, x0))
        width = max(width, int((x1 - x0) * SCALE))
    img = Image.new("RGB", (width, ROW_H * len(rows) + 40), "#f4f1e8")
    d = ImageDraw.Draw(img)
    d.text((12, 8), "種子 %d：綠粗線＝參考路線，淡綠＝窗口裡的八條，藍＝上一段按偏早偏晚的人，橘＝每次 45 度放手，紅＝鋸齒與地刺" % seed, font=small, fill="#333333")
    for n, (lo, hi, part, x0) in enumerate(rows):
        top = 40 + n * ROW_H

        def at(p):
            return ((p[0] - x0) * SCALE, top + 36 + p[1] * SCALE)

        d.text((12, top + 6), "第 %d 到 %d 段" % (lo + 1, hi + 1), font=font, fill="#222222")
        d.line([at((x0, THORN_Y)), at((x0 + width / SCALE, THORN_Y))], fill="#7a4a2a", width=2)
        d.rectangle([at((x0, THORN_Y)), at((x0 + width / SCALE, 720))], fill="#d9c7a8")
        for seg in part:
            g = seg["draw"]
            for path in g["sides"]:
                d.line([at(p) for p in path], fill="#a9d6a0", width=2)
            for path in g["carried"]:
                d.line([at(p) for p in path], fill="#6aa5e8", width=2)
            for path in g["habits"]:
                if len(path) > 1:
                    d.line([at(p) for p in path], fill="#f0962e", width=2)
            if g["ref"]:
                d.line([at(p) for p in g["ref"]], fill="#1f8a34", width=4)
        for seg in part:
            g = seg["draw"]
            for kind, x, y, size in g["obstacles"]:
                if kind == 1:
                    a = at((x - size, y - size))
                    b = at((x + size, y + size))
                    d.ellipse([a, b], fill="#e0473a", outline="#7d1c14", width=2)
                else:
                    d.polygon([at((x - 22, GROUND_Y)), at((x + 22, GROUND_Y)), at((x, GROUND_Y - size))], fill="#e0473a", outline="#7d1c14")
            for key in ("from", "to"):
                x, y = g[key]
                a = at((x - 12, y - 12))
                b = at((x + 12, y + 12))
                d.ellipse([a, b], fill="#ffffff", outline="#222222", width=3)
            x, y = g["to"]
            label = "%d" % (seg["i"] + 2)
            d.text(at((x - 8, y - 52)), label, font=small, fill="#222222")
            if seg["trap"]:
                d.text(at((x - 150, 30)), "陷阱", font=small, fill="#b3261e")
    img.save(out)
    print("已存", out, img.size)


if __name__ == "__main__":
    main()
