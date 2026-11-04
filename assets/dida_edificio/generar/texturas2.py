"""Compone las texturas finales a partir de las de Poly Haven (CC0) y las procedurales."""
import numpy as np, os, shutil
from PIL import Image
B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(B, "descargas", "texturas"); T = os.path.join(B, "texturas")
def ld(p, n=2048): return np.asarray(Image.open(p).convert("RGB").resize((n, n), Image.LANCZOS)).astype(float) / 255
def sv(a, nombre, modo="RGB"): Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), modo).save(os.path.join(T, nombre), quality=92) if nombre.endswith(".jpg") else Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), modo).save(os.path.join(T, nombre))
rng = np.random.default_rng(3)
def suave(res=2048, f=8):
    b = rng.random((f, f)); big = np.asarray(Image.fromarray((np.tile(b, (3, 3)) * 255).astype(np.uint8)).resize((res * 3 // (8 // f if f <= 8 else 1) if False else res * 3, res * 3), Image.BICUBIC)).astype(float) / 255
    return big[res:2 * res, res:2 * res]

# revoque: blanco sucio procedural + desconchones reales de worn_plaster_wall
proc = ld(os.path.join(T, "revoque_albedo.png")); worn = ld(os.path.join(D, "worn_plaster_wall_diff_2k.jpg"))
mx, mn = worn.max(2), worn.min(2); sat = (mx - mn) / np.maximum(mx, 1e-3)
m = np.clip((sat - np.percentile(sat, 86)) * 14, 0, 1) * np.clip((suave(2048, 4) - 0.50) * 5, 0, 1)
m = m[..., None]; print("desconchon medio", float(m.mean()))
lum = worn.mean(2, keepdims=True); detalle = 0.85 + 0.3 * (lum - lum.mean())
sv(np.minimum(proc * detalle * 1.32, 1.0) * (1 - m) + worn * 1.1 * m, "revoque2_albedo.jpg")
shutil.copy(os.path.join(D, "worn_plaster_wall_nor_2k.jpg"), os.path.join(T, "revoque2_normal.jpg"))
shutil.copy(os.path.join(D, "worn_plaster_wall_rough_2k.jpg"), os.path.join(T, "revoque2_rugosidad.jpg"))

# pasto: verde (leafy) mezclado con seco (withered) por manchas grandes
a = ld(os.path.join(D, "leafy_grass_diff_2k.jpg")); b = ld(os.path.join(D, "withered_grass_diff_2k.jpg"))
t = (np.clip((suave(2048, 6) - 0.55) * 1.8, 0, 1) * 0.5)[..., None]
sv((a * (1 - t) + b * 0.8 * t) * np.array([0.72, 1.08, 0.62]), "pasto2_albedo.jpg")
shutil.copy(os.path.join(D, "leafy_grass_nor_2k.jpg"), os.path.join(T, "pasto2_normal.jpg"))
shutil.copy(os.path.join(D, "leafy_grass_rough_2k.jpg"), os.path.join(T, "pasto2_rugosidad.jpg"))
# asfalto y concreto: tal cual
for src, dst, sat_k, luz in (("worn_asphalt", "asfalto2", 0.15, 0.85), ("concrete_pavement", "concreto2", 0.3, 1.25)):
    alb = ld(os.path.join(D, f"{src}_diff_2k.jpg")); g = alb.mean(2, keepdims=True)
    sv((g + (alb - g) * sat_k) * luz * np.array([0.97, 1.0, 1.03]), f"{dst}_albedo.jpg")
    for s_, d_ in (("nor", "normal"), ("rough", "rugosidad")):
        shutil.copy(os.path.join(D, f"{src}_{s_}_2k.jpg"), os.path.join(T, f"{dst}_{d_}.jpg"))
print("ok")
