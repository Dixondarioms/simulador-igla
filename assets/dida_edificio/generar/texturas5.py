"""Revoque blanco limpio y follaje de copa de arbol."""
import numpy as np, os, sys
from PIL import Image
B = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); T = os.path.join(B, "texturas")
rng = np.random.default_rng(21)
def val(res, f):
    b = rng.random((f, f)); big = np.asarray(Image.fromarray((np.tile(b, (3, 3)) * 255).astype(np.uint8)).resize((res * 3, res * 3), Image.BICUBIC)).astype(float) / 255
    return big[res:2 * res, res:2 * res]
def nor(h, k):
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    n = np.dstack([-gx * k, gy * k, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True); return n * 0.5 + 0.5
def sv(a, name, q=92): Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(os.path.join(T, name), quality=q)
N = 1024
g = 0.5 * val(N, 128) + 0.5 * val(N, 256)                      # grano fino de repello
sv(np.ones((N, N, 3)) * np.array([0.90, 0.90, 0.88]) * (0.975 + 0.05 * g[..., None]), "revoque3_albedo.jpg")
sv(np.ones((N, N)) * (0.88 + 0.06 * g), "revoque3_rugosidad.jpg")
sv(nor(g, 2.0), "revoque3_normal.jpg")
# follaje: verdes oscuros con hojas claras y huecos de sombra
F = 1024
a = val(F, 64); b = val(F, 192); c = val(F, 24)
v = 0.5 * a + 0.5 * b
verde_osc = np.array([0.035, 0.12, 0.03]); verde_cl = np.array([0.16, 0.30, 0.07]); amar = np.array([0.30, 0.34, 0.08])
t = np.clip((v - 0.35) * 2.4, 0, 1)[..., None]
alb = verde_osc * (1 - t) + verde_cl * t
alb = alb * (1 - 0.25 * np.clip((c - 0.6) * 3, 0, 1)[..., None]) + amar * 0.25 * np.clip((c - 0.6) * 3, 0, 1)[..., None] * t
sv(alb * (0.7 + 0.6 * b[..., None]), "follaje_albedo.jpg")
sv(nor(b * 0.8 + a * 0.4, 5.0), "follaje_normal.jpg")
print("ok")
