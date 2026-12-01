"""Рисует шапку для форм и логотип склада (простые геометрические фигуры, без внешних картинок)."""
from PIL import Image, ImageDraw
from pathlib import Path

out = Path(__file__).resolve().parent.parent / "ресурсы"
S = 3  # рисуем в три раза крупнее и уменьшаем: края получаются гладкими


def crate(d, x, y, size, body, edge, strap):
    d.rounded_rectangle([x, y, x + size, y + size], radius=size // 12, fill=body, outline=edge, width=max(2, size // 22))
    d.rectangle([x + size * 0.42, y, x + size * 0.58, y + size], fill=strap)
    d.rectangle([x, y + size * 0.42, x + size, y + size * 0.58], fill=strap)


# ---------- шапки форм трех ширин (высота везде 150, ширина подбирается под форму)
def make_banner(W, name):
    H = 150
    img = Image.new("RGB", (W * S, H * S))
    px = img.load()
    left, right = (18, 44, 82), (38, 104, 168)
    for x in range(W * S):
        t = x / (W * S)
        c = tuple(int(left[i] + (right[i] - left[i]) * t) for i in range(3))
        for y in range(H * S):
            px[x, y] = c
    d = ImageDraw.Draw(img, "RGBA")
    shelf_left = W - 900
    if shelf_left < W * 0.45:
        shelf_left = int(W * 0.45)
    # полки стеллажа справа
    for x in range(shelf_left, W, 150):
        d.rectangle([x * S, 0, (x + 8) * S, H * S], fill=(255, 255, 255, 28))
    for y in (45, 100):
        d.rectangle([shelf_left * S, y * S, W * S, (y + 6) * S], fill=(255, 255, 255, 40))
    # ящики на полках: считаем от правого края
    boxes = [(60, 12, 48), (150, 12, 48), (240, 20, 40), (460, 12, 48), (630, 20, 40), (730, 12, 48),
             (90, 62, 34), (300, 56, 40), (400, 62, 34), (540, 56, 40), (680, 62, 34), (800, 56, 40)]
    for dx, y, size in boxes:
        x = shelf_left + dx
        if x + size < W:
            crate(d, x * S, y * S, size * S, (232, 178, 92, 235), (150, 100, 40, 255), (190, 130, 55, 255))
    d.rectangle([0, (H - 5) * S, W * S, H * S], fill=(0, 170, 160, 255))
    img = img.resize((W, H), Image.LANCZOS)
    img.save(out / name)


make_banner(975, "шапка_узкая.png")
make_banner(1500, "шапка_средняя.png")
make_banner(2250, "шапка_широкая.png")

# ---------- логотип: 256 x 256
N = 256
logo = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
d = ImageDraw.Draw(logo, "RGBA")
d.rounded_rectangle([0, 0, N * S, N * S], radius=48 * S, fill=(0, 150, 144, 255))
d.rounded_rectangle([10 * S, 10 * S, (N - 10) * S, (N - 10) * S], radius=40 * S, outline=(255, 255, 255, 90), width=3 * S)
crate(d, 58 * S, 120 * S, 70 * S, (250, 205, 120, 255), (140, 95, 35, 255), (200, 140, 60, 255))
crate(d, 130 * S, 120 * S, 70 * S, (250, 205, 120, 255), (140, 95, 35, 255), (200, 140, 60, 255))
crate(d, 94 * S, 52 * S, 70 * S, (250, 205, 120, 255), (140, 95, 35, 255), (200, 140, 60, 255))
logo = logo.resize((N, N), Image.LANCZOS)
logo.save(out / "логотип.png")
print("ok")
