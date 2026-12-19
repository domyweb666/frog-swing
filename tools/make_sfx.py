"""合成遊戲音效：方波、三角波、雜訊，輸出 16-bit 單聲道 44.1k 的 wav 到 assets/audio/。

執行：python tools/make_sfx.py
每個聲音合成完會依「聽感音量」（A 加權、最大聲的 50 毫秒）對齊到指定值，
要調大小聲改 SOUNDS 裡的分貝數就好。亂數種子固定，重跑結果一樣。
"""
import wave
from pathlib import Path

import numpy as np

RATE = 44100
PEAK_LIMIT = 0.85
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
rng = np.random.default_rng(7)


def _count(sec):
    return int(RATE * sec)


def tone(f0, f1, sec, shape="square", duty=0.5):
    """從 f0 滑到 f1 的音（等比滑動，聽起來才均勻）。"""
    t = np.arange(_count(sec)) / _count(sec)
    phase = np.cumsum(f0 * (f1 / f0) ** t) / RATE % 1.0
    if shape == "square":
        wave_ = np.where(phase < duty, 1.0, -1.0)
        return wave_ - wave_.mean()
    return 4.0 * np.abs(phase - 0.5) - 1.0


def noise(sec, hold):
    """復古主機那種顆粒雜訊：同一個亂數值維持 hold 個取樣，越大越低沉。"""
    n = _count(sec)
    return np.repeat(rng.uniform(-1.0, 1.0, n // hold + 1), hold)[:n]


def env(x, decay, attack=0.002):
    """快起、指數衰減，尾巴收到 0 才不會有爆音。"""
    t = np.arange(len(x)) / RATE
    fade = np.clip((len(x) - np.arange(len(x))) / _count(0.006), 0.0, 1.0)
    return x * np.clip(t / attack, 0.0, 1.0) * np.exp(-t / decay) * fade


def mix(*parts):
    """把 (開始秒數, 音量, 波形) 疊在一起。"""
    out = np.zeros(max(_count(at) + len(x) for at, _, x in parts))
    for at, gain, x in parts:
        out[_count(at):_count(at) + len(x)] += gain * x
    return out


def lowpass(x, cutoff):
    """一階低通，把方波太尖的高頻磨掉。"""
    freq = np.fft.rfftfreq(len(x) * 2, 1.0 / RATE)
    spec = np.fft.rfft(x, len(x) * 2) / (1.0 + 1j * freq / cutoff)
    return np.fft.irfft(spec)[:len(x)]


def loudness(x):
    """A 加權後，最大聲那 50 毫秒的 RMS（dB）。"""
    size = len(x) + _count(0.05)
    f2 = np.fft.rfftfreq(size, 1.0 / RATE) ** 2
    weight = 1.2589 * 12194.0 ** 2 * f2 ** 2 / (
        (f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194.0 ** 2))
    y = np.fft.irfft(np.fft.rfft(x, size) * weight, size)
    win = _count(0.05)
    power = np.convolve(y ** 2, np.ones(win) / win, "valid").max()
    return 10.0 * np.log10(power)


def notes(freqs, step, last, shape="square", duty=0.25):
    """一串短音，最後一個留長一點。"""
    parts = []
    for i, f in enumerate(freqs):
        sec = last if i == len(freqs) - 1 else step
        parts.append((i * step, 1.0, env(tone(f, f, sec, shape, duty), sec * 0.5)))
    return mix(*parts)


# 名字：(波形, 低通頻率, 目標音量 dB)
SOUNDS = {
    # 起跳：往上滑的方波
    "jump": (env(tone(240, 620, 0.14), 0.09), 5000, -20),
    # 吐舌：很短很輕的一彈，後面馬上會接黏住
    "tongue": (env(tone(700, 1500, 0.05, duty=0.25), 0.03), 5000, -26),
    # 黏住：一點雜訊當接觸，接一個往上的「啵」
    "stick": (mix((0.0, 0.5, env(noise(0.02, 5), 0.008)),
                  (0.005, 1.0, env(tone(330, 760, 0.08, "triangle"), 0.05))), 7000, -19),
    # 放開飛出：一陣風聲加往上滑的三角波
    "release": (mix((0.0, 0.5, env(noise(0.14, 7), 0.05, 0.02)),
                    (0.0, 0.7, env(tone(420, 880, 0.12, "triangle"), 0.06))), 4500, -23),
    # 撞到障礙物：一下硬的雜訊加往下掉的方波
    "hit": (mix((0.0, 1.0, env(noise(0.12, 9), 0.035)),
                (0.0, 0.7, env(tone(330, 90, 0.22), 0.09))), 4500, -16),
    # 掉進荊棘：三下窸窣，底下墊一個往下滑的音
    "thorns": (mix((0.0, 0.8, env(noise(0.09, 4), 0.03)),
                   (0.08, 0.65, env(noise(0.09, 6), 0.03)),
                   (0.17, 0.5, env(noise(0.12, 9), 0.04)),
                   (0.0, 0.6, env(tone(420, 100, 0.36), 0.16))), 4500, -17),
    # 破紀錄：Do Mi Sol Do
    "record": (notes([523.25, 659.25, 783.99, 1046.5], 0.08, 0.3), 5000, -19),
    # 再來一次：兩個短音
    "retry": (notes([392.0, 587.33], 0.055, 0.1, duty=0.5), 4500, -22),
    # 每 50 公尺：很輕的兩個高音
    "milestone": (notes([987.77, 1318.51], 0.06, 0.16, "triangle"), 6000, -24),
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (raw, cutoff, target) in SOUNDS.items():
        x = lowpass(raw, cutoff)
        x *= 10.0 ** ((target - loudness(x)) / 20.0)
        peak = np.abs(x).max()
        if peak > PEAK_LIMIT:
            raise SystemExit(f"{name} 峰值 {peak:.2f} 會破音，目標音量要調低")
        with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes((x * 32767.0).astype("<i2").tobytes())
        print(f"{name:10s} {len(x) / RATE * 1000:4.0f} ms  音量 {loudness(x):6.1f} dB  峰值 {peak:.2f}")


if __name__ == "__main__":
    main()
