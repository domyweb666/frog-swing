"""App 圖示：從青蛙圖表拿張開四肢的正面那格，放大貼在遊戲的天空色上。
輸出 assets/art/app_icon.png，1024x1024、沒有透明（App Store 不收有透明的圖示）。
用法：python tools/make_icon.py
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).parent.parent
CELL = 48
ROW, COL = 4, 6
SIZE = 1024
SKY = (78, 192, 202)
SCALE = 22

sheet = Image.open(ROOT / "assets/art/frog.png").convert("RGBA")
frog = sheet.crop((COL * CELL, ROW * CELL, (COL + 1) * CELL, (ROW + 1) * CELL))
frog = frog.crop(frog.getbbox())
frog = frog.resize((frog.width * SCALE, frog.height * SCALE), Image.NEAREST)
if frog.width > SIZE * 0.86 or frog.height > SIZE * 0.86:
    raise SystemExit(f"青蛙放大後 {frog.size} 超出圖示，調小 SCALE")
icon = Image.new("RGB", (SIZE, SIZE), SKY)
icon.paste(frog, ((SIZE - frog.width) // 2, (SIZE - frog.height) // 2), frog)
icon.save(ROOT / "assets/art/app_icon.png")
print("圖示", icon.size, "青蛙", frog.size)
