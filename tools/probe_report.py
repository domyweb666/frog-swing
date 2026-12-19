"""讀 tests/probe.tscn 量出來的 jsonl，算每一段的時機有多寬。

用法：python tools/probe_report.py sim/窗口*.jsonl [--show 種子:第幾段]

「方形窗口」：放手和按下可以同時差多少毫秒都還過得去（格子圖裡最大的那塊全過正方形的邊長）。
「照習慣」：35 到 55 度之間放手、放手後 0 到 0.5 秒之間隨便一刻按下，過得去的比例。
"""
import glob
import json
import statistics
import sys

TICK_MS = 1000.0 / 120.0
R_STEP = 2
P_STEP = 3


def square(rows, ok):
    """最大的全過正方形，回傳邊長（毫秒）。只看第一趟往前盪。"""
    grid = [[c in ok for c in r[3]] for r in rows if r[2] == 0]
    if not grid:
        return 0.0
    width = len(grid[0])
    best = 0.0
    run = [[0] * width for _ in grid]
    for y, row in enumerate(grid):
        n = 0
        for x in range(width):
            n = n + 1 if row[x] else 0
            run[y][x] = n
    for y in range(len(grid)):
        for x in range(width):
            w = run[y][x]
            h = 0
            yy = y
            while yy >= 0 and w > 0:
                w = min(w, run[yy][x])
                if w == 0:
                    break
                h += 1
                best = max(best, min(h * R_STEP, w * P_STEP) * TICK_MS)
                yy -= 1
    return best


def habit(rows, ok):
    hit = total = 0
    for r in rows:
        if r[2] != 0 or not 35.0 <= r[1] <= 55.0:
            continue
        for c in r[3][: int(60 / P_STEP) + 1]:
            total += 1
            hit += c in ok
    return hit / total if total else None


def pct(values, q):
    values = sorted(values)
    return values[min(len(values) - 1, int(len(values) * q))]


def main():
    args = sys.argv[1:]
    show = None
    if "--show" in args:
        at = args.index("--show")
        show = args[at + 1]
        del args[at : at + 2]
    segs = []
    for pattern in args:
        for path in glob.glob(pattern):
            with open(path, encoding="utf-8") as f:
                segs += [json.loads(line) for line in f if line.strip()]
    if show:
        seed, i = (int(v) for v in show.split(":"))
        for d in segs:
            if d["seed"] == seed and d["i"] == i:
                print({k: v for k, v in d.items() if k != "rows"})
                for r in d["rows"]:
                    print("  放手第%3d格 %6.1f度 第%d趟 %s%s" % (r[0], r[1], r[2] + 1, r[3], " <正解" if abs(r[0] - d["ref_r"]) <= 1 else ""))
        return
    buckets = [(0, 0), (1, 2), (3, 5), (6, 9), (10, 14), (15, 19), (20, 29), (30, 49), (50, 99)]
    print("段落 | 段數 | 方形窗口 沒障礙 中位/最差一成 | 方形窗口 有障礙 中位/最差一成 | 照習慣 沒障礙 | 照習慣 有障礙 | 有障礙不到120毫秒的比例")
    for lo, hi in buckets:
        part = [d for d in segs if lo <= d["i"] <= hi]
        if not part:
            continue
        bare = [square(d["rows"], "23") for d in part]
        real = [square(d["rows"], "3") for d in part]
        hb = [v for v in (habit(d["rows"], "23") for d in part) if v is not None]
        hr = [v for v in (habit(d["rows"], "3") for d in part) if v is not None]
        print("%d-%d | %d | %.0f / %.0f | %.0f / %.0f | %.0f%% | %.0f%% | %.0f%%" % (
            lo, hi, len(part), statistics.median(bare), pct(bare, 0.1), statistics.median(real), pct(real, 0.1),
            100 * statistics.mean(hb), 100 * statistics.mean(hr), 100 * sum(v < 120 for v in real) / len(real)))
    print()
    print("舌頭長度（黏住上一個接點時） | 段數 | 方形窗口 沒障礙 中位 | 有障礙 中位 | 照習慣 沒障礙")
    for lo, hi in [(0, 140), (140, 180), (180, 220), (220, 260), (260, 300), (300, 440)]:
        part = [d for d in segs if lo <= d["rope"] < hi]
        if part:
            hb = [v for v in (habit(d["rows"], "23") for d in part) if v is not None]
            print("%d-%d | %d | %.0f | %.0f | %.0f%%" % (lo, hi, len(part), statistics.median(square(d["rows"], "23") for d in part),
                statistics.median(square(d["rows"], "3") for d in part), 100 * statistics.mean(hb) if hb else 0))
    print()
    print("下一個接點比這個高多少（負的是比較低） | 段數 | 方形窗口 沒障礙 中位 | 照習慣 沒障礙")
    for lo, hi in [(-200, -60), (-60, -25), (-25, 25), (25, 60), (60, 200)]:
        part = [d for d in segs if lo <= d["from_y"] - d["to_y"] < hi]
        if part:
            hb = [v for v in (habit(d["rows"], "23") for d in part) if v is not None]
            print("%d～%d | %d | %.0f | %.0f%%" % (lo, hi, len(part), statistics.median(square(d["rows"], "23") for d in part), 100 * statistics.mean(hb) if hb else 0))


if __name__ == "__main__":
    main()
