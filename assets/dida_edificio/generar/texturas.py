"""Genera las texturas PBR del edificio de la DIDA (numpy + PIL, sin descargas)."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
N = 2048

def ruido(res, octavas=5, persist=0.55, tile=True):
    """Ruido de valor multi-octava, repetible (tileable)."""
    total = np.zeros((res, res)); amp = 1.0; norm = 0.0
    for o in range(octavas):
        f = 4 * 2 ** o
        base = rng.random((f, f))
        img = Image.fromarray((base * 255).astype(np.uint8)).resize((res, res), Image.BICUBIC)
        # para que repita: hacer el borde continuo con wrap al reescalar
        a = np.asarray(Image.fromarray((np.tile(base, (3, 3)) * 255).astype(np.uint8)).resize((res * 3, res * 3), Image.BICUBIC)).astype(float) / 255
        a = a[res:2 * res, res:2 * res]
        total += a * amp; norm += amp; amp *= persist
    return total / norm

def guardar(arr, nombre, modo="RGB"):
    arr = np.clip(arr, 0, 1)
    Image.fromarray((arr * 255).astype(np.uint8), modo).save(os.path.join(OUT, nombre))

def normal_de_altura(h, fuerza=3.0):
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
    gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    n = np.dstack([-gx * fuerza, gy * fuerza, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5

# ---------- Revoque blanco sucio (4 m x 4 m por baldosa) ----------
g = ruido(N, 6)
fino = ruido(N, 3, 0.7)
base = np.array([0.80, 0.80, 0.77])
albedo = np.ones((N, N, 3)) * base
albedo *= (0.90 + 0.18 * g)[..., None]
# vetas verticales de suciedad (agua que corre)
cols = rng.random(N)
vetas = np.zeros((N, N))
for _ in range(70):
    x = rng.integers(0, N); w = rng.integers(6, 40); y0 = rng.integers(0, N // 2); largo = rng.integers(N // 4, N)
    perfil = np.linspace(1, 0.1, largo) * rng.uniform(0.3, 1.0)
    xs = np.arange(x - w, x + w) % N
    for yy in range(largo):
        vetas[(y0 + yy) % N, xs] = np.maximum(vetas[(y0 + yy) % N, xs], perfil[yy] * (1 - np.abs(np.arange(-w, w)) / w))
vetas = np.asarray(Image.fromarray((vetas * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))).astype(float) / 255
vetas *= (0.4 + 0.9 * ruido(N, 4))
albedo *= (1 - 0.30 * vetas)[..., None] * np.array([1.0, 1.0, 0.97])
# parches de pintura desprendida: muestran gris cemento y a veces ocre
parche = ruido(N, 5, 0.6)
mascara = np.clip((parche - 0.70) * 9, 0, 1)
mascara *= np.clip((ruido(N, 2) - 0.35) * 4, 0, 1)
cem = np.array([0.46, 0.45, 0.43]); ocre = np.array([0.38, 0.27, 0.18])
mezcla = np.clip((fino - 0.55) * 5, 0, 1)[..., None]
sub = cem * (1 - mezcla) + ocre * mezcla
albedo = albedo * (1 - mascara[..., None]) + sub * (0.8 + 0.4 * g[..., None]) * mascara[..., None]
guardar(albedo, "revoque_albedo.png")
rug = 0.80 + 0.15 * fino + 0.10 * mascara
guardar(rug, "revoque_rugosidad.png", "L")
alt = 0.5 * fino + 0.3 * g - 0.4 * mascara
guardar(normal_de_altura(alt, 6.0), "revoque_normal.png")

# ---------- Concreto de acera (2 m) ----------
g2 = ruido(N, 6); f2 = ruido(N, 3, 0.7)
c = np.ones((N, N, 3)) * np.array([0.60, 0.60, 0.58]) * (0.85 + 0.25 * g2)[..., None]
m = np.clip((ruido(N, 4) - 0.55) * 5, 0, 1)  # manchas de musgo
c = c * (1 - 0.35 * m[..., None]) + np.array([0.28, 0.33, 0.20]) * 0.35 * m[..., None]
# juntas de dilatacion cada mitad de baldosa
for k in (0, N // 2):
    c[k:k + 5, :, :] *= 0.55; c[:, k:k + 5, :] *= 0.55
guardar(c, "concreto_albedo.png")
guardar(0.85 + 0.1 * f2, "concreto_rugosidad.png", "L")
guardar(normal_de_altura(0.5 * f2 + 0.3 * g2, 5.0), "concreto_normal.png")

# ---------- Pasto seco venezolano (8 m) ----------
g3 = ruido(N, 7, 0.65); f3 = ruido(N, 6, 0.85)
verde = np.array([0.20, 0.30, 0.09]); seco = np.array([0.42, 0.37, 0.18]); tierra = np.array([0.30, 0.22, 0.12])
t = np.clip((g3 - 0.35) * 2.2, 0, 1)[..., None]
p = verde * (1 - t) + seco * t
tm = np.clip((ruido(N, 3) - 0.70) * 5, 0, 1)[..., None] * 0.55
p = p * (1 - tm) + tierra * tm
p *= (0.7 + 0.6 * f3)[..., None]
guardar(p, "pasto_albedo.png")
guardar(np.full((N, N), 0.95), "pasto_rugosidad.png", "L")
guardar(normal_de_altura(f3, 4.0), "pasto_normal.png")

# ---------- Techo de lamina acanalada oscura ----------
M = 1024
x = np.arange(M)[None, :].repeat(M, 0)
onda = np.sin(x / M * 2 * np.pi * 16) * 0.5 + 0.5
r = ruido(M, 5)
t = np.ones((M, M, 3)) * np.array([0.10, 0.11, 0.12]) * (0.8 + 0.5 * r)[..., None]
oxido = np.clip((ruido(M, 4) - 0.6) * 5, 0, 1)[..., None]
t = t * (1 - 0.6 * oxido) + np.array([0.28, 0.14, 0.08]) * 0.6 * oxido
guardar(t, "techo_albedo.png")
guardar(0.55 + 0.3 * r, "techo_rugosidad.png", "L")
guardar(normal_de_altura(onda * 0.8 + 0.1 * r, 5.0), "techo_normal.png")

# ---------- Poste rayado (diagonales rojo/blanco/verde) ----------
S = 512
yy, xx = np.mgrid[0:S, 0:S] / S
fase = ((xx * 1 + yy * 4) % 1.0)
img = np.zeros((S, S, 3))
img[fase < 0.33] = [0.82, 0.10, 0.12]
img[(fase >= 0.33) & (fase < 0.5)] = [0.9, 0.9, 0.88]
img[(fase >= 0.5) & (fase < 0.83)] = [0.12, 0.55, 0.22]
img[fase >= 0.83] = [0.9, 0.9, 0.88]
guardar(img, "poste_albedo.png")

# ---------- Letrero DIDA ----------
W, H = 2048, 480
im = Image.new("RGB", (W, H), (96, 36, 32))
d = ImageDraw.Draw(im)
# veteado de la placa
arr = np.asarray(im).astype(float) / 255
arr *= (0.9 + 0.2 * ruido(512, 4)[:H, :512].repeat(4, 1)[:, :W].astype(float)[..., None] if False else 1.0)
im = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
d = ImageDraw.Draw(im)
d.rectangle([6, 6, W - 7, H - 7], outline=(70, 22, 20), width=6)
f = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 340)
tw = d.textlength("DIDA", font=f)
# espaciado entre letras
x0 = (W - (tw + 3 * 70)) / 2
for ch in "DIDA":
    d.text((x0, 55), ch, font=f, fill=(236, 226, 205))
    x0 += d.textlength(ch, font=f) + 70

def escudo(cx, cy, r, c1, c2):
    # escudo estilizado (no reproduce el emblema oficial)
    pts = [(cx - r * 0.85, cy - r), (cx + r * 0.85, cy - r), (cx + r * 0.9, cy + r * 0.2), (cx, cy + r * 1.1), (cx - r * 0.9, cy + r * 0.2)]
    d.polygon(pts, fill=c1, outline=(190, 175, 140))
    d.polygon([(cx - r * 0.6, cy - r * 0.7), (cx + r * 0.6, cy - r * 0.7), (cx + r * 0.65, cy + r * 0.15), (cx, cy + r * 0.8), (cx - r * 0.65, cy + r * 0.15)], fill=c2)
    d.ellipse([cx - r * 0.3, cy - r * 0.35, cx + r * 0.3, cy + r * 0.25], outline=(210, 195, 150), width=6)
escudo(230, 240, 150, (38, 52, 74), (28, 38, 62))
escudo(W - 230, 240, 150, (30, 60, 110), (36, 80, 150))
im.save(os.path.join(OUT, "letrero_albedo.png"))
print("texturas listas en", OUT)
