"""Letrero de la entrada: placa vino tinto, letras DIDA blancas y los dos escudos reales (carpeta referencias/)."""
import os, sys, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 2880, 630                      # 9,0 x 1,97 m
rng = np.random.default_rng(5)
# placa con leve veteado y degradado
ruido = np.asarray(Image.fromarray((rng.random((16, 72)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(float) / 255
base = np.array([112, 24, 44], float)
arr = base[None, None, :] * (0.88 + 0.22 * ruido[..., None])
arr[: int(H * 0.04)] *= 0.85; arr[-int(H * 0.05):] *= 0.8                     # bordes
placa = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert("RGBA")

def quitar_blanco(im, umbral=235):
    im = im.convert("RGBA"); a = np.asarray(im).copy()
    blanco = (a[..., :3] > umbral).all(2)
    from scipy import ndimage  # solo el blanco conectado con el borde es fondo
    lab, n = ndimage.label(blanco)
    borde = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    fondo = np.isin(lab, list(borde)); a[fondo, 3] = 0
    return Image.fromarray(a)

def poner(img, centro_x, alto):
    r = alto / img.height; im = img.resize((int(img.width * r), alto), Image.LANCZOS)
    placa.alpha_composite(im, (int(centro_x * W - im.width / 2), int((H - alto) / 2) + 6))

try:
    import scipy  # noqa
    amb = quitar_blanco(Image.open(os.path.join(B, "referencias", "escudo_aviacion_militar.png")))
except ImportError:                       # sin scipy: umbral simple
    amb = Image.open(os.path.join(B, "referencias", "escudo_aviacion_militar.png")).convert("RGBA")
    a = np.asarray(amb).copy(); a[(a[..., :3] > 240).all(2), 3] = 0; amb = Image.fromarray(a)
dida = Image.open(os.path.join(B, "referencias", "escudo_dida.webp")).convert("RGBA")
poner(amb, 0.175, int(H * 0.93)); poner(dida, 0.895, int(H * 0.93))

# letras blancas con volumen (sombra suave debajo, brillo arriba)
fuente = ImageFont.truetype("C:/Windows/Fonts/GOTHICB.TTF", int(H * 0.60))
letras = "DIDA"; sep = int(H * 0.17)
ancho = sum(fuente.getlength(c) for c in letras) + sep * 3
x = (W - ancho) / 2 + 0.01 * W; y = H * 0.19
cap = Image.new("RGBA", (W, H), (0, 0, 0, 0)); sombra = Image.new("RGBA", (W, H), (0, 0, 0, 0))
dc, ds = ImageDraw.Draw(cap), ImageDraw.Draw(sombra)
for c in letras:
    ds.text((x + 10, y + 14), c, font=fuente, fill=(0, 0, 0, 150)); dc.text((x, y), c, font=fuente, fill=(244, 242, 236, 255)); x += fuente.getlength(c) + sep
placa.alpha_composite(sombra.filter(ImageFilter.GaussianBlur(7))); placa.alpha_composite(cap)
placa.convert("RGB").save(os.path.join(B, "texturas", "letrero_albedo.png"))

# baldosa de la entrada (ceramica beige de 60 cm, 4x4 baldosas por imagen)
N = 2048; t = N // 4
b = np.ones((N, N, 3)) * np.array([0.80, 0.77, 0.72])
r2 = np.asarray(Image.fromarray((rng.random((N // 16, N // 16)) * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)).astype(float) / 255
b *= (0.94 + 0.10 * r2[..., None])
for k in range(4):
    b[k * t:k * t + 5, :] *= 0.55; b[:, k * t:k * t + 5] *= 0.55
Image.fromarray((np.clip(b, 0, 1) * 255).astype(np.uint8)).save(os.path.join(B, "texturas", "baldosa_albedo.jpg"), quality=92)
print("ok")
