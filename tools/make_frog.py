"""把一隻立體青蛙從 24 個方向算成像素圖，讓牠翻身時看得到肚皮和背。

青蛙由球和橢球拼成。每個姿勢繞著「屁股到頭」這條軸轉一圈，存成一列。
輸出：assets/art/frog.png（每格 48x48）和 scripts/player/frog_sheet.gd（格子說明與嘴巴位置）。

用法：python tools/make_frog.py

身體座標：u = 往頭頂、f = 往肚子與臉那面、s = 往身體側面。單位是遊戲裡的一顆像素（3 個世界單位）。
"""
import os
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).parent.parent
CELL = 48
TURNS = 24
SS = 6  # 每顆像素再切 6x6 去算，投票決定顏色

COLOURS = {
    "outline": (0x54, 0x38, 0x47),
    "g_hi": (0x9C, 0xE6, 0x59), "g": (0x73, 0xBF, 0x2E), "g_lo": (0x55, 0x80, 0x22),
    "b": (0xF1, 0xFF, 0xB5), "b_lo": (0xD3, 0xEC, 0x7E),
    "w": (0xFF, 0xFF, 0xFF), "w_lo": (0xD7, 0xE6, 0xE4),
    "k": (0x2E, 0x1E, 0x2B), "cheek": (0xF7, 0x8A, 0x5C),
    "mouth": (0xB8, 0x35, 0x4A),
}
NAMES = list(COLOURS)
RGB = np.array([COLOURS[n] for n in NAMES], np.uint8)
ID = {n: i for i, n in enumerate(NAMES)}
LIGHT = np.array([-0.45, 0.75, 0.5])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
BODY_R = np.array([9.0, 8.6, 9.4])


def lerp(a, b, t):
    return a + (b - a) * t


def mix(p, q, t):
    """兩個姿勢之間補間。"""
    return {k: (np.array(p[k], float) * (1 - t) + np.array(q[k], float) * t) for k in p}


# 每個姿勢：head 是抬頭角度；arm／leg 依序是 肩、手、髖、膝、腳（只寫一側，另一側鏡射）
READY = dict(head=0, open=0, squash=0.0, shoulder=(-3, 5, 6), hand=(-8, 8, 6),
             hip=(-4.5, -3, 7), knee=(-3.5, 1.5, 10), foot=(-8, 3.5, 10))
CROUCH = dict(READY, squash=0.10, knee=(-3.0, 2.5, 10.5))
RISE = dict(head=30, open=0.45, squash=-0.10, shoulder=(0, 6, 6), hand=(9, 12, 6),
            hip=(-6, -1, 5), knee=(-11, -2, 5.5), foot=(-18, -1, 5))
FALL = dict(head=26, open=0.5, squash=0.04, shoulder=(-1, 3, 8), hand=(2, 5, 16),
            hip=(-5, 0, 6), knee=(-7, 1, 12), foot=(-13, 2, 14))
SWING = dict(head=52, open=0.9, squash=-0.14, shoulder=(-2, 3, 8), hand=(-9, 5, 11),
             hip=(-7, 0, 4.5), knee=(-12, 1, 5), foot=(-17, 0.5, 5))
SWING_BACK = dict(SWING, hand=(-8, -2, 12), knee=(-11, -4, 5), foot=(-15, -8, 5))
SWING_FRONT = dict(SWING, hand=(-6, 10, 10), knee=(-11, 5, 5), foot=(-14, 10, 5))
DEAD = dict(head=12, open=0.45, squash=0.06, shoulder=(-1, 2, 8), hand=(3, 6, 15),
            hip=(-6, 0, 6), knee=(-10, 3, 9), foot=(-13, -2, 12))


def spheres_between(a, b, r0, r1, n=9):
    for i in range(n):
        t = i / (n - 1)
        yield lerp(a, b, t), lerp(r0, r1, t)


def build(pose, eye="open"):
    """回傳零件清單：(中心 ufs, 半徑 ufs, 材質, 群組)。"""
    parts = []
    sq = float(pose["squash"])
    body = BODY_R * np.array([1 - sq, 1 + sq * 0.6, 1 + sq * 0.6])
    parts.append((np.zeros(3), body, "body", 0))
    head = np.radians(float(pose["head"]))

    def on_head(deg, dist, s):
        a = np.radians(deg) + head
        return np.array([np.sin(a) * dist * body[0], np.cos(a) * dist * body[1], s])

    for side in (-1, 1):
        g = 1 if side < 0 else 2
        c = on_head(62, 0.92, 5.6 * side)
        # 眼睛長在頭的兩側，朝外又朝前，所以側面看得到一整顆、正面看得到兩顆、背面是眼皮
        gaze = np.array([np.sin(head + 0.15) * 0.8, np.cos(head + 0.15) * 0.8, 0.62 * side])
        gaze /= np.linalg.norm(gaze)
        parts.append((c, np.full(3, 5.4), ("eye", gaze, eye, head), 10 + g))
        m = np.array([1, 1, side])
        sh, ha = np.array(pose["shoulder"]) * m, np.array(pose["hand"]) * m
        hi, kn, fo = (np.array(pose[k]) * m for k in ("hip", "knee", "foot"))
        for p, r in spheres_between(sh, ha, 1.9, 1.5):
            parts.append((p, np.full(3, r), "limb", 20 + g))
        parts.append((ha, np.full(3, 2.1), "limb", 20 + g))
        for p, r in spheres_between(hi, kn, 3.2, 2.3):
            parts.append((p, np.full(3, r), "limb", 30 + g))
        for p, r in spheres_between(kn, fo, 2.0, 1.6):
            parts.append((p, np.full(3, r), "limb", 30 + g))
        parts.append((fo, np.full(3, 2.5), "limb", 30 + g))
    return parts, body, head


def basis(turn):
    """身體座標 → 畫面座標（x 右、y 上、z 朝鏡頭）。turn=0 是正側面朝右，90 度是肚子朝鏡頭。"""
    c, s = np.cos(turn), np.sin(turn)
    u = np.array([0.0, 1.0, 0.0])
    f = np.array([c, 0.0, s])
    side = np.array([-s, 0.0, c])
    return np.stack([u, f, side], 1)  # 每一欄是一條身體軸


def render(pose, turn, eye="open"):
    parts, body, head = build(pose, eye)
    B = basis(turn)
    n = CELL * SS
    ax = (np.arange(n) + 0.5) / SS - CELL / 2
    X, Y = np.meshgrid(ax, -ax)
    best = np.full((n, n), -1e9)
    mat = np.full((n, n), -1, np.int16)
    group = np.full((n, n), -1, np.int16)
    for c, r, m, g in parts:
        cs = B @ c
        # 在身體座標解 |(p - c)/r| = 1；射線 p = (X, Y, z)
        Binv = B.T / r[:, None]
        o = np.stack([X - cs[0], Y - cs[1], np.zeros_like(X)], -1) @ Binv.T
        d = Binv[:, 2]
        A = d @ d
        Bq = o @ d
        disc = Bq * Bq - A * ((o * o).sum(-1) - 1)
        hit = disc > 0
        z = np.where(hit, (-Bq + np.sqrt(np.maximum(disc, 0))) / A, 0) + cs[2]
        win = hit & (z > best)
        if not win.any():
            continue
        q = o[win] + (z[win] - cs[2])[:, None] * d  # 單位球上的點（身體座標）
        normal = (q / r) @ B.T
        normal /= np.linalg.norm(normal, axis=1, keepdims=True)
        light = normal @ LIGHT
        best[win] = z[win]
        mat[win] = shade(m, q, light, head, pose)
        group[win] = g
    return resolve(best, mat, group)


def shade(m, q, light, head, pose):
    out = np.full(len(q), ID["g"])
    out[light > 0.80] = ID["g_hi"]
    out[light < 0.02] = ID["g_lo"]
    if m == "limb":
        out[light > 0.80] = ID["g"]
        out[light > 0.90] = ID["g_hi"]
        return out
    u, f, s = q[:, 0], q[:, 1], q[:, 2]
    # 轉到臉的方向：up 是頭頂、front 是正前方
    front = np.cos(head) * f + np.sin(head) * u
    up = np.cos(head) * u - np.sin(head) * f
    if m == "body":
        belly = (f > 0.30 + 0.35 * np.abs(s) ** 2) & (u < 0.35) & (up < 0.02)
        out[belly] = np.where(light[belly] < -0.05, ID["b_lo"], ID["b"])
        cheek = ((np.abs(s) - 0.66) ** 2 + (up - 0.10) ** 2 < 0.028) & (front > 0)
        out[cheek] = ID["cheek"]
        op = float(pose["open"])
        line = (np.abs(up - 0.05 - 0.10 * s * s) < 0.055) & (front > 0.25) & (np.abs(s) < 0.60)
        out[line] = ID["outline"]
        if op > 0.05:
            rad = 0.20 + 0.28 * op
            d2 = (s / 1.15) ** 2 + (up - 0.02) ** 2
            hole = (d2 < rad * rad) & (front > 0)
            rim = (d2 < (rad + 0.11) ** 2) & (front > 0)
            out[rim] = ID["outline"]
            out[hole] = ID["mouth"]
        return out
    # 眼睛：前面是眼白，後面是綠色眼皮
    _, gaze, state, _ = m
    toward = q @ gaze
    white = toward > -0.12
    out[white] = np.where(light[white] < -0.1, ID["w_lo"], ID["w"])
    if state == "open":
        # 瞳孔是直條形
        ahead = np.cross(gaze, np.cross([np.cos(head), -np.sin(head), 0.0], gaze))
        tall = q @ (ahead / np.linalg.norm(ahead))
        wide = np.sqrt(np.maximum(1 - toward ** 2 - tall ** 2, 0))
        out[(toward > 0.2) & (np.abs(tall) < 0.46) & (wide < 0.25)] = ID["k"]
    elif state == "shut":
        out[white] = ID["g"]
        out[white & (np.abs(up) < 0.16)] = ID["outline"]
    elif state == "x":
        side = np.cross(gaze, [0, 0, 1.0])
        a, b = q @ side, q @ np.cross(gaze, side)
        x = (np.abs(np.abs(a) - np.abs(b)) < 0.22) & (np.abs(a) < 0.62) & (toward > 0.2)
        out[x] = ID["k"]
    return out


def resolve(depth, mat, group):
    """把細格投票縮成像素，再描外框和零件交界。"""
    px = np.full((CELL, CELL), -1)
    dz = np.full((CELL, CELL), -1e9)
    gp = np.full((CELL, CELL), -1)
    for y in range(CELL):
        for x in range(CELL):
            s = np.s_[y * SS:(y + 1) * SS, x * SS:(x + 1) * SS]
            m = mat[s]
            ok = m >= 0
            if ok.mean() < 0.5:
                continue
            votes = np.bincount(m[ok], minlength=len(NAMES)).astype(float)
            votes[ID["k"]] *= 1.3
            votes[ID["outline"]] *= 1.5
            px[y, x] = votes.argmax()
            gp[y, x] = np.bincount(group[s][ok]).argmax()
            dz[y, x] = np.median(depth[s][ok])
    solid = px >= 0
    out = px.copy()
    for y in range(CELL):
        for x in range(CELL):
            for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
                yy, xx = y + dy, x + dx
                if not (0 <= yy < CELL and 0 <= xx < CELL):
                    continue
                if not solid[y, x]:
                    if solid[yy, xx]:
                        out[y, x] = ID["outline"]
                elif solid[yy, xx] and gp[yy, xx] != gp[y, x] and dz[yy, xx] - dz[y, x] > 1.5:
                    # 後面那個零件的邊變深，前後才分得開；眼睛旁邊描成外框
                    out[y, x] = ID["outline"]
    img = np.zeros((CELL, CELL, 4), np.uint8)
    on = out >= 0
    img[on, :3] = RGB[out[on]]
    img[on, 3] = 255
    return img


def mouth_point(pose, turn):
    _, body, head = build(pose)
    p = basis(turn) @ np.array([np.sin(head) * body[0], np.cos(head) * body[1], 0.0]) * 0.8
    return round(float(p[0]), 1), round(float(-p[1]), 1)


def main():
    rows = []
    rows.append(("ready", [(READY, "open"), (CROUCH, "open"), (READY, "shut")]))
    for i in range(5):
        rows.append((f"flight{i}", (mix(RISE, FALL, i / 4), "open")))
    for i, (a, b, t) in enumerate([(SWING_BACK, SWING, 0), (SWING_BACK, SWING, 0.5), (SWING, SWING, 0),
                                   (SWING, SWING_FRONT, 0.5), (SWING, SWING_FRONT, 1)]):
        rows.append((f"swing{i}", (mix(a, b, t), "open")))
    rows.append(("dead", (DEAD, "x")))

    jobs = []
    for r, (name, spec) in enumerate(rows):
        for t in range(len(spec) if name == "ready" else TURNS):
            if name == "ready":
                jobs.append((r, t, spec[t][0], np.radians(30), spec[t][1]))
            else:
                jobs.append((r, t, spec[0], 2 * np.pi * t / TURNS, spec[1]))
    with Pool(min(8, max(os.cpu_count() // 2, 1))) as pool:
        cells = pool.starmap(render, [(p, a, e) for _, _, p, a, e in jobs], chunksize=8)

    sheet = np.zeros((CELL * len(rows), CELL * TURNS, 4), np.uint8)
    mouths = [[(0.0, 0.0)] * TURNS for _ in rows]
    for (r, t, pose, turn, _), img in zip(jobs, cells):
        sheet[r * CELL:(r + 1) * CELL, t * CELL:(t + 1) * CELL] = img
        mouths[r][t] = mouth_point(pose, turn)
    out = ROOT / "assets" / "art"
    out.mkdir(parents=True, exist_ok=True)
    Image.fromarray(sheet, "RGBA").save(out / "frog.png")

    gd = ["extends RefCounted", "## 由 tools/make_frog.py 產生，不要手改。",
          "## 每一列是一個姿勢，每一欄是繞著身體轉的角度（第 0 欄正側面朝右，往右依序轉向鏡頭）。", "",
          f"const CELL := {CELL}", f"const TURNS := {TURNS}",
          "const ROW_READY := 0", "const ROW_FLIGHT := 1", "const FLIGHT_STEPS := 5",
          "const ROW_SWING := 6", "const SWING_STEPS := 5", "const ROW_DEAD := 11",
          "## 嘴巴離格子中心多遠（單位：像素格），舌頭從這裡出來", "const MOUTH := ["]
    for line in mouths:
        gd.append("\t[" + ", ".join(f"Vector2({x}, {y})" for x, y in line) + "],")
    gd.append("]")
    (ROOT / "scripts" / "player" / "frog_sheet.gd").write_text("\n".join(gd) + "\n", encoding="utf-8")

    if len(sys.argv) > 1:  # 另存一張放大的預覽
        im = Image.fromarray(sheet, "RGBA")
        pick = [0, 2, 4, 6, 8, 10, 12, 15, 18, 21]
        prev = Image.new("RGBA", (CELL * len(pick), CELL * len(rows)), (0x4E, 0xC0, 0xCA, 255))
        for r in range(len(rows)):
            for i, t in enumerate(pick):
                c = im.crop((t * CELL, r * CELL, (t + 1) * CELL, (r + 1) * CELL))
                prev.alpha_composite(c, (i * CELL, r * CELL))
        prev.resize((prev.width * 3, prev.height * 3), Image.NEAREST).save(sys.argv[1])


if __name__ == "__main__":
    main()
