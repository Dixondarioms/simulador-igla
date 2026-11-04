"""Textura del tronco de palma: gris claro con anillos de cicatrices de hojas y vetas verticales."""
import numpy as np, os, sys
from PIL import Image, ImageFilter
OUT = sys.argv[1]; rng = np.random.default_rng(11)
W, H = 512, 2048
ruido = np.asarray(Image.fromarray((rng.random((64, 16)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(float) / 255
fino = np.asarray(Image.fromarray((rng.random((512, 128)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(float) / 255
y = np.arange(H)[:, None] / H
anillos = (np.sin(y * 2 * np.pi * 55) * 0.5 + 0.5) ** 6          # 55 anillos a lo largo del tronco
anillos = anillos * (0.6 + 0.4 * ruido)
base = np.array([0.66, 0.63, 0.58])
alb = base * (0.80 + 0.30 * ruido[..., None]) * (0.92 + 0.12 * fino[..., None])
alb *= (1 - 0.35 * anillos[..., None])
musgo = np.clip((ruido - 0.62) * 4, 0, 1)[..., None] * (y > 0.5)[..., None]
alb = alb * (1 - 0.35 * musgo) + np.array([0.25, 0.3, 0.15]) * 0.35 * musgo
Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "palma_albedo.png"))
h = anillos * 0.9 + fino * 0.2
gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
n = np.dstack([-gx * 6, gy * 6, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray((np.clip(n * 0.5 + 0.5, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "palma_normal.png"))
print("ok")
