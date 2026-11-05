"""Edificio de la DIDA (Maracay, 10.2430 N, 67.6534 O) -> GLB/FBX/blend + renders.

Uso:  blender -b --python modelo_dida.py -- <carpeta_salida>
Medidas estimadas de las fotos del usuario (metros). Marco: +X este (a lo largo
de la fachada), -Y es la fachada principal (con marquesina), +Z arriba.
"""
import bpy, bmesh, sys, os, math, random
from mathutils import Matrix, Vector, Euler

SALIDA = sys.argv[sys.argv.index("--") + 1]
TEX = os.path.join(SALIDA, "texturas")
os.makedirs(os.path.join(SALIDA, "renders"), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
escena = bpy.context.scene

# --------------------------------------------------------------- medidas
LX, LY = 24.0, 12.0            # bloque principal (largo x fondo)
ALTO = 7.6                      # hasta la losa del techo
PISO2 = 3.8                     # nivel del segundo piso
AX0, AX1, AY0, AY1, AALTO = -26.0, -14.5, -6.2, 0.3, 3.4   # anexo: habitacion SEPARADA, 7 m detras del bloque principal
HX, HY = LX / 2, LY / 2

# --------------------------------------------------------------- acumuladores
acc = {}          # nombre de material -> bmesh
uv_esc = {}       # nombre de material -> metros por repeticion (None = UV propio)

def bm_de(mat, esc=4.0):
    if mat not in acc:
        acc[mat] = bmesh.new()
        uv_esc[mat] = esc
    return acc[mat]

def caja(mat, c, s, rot=(0, 0, 0), esc=4.0, bm=None):
    bm = bm if bm is not None else bm_de(mat, esc)
    r = bmesh.ops.create_cube(bm, size=1.0)
    M = Matrix.Translation(c) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((s[0], s[1], s[2], 1))
    bmesh.ops.transform(bm, matrix=M, verts=r["verts"])
    return bm

# ---- caras del edificio: (objeto, eje normal, signo, plano)
CARAS = {
    "S": ("P", "y", -1, -HY), "N": ("P", "y", 1, HY),
    "E": ("P", "x", 1, HX),   "W": ("P", "x", -1, -HX),
    "aN": ("A", "y", 1, AY1), "aS": ("A", "y", -1, AY0), "aE": ("A", "x", 1, AX1), "aW": ("A", "x", -1, AX0),
}
cortes = {"P": bmesh.new(), "A": bmesh.new()}

def caja_cara(mat, cara, u, zc, w, h, t, off, bm=None, esc=4.0):
    """Caja en una cara: u = posicion a lo largo, zc = centro vertical, t = espesor
    sobre la normal, off = desplazamiento del centro hacia afuera."""
    _, eje, sg, plano = CARAS[cara]
    if eje == "y":
        c, s = (u, plano + sg * off, zc), (w, t, h)
    else:
        c, s = (plano + sg * off, u, zc), (t, w, h)
    return caja(mat, c, s, bm=bm, esc=esc)

def ventana(cara, u, sill, w, h, tipo="negro", ac=False):
    obj = CARAS[cara][0]
    zc = sill + h / 2
    caja_cara(None, cara, u, zc, w, h, 0.4, -0.1, bm=cortes[obj])            # hueco (0.3 m de nicho)
    caja_cara("Vidrio", cara, u, zc, w - 0.1, h - 0.1, 0.03, -0.22)          # vidrio
    mm = "Marco_acero" if tipo == "acero" else "Marco_negro"
    b = 0.07 if tipo == "acero" else 0.05
    caja_cara(mm, cara, u, sill + b / 2, w, b, 0.10, -0.16)
    caja_cara(mm, cara, u, sill + h - b / 2, w, b, 0.10, -0.16)
    caja_cara(mm, cara, u - w / 2 + b / 2, zc, b, h, 0.10, -0.16)
    caja_cara(mm, cara, u + w / 2 - b / 2, zc, b, h, 0.10, -0.16)
    if tipo == "acero":     # divisiones de la reja de acero
        nx = max(1, round(w / 0.55)); nz = max(1, round(h / 0.5))
        for i in range(1, nx):
            caja_cara(mm, cara, u - w / 2 + w * i / nx, zc, 0.035, h, 0.07, -0.18)
        for j in range(1, nz):
            caja_cara(mm, cara, u, sill + h * j / nz, w, 0.035, 0.07, -0.18)
    # antepecho de concreto
    caja_cara("Concreto", cara, u, sill - 0.03, w + 0.12, 0.06, 0.16, 0.02, esc=2.0)
    if ac and w >= 1.3:     # aire acondicionado de ventana: caja blanca con rejilla, dentro del hueco
        lados = {"izq": (-1,), "der": (1,), "ambos": (-1, 1)}[ac if isinstance(ac, str) else "der"]
        for sg in lados:
            ux = u + sg * (w / 2 - 0.5) if w >= 1.9 else u
            ah = min(0.62, h - 0.2)
            caja_cara("Pintura_blanca", cara, ux, sill + h / 2, 0.98, h - 0.12, 0.04, -0.2)              # tapa blanca al lado del vidrio
            caja_cara("Metal_blanco", cara, ux, sill + 0.12 + ah / 2, 0.8, ah, 0.5, -0.01)               # cuerpo
            caja_cara("Metal_gris", cara, ux, sill + 0.12 + ah * 0.46, 0.64, ah * 0.68, 0.03, 0.245)     # rejilla frontal
            caja_cara("Metal_oscuro", cara, ux, sill + 0.12 + ah * 0.46, 0.58, ah * 0.6, 0.02, 0.26)

def puerta(cara, u, w, h=2.1, mat="Puerta_blanca"):
    obj = CARAS[cara][0]
    caja_cara(None, cara, u, h / 2 + 0.0, w, h, 0.4, -0.1, bm=cortes[obj])
    caja_cara(mat, cara, u, h / 2, w - 0.08, h - 0.04, 0.05, -0.2)
    if w > 1.3:
        caja_cara("Marco_negro", cara, u, h / 2, 0.025, h - 0.04, 0.06, -0.17)  # unión de hojas
    caja_cara("Metal_gris", cara, u + w * 0.35, 1.0, 0.04, 0.16, 0.08, -0.15)   # manija

# ================================================================== BLOQUE PRINCIPAL
acc["P"] = bmesh.new(); uv_esc["P"] = 4.0
caja(None, (0, 0, ALTO / 2), (LX, LY, ALTO), bm=acc["P"])

# --- fachada principal (S): primer piso
ventana("S", -11.2, 0.9, 1.4, 2.3); ventana("S", -9.2, 0.9, 1.6, 2.4); ventana("S", -6.6, 1.5, 2.3, 1.2)
ventana("S", 6.0, 1.0, 3.0, 2.0); ventana("S", 9.8, 1.1, 3.8, 1.9)
# --- fachada principal: segundo piso
ventana("S", -10.8, 5.2, 1.7, 1.6); ventana("S", -7.6, 6.2, 3.2, 0.55); ventana("S", -4.6, 5.8, 2.0, 0.7)
ventana("S", -1.5, 5.15, 2.8, 1.4, ac="ambos")
ventana("S", 3.4, 5.2, 2.2, 1.5, ac="izq"); ventana("S", 7.4, 5.2, 4.2, 1.5, ac="ambos"); ventana("S", 10.9, 5.2, 1.8, 1.5)

# --- entrada: vitrina retranqueada con puerta de vidrio
EU, EW = -0.5, 5.0
caja_cara(None, "S", EU, 1.8, EW, 3.2, 1.3, -0.45, bm=cortes["P"])
caja_cara("Vidrio", "S", EU, 1.8, EW - 0.2, 3.0, 0.04, -0.75)
for k in range(-2, 3):
    caja_cara("Marco_negro", "S", EU + k * 0.95, 1.8, 0.06, 3.1, 0.08, -0.7)
caja_cara("Marco_negro", "S", EU, 3.1, EW, 0.07, 0.08, -0.7)
caja_cara("Marco_negro", "S", EU, 2.4, EW, 0.05, 0.08, -0.7)
caja_cara("Interior_oscuro", "S", EU + 0.1, 1.25, 1.9, 2.4, 0.04, -0.8)     # puerta abierta al interior
# plataforma de acceso y escalones
caja("Concreto", (0, -HY - 1.9, 0.25), (9.4, 3.8, 0.5), esc=2.0)
caja("Baldosa", (0, -HY - 1.9, 0.506), (9.2, 3.7, 0.012), esc=2.4)                  # ceramica beige del porche
for xm in (-3.6, 2.6):
    bmt = bm_de("Terracota", 1.0)
    q = bmesh.ops.create_cone(bmt, cap_ends=True, segments=14, radius1=0.2, radius2=0.28, depth=0.5)
    bmesh.ops.transform(bmt, matrix=Matrix.Translation((xm, -HY - 0.6, 0.75)), verts=q["verts"])
caja("Concreto", (0, -HY - 4.0, 0.17), (5.0, 0.45, 0.34), esc=2.0)
caja("Concreto", (0, -HY - 4.4, 0.085), (5.0, 0.45, 0.17), esc=2.0)

# --- banda marron entre pisos (fachada y costados)
caja("Pintura_marron", (0, -HY - 0.03, PISO2), (LX + 0.1, 0.1, 0.28))
caja("Pintura_marron", (HX + 0.03, 0, PISO2), (0.1, LY + 0.1, 0.28))
caja("Pintura_marron", (-HX - 0.03, 0, PISO2), (0.1, LY + 0.1, 0.28))

# --- costado oeste (corto): dos ventanas arriba, ventana chica abajo
ventana("W", 1.0, 4.95, 3.5, 1.7, ac="der")                  # ventanal de 3 hojas arriba
ventana("W", -3.4, 5.1, 1.2, 1.3)
ventana("W", -3.2, 1.1, 1.1, 1.7); ventana("W", 0.8, 1.1, 1.5, 1.7)
# --- costado este (corto): lado de las puertas, con revoque descascarado
puerta("E", -3.8, 1.0); ventana("E", -1.4, 1.1, 1.7, 1.5); puerta("E", 1.2, 1.8); ventana("E", 3.9, 1.1, 1.4, 1.5)
ventana("E", -1.5, 5.0, 1.4, 1.2); ventana("E", 3.6, 5.0, 1.4, 1.2)

# --- fachada posterior (N): rejas de acero marron abajo, cinta de ventanas arriba
for u in (-10.6, -7.6, -4.6, -1.6, 1.4, 4.4, 7.4):
    ventana("N", u, 1.1, 1.8, 2.0, "acero")
puerta("N", 10.2, 1.0)
for u, w in [(-9.2, 3.6), (-4.6, 3.6), (0.0, 3.6), (4.6, 3.6), (9.2, 3.0)]:
    ventana("N", u, 5.15, w, 1.4, "acero", ac="izq")
# ventana alta con rejas en el este del fondo, sobre el anexo
caja("Concreto", (-HX - 0.12, 4.4, 0.05), (0.5, 0.5, 0.1), esc=2.0)

# ================================================================== ANEXO (planta baja)
acc["A"] = bmesh.new(); uv_esc["A"] = 4.0
caja(None, ((AX0 + AX1) / 2, (AY0 + AY1) / 2, AALTO / 2), (AX1 - AX0, AY1 - AY0 + 0.01, AALTO), bm=acc["A"])
ventana("aN", -23.6, 1.7, 2.8, 0.9); ventana("aN", -20.0, 1.7, 2.8, 0.9)
ventana("aN", -17.6, 1.8, 0.7, 1.0); ventana("aN", -16.0, 1.8, 0.7, 1.0)
ventana("aS", -22.0, 1.7, 1.2, 0.9)
ventana("aW", -4.4, 1.7, 1.7, 0.9, ac="der"); ventana("aW", -1.9, 1.7, 1.7, 0.9, ac="der")
ventana("aW", -5.3, 1.9, 0.6, 0.6)
# techo del anexo: lamina oscura con ligera pendiente y alero
caja("Techo_anexo", ((AX0 + AX1) / 2, (AY0 + AY1) / 2 + 0.3, AALTO + 0.25), (AX1 - AX0 + 1.4, AY1 - AY0 + 1.4, 0.16), rot=(math.radians(-2.5), 0, 0), esc=4.0)
caja("Marco_negro", ((AX0 + AX1) / 2, AY1 + 0.6, AALTO + 0.02), (AX1 - AX0 + 1.4, 0.12, 0.3), esc=2.0)
for k in range(10):                                                                  # vigas del alero a la vista
    xv = AX0 + 0.4 + k * (AX1 - AX0 - 0.8) / 9
    caja("Marco_negro", (xv, AY1 + 0.35, AALTO + 0.05), (0.12, 0.9, 0.2), esc=1.0)
    caja("Marco_negro", (xv, AY0 - 0.35, AALTO + 0.05), (0.12, 0.9, 0.2), esc=1.0)
ventana("aE", -3.6, 1.1, 1.1, 1.1); puerta("aE", -1.2, 1.0, mat="Puerta_negra")
caja("Concreto", ((AX0 + AX1) / 2, (AY0 + AY1) / 2, 0.03), (AX1 - AX0 + 1.5, AY1 - AY0 + 1.5, 0.06), esc=2.5)   # borde de piedra pulida

# ================================================================== TECHO PRINCIPAL
caja("Concreto", (0, 0, ALTO + 0.07), (LX + 0.6, LY + 0.6, 0.14), esc=4.0)
fas = "Pintura_marron"
caja(fas, (0, -HY - 0.3, ALTO + 0.28), (LX + 0.7, 0.14, 0.5))
caja(fas, (0, HY + 0.3, ALTO + 0.28), (LX + 0.7, 0.14, 0.5))
caja(fas, (-HX - 0.3, 0, ALTO + 0.28), (0.14, LY + 0.7, 0.5))
caja(fas, (HX + 0.3, 0, ALTO + 0.28), (0.14, LY + 0.7, 0.5))
# alero del lado este con soffit acanalado oscuro (se ve en las fotos)
caja("Techo", (HX + 0.7, 0, ALTO - 0.05), (1.0, LY + 0.5, 0.1))

# ================================================================== MARQUESINA + LETRERO
MQ_W, MQ_D = 9.0, 3.8
caja("Concreto", (0, -HY - MQ_D / 2, 3.25), (MQ_W, MQ_D, 0.3), esc=3.0)             # losa
caja("Pintura_blanca", (0, -HY - MQ_D / 2, 3.08), (MQ_W - 0.1, MQ_D - 0.1, 0.04), esc=3.0)   # cielo raso
caja("Pintura_vino", (0, -HY - MQ_D + 0.05, 3.25), (MQ_W, 0.12, 0.34))           # viga frontal
# letrero: caja marron + plano con textura (DIDA + escudos)
SW, SH, SZ = 9.0, 2.1, 4.5
caja("Pintura_vino", (0, -HY - MQ_D + 0.1, SZ), (SW, 0.14, SH))
# postes (rayados) y guirnalda -> nodo aparte "Decoracion"
decor = {}
def poste(x):
    bm = bm_de("Poste", 1.0)
    r = bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=0.17, radius2=0.17, depth=3.1, calc_uvs=True)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, -HY - MQ_D + 0.25, 1.55 + 0.5 - 0.0)), verts=r["verts"])
poste(-MQ_W / 2 + 0.3); poste(MQ_W / 2 - 0.3)
def adorno(c, r, mat):
    bm = bm_de(mat, 1.0)
    q = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c), verts=q["verts"])
BOLAS = ["Bola_roja", "Bola_plata", "Bola_azul", "Bola_roja", "Bola_plata"]
yg = -HY - MQ_D + 0.28
n_sw, per = 0, 22          # sin guirnalda (se quitaron los adornos navidenos)
ancho_sw = (MQ_W - 0.4) / max(n_sw, 1)
for sw in range(n_sw):
    for i in range(per + 1):
        t = i / per; x = -MQ_W / 2 + 0.2 + sw * ancho_sw + t * ancho_sw
        z = 3.34 - 0.42 * 4 * t * (1 - t)
        adorno((x, yg, z), 0.13 + 0.03 * math.sin(i * 2.7), "Guirnalda")
        adorno((x + 0.05, yg + 0.1, z - 0.04), 0.1, "Guirnalda")
        if i % 4 == 2:
            adorno((x, yg + 0.02, z - 0.22), 0.085, BOLAS[(i // 4 + sw) % 5])
# parabola sobre la marquesina
def parabola(c, R=0.85, prof=0.28, rot=(math.radians(-55), 0, math.radians(15))):
    bm = bm_de("Metal_gris", 4.0)
    anillos, seg = 6, 28
    centro = bm.verts.new(Vector((0, 0, 0)))
    verts = [[centro] * seg]
    for i in range(1, anillos + 1):
        r = R * i / anillos
        verts.append([bm.verts.new(Vector((r * math.cos(2 * math.pi * k / seg), r * math.sin(2 * math.pi * k / seg),
                                           prof * (r / R) ** 2))) for k in range(seg)])
    for i in range(anillos):
        for k in range(seg):
            k2 = (k + 1) % seg
            if i == 0:
                bm.faces.new((centro, verts[1][k], verts[1][k2]))
            else:
                bm.faces.new((verts[i][k], verts[i + 1][k], verts[i + 1][k2], verts[i][k2]))
    M = Matrix.Translation(c) @ Euler(rot).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=M, verts=list({v for fila in verts for v in fila}))
parabola((-1.6, -HY - 2.3, 5.4), R=1.15, prof=0.42, rot=(math.radians(-62), 0, math.radians(8)))
caja("Metal_gris", (-1.6, -HY - 2.2, 4.3), (0.16, 0.16, 1.9))                       # mastil sobre la marquesina
for k in range(8):                                                                   # costillas del plato
    a = math.pi * k / 8
    caja("Metal_gris", (-1.6, -HY - 2.3, 5.4), (2.3, 0.03, 0.03), rot=(math.radians(-62), 0, math.radians(8) + a), esc=1.0)

# ================================================================== EQUIPOS DE TECHO Y ANTENAS
caja("Metal_oscuro", (11.2, 4.6, ALTO + 0.14 + 0.5), (1.1, 0.9, 1.0), esc=1.0)     # extractor negro
caja("Metal_oscuro", (11.7, -HY - 0.25, ALTO + 0.1), (0.5, 0.45, 0.3), esc=1.0)    # reflector en la esquina
caja("Metal_gris", (11.7, -HY - 0.25, ALTO + 0.3), (0.12, 0.45, 0.18), rot=(0, 0, 0))
for (x, y, hh) in [(-9.5, -4.0, 5.5), (-8.2, 3.5, 5.0), (9.0, 2.0, 6.0)]:
    caja("Metal_gris", (x, y, ALTO + 0.14 + hh / 2), (0.05, 0.05, hh), esc=1.0)
    for k, ancho in enumerate((1.6, 1.2, 0.9)):
        caja("Metal_gris", (x, y, ALTO + 0.14 + hh * (0.55 + 0.15 * k)), (ancho, 0.03, 0.03), rot=(0, 0, math.radians(20 + 25 * k)), esc=1.0)

# ================================================================== EQUIPOS EN EL SUELO
def split_ac(x, y, rotz=0):
    caja("Metal_blanco", (x, y, 0.38), (0.9, 0.35, 0.7), rot=(0, 0, rotz), esc=1.0)
    caja("Metal_oscuro", (x - math.sin(rotz) * 0.18, y - math.cos(rotz) * 0.18, 0.4), (0.55, 0.03, 0.5), rot=(0, 0, rotz), esc=1.0)
split_ac(-HX - 0.8, 4.4); split_ac(-HX - 0.8, 2.2); split_ac(-HX - 0.8, 0.4)
split_ac(AX1 + 0.35, AY1 - 1.2, math.radians(90)); split_ac(AX0 - 0.35, AY0 + 1.2, math.radians(90))
for (x, y) in [(-HX - 0.8, -0.6), (-HX - 0.6, -2.8)]:       # condensadoras grandes con rejilla
    caja("Metal_gris", (x, y, 0.5), (0.9, 0.9, 0.9), esc=1.0)
    caja("Metal_oscuro", (x, y, 0.97), (0.8, 0.8, 0.04), esc=1.0)

# ================================================================== ENTORNO (acera, camino, terreno)
CO = "Concreto"
caja(CO, (0, -HY - 0.6 - 3.8, 0.04), (LX + 2.0, 1.2, 0.08), esc=2.0) if False else None
caja(CO, (0, -HY - 1.0, 0.04), (LX + 2.0, 2.0, 0.08), esc=2.0)           # acera al frente
caja(CO, (-HX - 0.55, 0.0, 0.04), (1.1, LY, 0.08), esc=2.0)               # costado oeste
caja(CO, (-4.0, HY + 0.5, 0.04), (17.0, 1.0, 0.08), esc=2.0)              # acera fondo
caja(CO, (0, -HY - 4.4 - 5.0, 0.03), (3.6, 10.2, 0.06), esc=2.0)         # camino de entrada hasta la calle
caja(CO, (0, -HY - 4.4 - 0.6, 0.03), (6.0, 1.2, 0.06), esc=2.0)


# ================================================================== ALREDEDORES (fotos del usuario)
def a_malla(bm_dest, tmp, c, rz=0.0):
    M = Matrix.Translation(c) @ Euler((0, 0, rz)).to_matrix().to_4x4()
    bmesh.ops.transform(tmp, matrix=M, verts=tmp.verts)
    me = bpy.data.meshes.new("tmp"); tmp.to_mesh(me); tmp.free()
    bm_dest.from_mesh(me); bpy.data.meshes.remove(me)

def nave(c, w, d, hp, hc, mat_pared, mat_techo, rz=0.0, puertas=False):
    pared = bm_de(mat_pared, 4.0); techo = bm_de(mat_techo, 4.0)
    t = bmesh.new()
    caja(None, (0, 0, hp / 2), (w, d, hp), bm=t)
    for y in (-d / 2, d / 2):
        v = [t.verts.new(Vector(q)) for q in ((-w / 2, y, hp), (w / 2, y, hp), (0, y, hc))]
        try: t.faces.new(v)
        except ValueError: pass
    if puertas:
        n = 5; pw = w * 0.5 / n
        for i in range(n):
            caja(None, ((i - (n - 1) / 2) * pw, -d / 2 - 0.06, hp * 0.46), (pw - 0.12, 0.12, hp * 0.9), bm=t)
        caja(None, (w * 0.28, -d / 2 - 0.06, 1.05), (1.3, 0.13, 2.1), bm=t)
    a_malla(pared, t, c, rz)
    ang = math.atan2(hc - hp, w / 2); L = math.hypot(w / 2, hc - hp) + 0.5
    r = bmesh.new()
    for sg in (-1, 1):
        caja(None, (sg * (w / 4 + 0.15), 0, (hp + hc) / 2 + 0.1), (L, d + 1.0, 0.12), rot=(0, sg * ang, 0), bm=r)
    a_malla(techo, r, c, rz)

def palma(x, y, h, hojas=14, largo=4.6, tronco=0.3, giro=0.0, z0=0.0):
    """Palma real (tronco recto, capitel verde) si tronco >= 0.28; si no, cocotera (tronco curvo, hojas caidas)."""
    real = tronco >= 0.28
    rnd = random.Random(int(abs(x * 31 + y * 17) * 100))
    lean = 0.0 if real else rnd.uniform(0.8, 1.6) * min(1.0, h / 8.0)                     # desplazamiento lateral de la copa (m)
    dirl = rnd.uniform(0, 2 * math.pi)
    def eje(t):      # punto del eje del tronco a la altura relativa t (0..1)
        c = lean * t * t
        return Vector((x + c * math.cos(dirl), y + c * math.sin(dirl), z0 + h * t))
    # --- tronco: torno con base ensanchada y ligero abultamiento
    bm = bm_de("Palma_tronco", None)
    uvl = bm.loops.layers.uv.verify()
    anillos, seg = 24, 14
    filas = []
    for i in range(anillos + 1):
        t = i / anillos
        r = tronco * (1 + 0.55 * max(0, 1 - t * 9) ** 2 + (0.12 if real else 0.03) * math.sin(math.pi * min(t * 1.25, 1))) * (1 - 0.38 * t)
        c = eje(t)
        filas.append([bm.verts.new(c + Vector((r * math.cos(2 * math.pi * k / seg), r * math.sin(2 * math.pi * k / seg), 0))) for k in range(seg + 1)])
    for i in range(anillos):
        for k in range(seg):
            f = bm.faces.new((filas[i][k], filas[i][k + 1], filas[i + 1][k + 1], filas[i + 1][k]))
            for lp in f.loops:
                kk = [filas[i][k], filas[i][k + 1], filas[i + 1][k + 1], filas[i + 1][k]].index(lp.vert)
                lp[uvl].uv = ((k + (1 if kk in (1, 2) else 0)) / seg * 1.0, (i + (1 if kk >= 2 else 0)) / anillos * (h / 14.0))
    cima = eje(1.0)
    # --- capitel verde (palma real) o racimo de cocos (cocotera)
    if real:
        bc = bm_de("Palma_corona", 2.0)
        q = bmesh.ops.create_cone(bc, cap_ends=True, segments=12, radius1=tronco * 0.62, radius2=tronco * 0.5, depth=1.7)
        bmesh.ops.transform(bc, matrix=Matrix.Translation(cima + Vector((0, 0, 0.55))), verts=q["verts"])
        base_f = cima + Vector((0, 0, 1.3))
    else:
        bc = bm_de("Palma_corona", 2.0)
        for k in range(7):
            a = 2 * math.pi * k / 7
            q = bmesh.ops.create_icosphere(bc, subdivisions=1, radius=0.17)
            bmesh.ops.transform(bc, matrix=Matrix.Translation(cima + Vector((0.28 * math.cos(a), 0.28 * math.sin(a), -0.15 - 0.1 * (k % 2)))), verts=q["verts"])
        base_f = cima + Vector((0, 0, 0.2))
    # --- hojas pinnadas: raquis en arco + foliolos colgantes
    bh = bm_de("Palma_hoja", None)
    n_f = hojas if not real else max(10, hojas)
    for k in range(n_f):
        a = 2 * math.pi * k / n_f + giro + rnd.uniform(-0.15, 0.15)
        d = Vector((math.cos(a), math.sin(a), 0))
        L = largo * rnd.uniform(0.85, 1.15)
        subida = rnd.uniform(1.6, 2.4) if k % 3 else rnd.uniform(2.6, 3.4)          # las del centro apuntan mas arriba
        caida = (3.2 if real else 4.6) * rnd.uniform(0.85, 1.2)
        def P(t): return base_f + d * (L * t) + Vector((0, 0, subida * t - caida * t * t))
        nf = 22 if real else 18
        for j in range(nf):
            t = 0.12 + 0.86 * j / (nf - 1)
            p0, p1 = P(t), P(min(t + 0.02, 1.0))
            T = (p1 - p0).normalized()
            lado = Vector((-d.y, d.x, 0))
            ll = (1.35 if real else 1.1) * min(1.0, largo / 3.5) * (0.35 + 0.65 * math.sin(math.pi * min(0.15 + 0.85 * t, 1.0)))
            for sg in (-1, 1):
                dirf = (T * 0.55 + lado * sg * 0.85 + Vector((0, 0, -0.75 if real else -0.95))).normalized()
                w = 0.075 * min(1.0, largo / 3.5)
                v0 = bh.verts.new(p0 - T * w); v1 = bh.verts.new(p0 + T * w); v2 = bh.verts.new(p0 + dirf * ll + T * 0.01)
                try: bh.faces.new((v0, v1, v2))
                except ValueError: pass
        # raquis (nervio central) como cinta fina
        for j in range(8):
            t0, t1 = 0.0 + j / 8, (j + 1) / 8
            a0, a1 = P(t0), P(t1)
            lado = Vector((-d.y, d.x, 0)) * 0.025
            try: bh.faces.new((bh.verts.new(a0 - lado), bh.verts.new(a0 + lado), bh.verts.new(a1 + lado), bh.verts.new(a1 - lado)))
            except ValueError: pass

def arbusto(x, y, r, alto=None, mat="Arbusto"):
    bm = bm_de(mat, 4.0)
    q = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, r * 0.8)) @ Matrix.Diagonal((1, 1, alto or 0.85, 1)), verts=q["verts"])

def arbol(x, y, h=4.0, r=2.2):
    bm = bm_de("Palma_tronco", 2.0)
    q = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.22, radius2=0.14, depth=h)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, h / 2)), verts=q["verts"])
    arbusto(x, y, r, 0.8);
    bm2 = bm_de("Arbusto", 4.0)

def poste_luz(x, y, h=9.0):
    bm = bm_de("Poste_madera", 4.0)
    q = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.17, radius2=0.12, depth=h)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, h / 2)), verts=q["verts"])
    caja("Poste_madera", (x, y, h - 0.5), (2.2, 0.1, 0.1)); caja("Poste_madera", (x, y, h - 1.4), (1.6, 0.1, 0.1))
    caja("Metal_oscuro", (x + 0.5, y, h - 2.6), (0.45, 0.4, 0.8), esc=1.0)

YC = -26.5
caja("Asfalto", (0, YC, 0.03), (400, 12.0, 0.06), esc=6.0)
for sg in (-1, 1):
    caja("Pintura_blanca", (0, YC + sg * 5.7, 0.07), (400, 0.14, 0.02), esc=2.0); caja("Pintura_blanca", (0, YC + sg * 2.9, 0.07), (400, 0.1, 0.02), esc=2.0)
for x in range(-190, 190, 8):
    if abs(x) > 6: caja("Pintura_amarilla", (x + 2, YC, 0.07), (4.0, 0.14, 0.02), esc=2.0)
for i in range(-5, 6):
    caja("Pintura_blanca", (i * 0.62, YC, 0.075), (0.38, 11.0, 0.02), esc=2.0)
caja("Concreto", (-3.0, YC + 7.0, 0.06), (0.2, 2.2, 0.12), rot=(0, 0, math.radians(8)), esc=1.0)
caja("Concreto", (3.0, YC + 7.0, 0.06), (0.2, 2.2, 0.12), rot=(0, 0, math.radians(-8)), esc=1.0)
for sg in (-1, 1):
    caja("Concreto", (0, YC + sg * 6.1, 0.08), (400, 0.3, 0.16), esc=2.0)

nave((4.0, -67.0, 0), 40.0, 36.0, 9.0, 14.0, "Hangar_metal", "Hangar_metal", puertas=True)
bmc = bmesh.new()
segs, R, Ld = 14, 11.0, 46.0
anillos = []
for ia in range(segs + 1):
    a = math.pi * ia / segs
    anillos.append([bmc.verts.new(Vector((R * math.cos(a), y, R * 0.75 * math.sin(a)))) for y in (-Ld / 2, Ld / 2)])
for ia in range(segs):
    bmc.faces.new((anillos[ia][0], anillos[ia][1], anillos[ia + 1][1], anillos[ia + 1][0]))
for lado in (0, 1):
    try: bmc.faces.new([anillos[ia][lado] for ia in range(segs + 1)])
    except ValueError: pass
a_malla(bm_de("Hangar_cupula", 4.0), bmc, (-52.0, -62.0, 0), 0.0)
nave((58.0, -50.0, 0), 14.0, 34.0, 5.0, 8.0, "Pintura_beige", "Techo_verde", rz=math.radians(90))
caja("Pintura_beige", (44.0, -41.0, 1.6), (22.0, 5.0, 3.2))
# edificio de ladrillo (dormitorios) al oeste y atras, como se ve en las fotos
caja("Ladrillo", (-95.0, 30.0, 5.5), (46.0, 13.0, 11.0), esc=3.0)
for k in range(3):
    caja("Vidrio", (-95.0, 30.0 - 6.52, 2.0 + 3.4 * k), (42.0, 0.05, 1.2), esc=2.0)
# parqueadero techado (lamina) hacia el oeste-sur
caja("Techo", (-60.0, -40.0, 3.0), (30.0, 6.0, 0.12), esc=4.0)
for x in range(-72, -46, 6):
    caja("Metal_gris", (x, -37.0, 1.5), (0.1, 0.1, 3.0), esc=1.0); caja("Metal_gris", (x, -43.0, 1.5), (0.1, 0.1, 3.0), esc=1.0)
for sg in (-1, 1):
    caja("Metal_gris", (sg * 18.0, -14.0, 1.6), (0.12, 0.12, 3.2), esc=1.0)
    caja("Metal_gris", (sg * 18.0, -14.0, 3.25), (7.0, 0.6, 0.1), esc=1.0)
palma(-3.4, -42.0, 15.5, 14, 4.8, 0.32); palma(-1.2, -43.0, 17.5, 14, 5.0, 0.32); palma(1.0, -42.5, 13.0, 14, 4.6, 0.3)
palma(-3.6, -HY - 0.6, 0.9, 12, 0.9, 0.035, z0=0.5); palma(2.6, -HY - 0.6, 0.9, 12, 0.9, 0.035, z0=0.5)
palma(-23.0, -37.5, 8.5, 16, 4.8, 0.24); palma(-18.5, -38.0, 7.0, 16, 4.6, 0.24); palma(-14.0, -38.5, 3.2, 14, 3.0, 0.2)
palma(14.0, -38.0, 3.8, 14, 3.4, 0.2); palma(16.5, -38.5, 3.0, 14, 3.2, 0.2)
palma(-38.0, 22.0, 9.0, 16, 4.6, 0.24); palma(-33.0, 24.0, 7.0, 16, 4.4, 0.24)
pass
pass
caja("Carro_blanco", (-12.5, -37.5, 0.62), (4.3, 1.75, 0.75), esc=1.0)
caja("Carro_blanco", (-12.7, -37.5, 1.2), (2.3, 1.6, 0.55), esc=1.0)
caja("Vidrio", (-12.7, -37.5, 1.22), (2.35, 1.62, 0.42), esc=1.0)
for dx in (-1.4, 1.4):
    for dy in (-0.85, 0.85):
        caja("Metal_oscuro", (-12.5 + dx, -37.5 + dy, 0.32), (0.65, 0.22, 0.65), esc=1.0)
for x, y in ((-36.0, -34.0), (28.0, -34.0), (46.0, -34.0), (-44.0, 16.0)):
    poste_luz(x, y)
caja("Concreto", (21.0, -12.0, 0.35), (1.3, 1.3, 0.7), rot=(0, 0, 0.5), esc=1.0)
for x, y in ((-7.5, -17.0), (-11.0, -12.0), (11.0, -14.0), (13.0, -18.0), (-1.5, -19.0), (14.5, -10.0)):
    caja("Pintura_blanca", (x, y, 0.18), (0.14, 0.14, 0.36), esc=1.0)
# montanas lejanas (al sur y al este)
bmm = bm_de("Montana", 40.0)
nx, ny = 60, 8
vv = [[bmm.verts.new(Vector((-195 + 390 * i / nx, -195 + 70 * j / ny, 0))) for j in range(ny + 1)] for i in range(nx + 1)]
for i in range(nx + 1):
    for j in range(ny + 1):
        x = -195 + 390 * i / nx
        h = 26 + 12 * math.sin(x / 41.0) + 7 * math.sin(x / 19.0 + 1.3)
        vv[i][j].co.z = max(0.0, h) * (1 - j / ny) ** 1.2 - 2.0 * (j / ny)
for i in range(nx):
    for j in range(ny):
        bmm.faces.new((vv[i][j], vv[i + 1][j], vv[i + 1][j + 1], vv[i][j + 1]))

for sg in (-1, 1):
    caja("Concreto", (sg * 2.0, -HY - 9.9, 0.07), (0.2, 9.4, 0.14), esc=1.0)
    caja("Concreto", (sg * 8.5, -HY - 9.9, 0.07), (0.2, 9.4, 0.14), esc=1.0)
    caja("Concreto", (sg * 5.25, -HY - 14.7, 0.07), (6.7, 0.2, 0.14), esc=1.0)
# terreno base
caja("Pasto", (0, 4.0, -0.12), (400, 400, 0.2), esc=6.0)

# ================================================================== MATERIALES
def tex(nombre, srgb=True):
    img = bpy.data.images.load(os.path.join(TEX, nombre), check_existing=True)
    img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    return img

def material(nombre, color=(0.8, 0.8, 0.8), rug=0.8, met=0.0, tex_base=None, set_tex=None, doble=False):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    sal = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], sal.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = rug
    bsdf.inputs["Metallic"].default_value = met
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    if set_tex:     # (albedo, rugosidad, normal)
        a, r, n = set_tex
        ta = nt.nodes.new("ShaderNodeTexImage"); ta.image = tex(a)
        nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
        if r:
            tr = nt.nodes.new("ShaderNodeTexImage"); tr.image = tex(r, False)
            sp = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(tr.outputs["Color"], sp.inputs["Color"])
            nt.links.new(sp.outputs["Green"], bsdf.inputs["Roughness"])
        if n:
            tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = tex(n, False)
            nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = 0.8
            nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    m.use_backface_culling = not doble
    return m

MATS = {
    "P": material("Revoque", set_tex=("revoque3_albedo.jpg", "revoque3_rugosidad.jpg", "revoque3_normal.jpg")),
    "A": material("Revoque_anexo", set_tex=("revoque3_albedo.jpg", "revoque3_rugosidad.jpg", "revoque3_normal.jpg")),
    "Concreto": material("Concreto", set_tex=("concreto2_albedo.jpg", "concreto2_rugosidad.jpg", "concreto2_normal.jpg")),
    "Pasto": material("Pasto", set_tex=("pasto2_albedo.jpg", "pasto2_rugosidad.jpg", "pasto2_normal.jpg")),
    "Techo": material("Techo_lamina", set_tex=("techo_albedo.png", "techo_rugosidad.png", "techo_normal.png"), doble=True),
    "Vidrio": material("Vidrio_azul", color=(0.03, 0.17, 0.42), rug=0.06, met=0.35),
    "Marco_negro": material("Marco_aluminio_negro", color=(0.025, 0.025, 0.028), rug=0.45, met=0.6),
    "Marco_acero": material("Marco_acero_marron", color=(0.14, 0.055, 0.04), rug=0.55, met=0.5),
    "Pintura_marron": material("Pintura_marron", color=(0.13, 0.026, 0.026), rug=0.7),
    "Pintura_blanca": material("Pintura_blanca", color=(0.8, 0.8, 0.78), rug=0.9),
    "Puerta_blanca": material("Puerta_metalica", color=(0.78, 0.78, 0.76), rug=0.6, met=0.2),
    "Interior_oscuro": material("Interior_oscuro", color=(0.01, 0.012, 0.015), rug=0.5),
    "Metal_gris": material("Metal_gris", color=(0.55, 0.56, 0.57), rug=0.5, met=0.7, doble=True),
    "Metal_blanco": material("Metal_blanco", color=(0.85, 0.85, 0.85), rug=0.45, met=0.1),
    "Metal_oscuro": material("Metal_oscuro", color=(0.035, 0.037, 0.04), rug=0.5, met=0.5),
    "Guirnalda": material("Guirnalda", color=(0.02, 0.09, 0.035), rug=0.85),
    "Bola_roja": material("Bola_roja", color=(0.6, 0.02, 0.02), rug=0.2, met=0.6),
    "Bola_plata": material("Bola_plata", color=(0.8, 0.8, 0.82), rug=0.15, met=0.9),
    "Bola_azul": material("Bola_azul", color=(0.05, 0.15, 0.6), rug=0.2, met=0.6),
    "Pintura_vino": material("Pintura_vino", color=(0.2, 0.025, 0.045), rug=0.6),
    "Baldosa": material("Baldosa", set_tex=("baldosa_albedo.jpg", None, None), rug=0.3),
    "Terracota": material("Terracota", color=(0.45, 0.19, 0.1), rug=0.8),
    "Techo_anexo": material("Techo_anexo", color=(0.03, 0.09, 0.04), rug=0.5, met=0.3, doble=True),
    "Puerta_negra": material("Puerta_negra", color=(0.02, 0.02, 0.022), rug=0.5, met=0.4),
    "Asfalto": material("Asfalto", set_tex=("asfalto2_albedo.jpg", "asfalto2_rugosidad.jpg", "asfalto2_normal.jpg")),
    "Pintura_amarilla": material("Pintura_amarilla", color=(0.65, 0.5, 0.05), rug=0.8),
    "Hangar_metal": material("Hangar_metal", color=(0.5, 0.52, 0.54), rug=0.5, met=0.55, doble=True),
    "Hangar_cupula": material("Hangar_cupula", color=(0.7, 0.72, 0.74), rug=0.55, met=0.4, doble=True),
    "Pintura_beige": material("Pintura_beige", color=(0.62, 0.58, 0.45), rug=0.85),
    "Techo_verde": material("Techo_verde", color=(0.18, 0.4, 0.2), rug=0.5, met=0.4, doble=True),
    "Palma_tronco": material("Palma_tronco", rug=0.85, set_tex=("palma_albedo.png", None, "palma_normal.png")),
    "Palma_corona": material("Palma_corona", color=(0.2, 0.36, 0.08), rug=0.6),
    "Palma_hoja": material("Palma_hoja", color=(0.035, 0.16, 0.03), rug=0.45, doble=True),
    "Arbusto": material("Arbusto", color=(0.04, 0.14, 0.05), rug=0.9),
    "Poste_madera": material("Poste_madera", color=(0.2, 0.15, 0.1), rug=0.9),
    "Carro_blanco": material("Carro_blanco", color=(0.8, 0.8, 0.8), rug=0.3, met=0.4),
    "Montana": material("Montana", color=(0.2, 0.3, 0.28), rug=1.0),
    "Ladrillo": material("Ladrillo", set_tex=("ladrillo_albedo.jpg", "ladrillo_rugosidad.jpg", "ladrillo_normal.jpg")),
    "Poste": material("Columna_blanca", color=(0.86, 0.86, 0.84), rug=0.7),
}

# letrero (plano con textura)
mats_letrero = material("Letrero_DIDA", set_tex=("letrero_albedo.png", None, None), rug=0.6)

# ================================================================== OBJETOS
col = bpy.data.collections.new("DIDA"); escena.collection.children.link(col)
raiz = bpy.data.objects.new("DIDA_Edificio", None); col.objects.link(raiz)
entorno = bpy.data.objects.new("DIDA_Entorno", None); col.objects.link(entorno)
decoracion = bpy.data.objects.new("DIDA_Decoracion", None); col.objects.link(decoracion)

def proyectar_uv(bm, esc):
    uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for lp in f.loops:
            p = lp.vert.co
            if ax == 0:   uv = (p.y, p.z)
            elif ax == 1: uv = (p.x, p.z)
            else:         uv = (p.x, p.y)
            lp[uvl].uv = (uv[0] / esc, uv[1] / esc)

def a_objeto(nombre, bm, mat, esc, padre):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if esc:
        proyectar_uv(bm, esc)
    me = bpy.data.meshes.new(nombre); bm.to_mesh(me); bm.free()
    me.materials.append(mat)
    ob = bpy.data.objects.new(nombre, me)
    col.objects.link(ob); ob.parent = padre
    return ob

def con_huecos(clave, nombre):
    bm = acc.pop(clave)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(nombre); bm.to_mesh(me); bm.free()
    muro = bpy.data.objects.new(nombre, me); col.objects.link(muro)
    cb = cortes[clave]
    mc = bpy.data.meshes.new("cortes_" + clave); cb.to_mesh(mc); cb.free()
    cut = bpy.data.objects.new("cortes_" + clave, mc); col.objects.link(cut)
    bpy.context.view_layer.objects.active = muro
    mod = muro.modifiers.new("huecos", "BOOLEAN")
    mod.operation = "DIFFERENCE"; mod.object = cut; mod.solver = "EXACT"; mod.use_self = True; mod.use_hole_tolerant = True
    bpy.ops.object.modifier_apply(modifier="huecos")
    bpy.data.objects.remove(cut)
    bm2 = bmesh.new(); bm2.from_mesh(muro.data)
    bpy.data.objects.remove(muro)
    return bm2

for clave, nombre, mat in (("P", "Muros_bloque_principal", MATS["P"]), ("A", "Muros_anexo", MATS["A"])):
    bm = con_huecos(clave, nombre)
    a_objeto(nombre, bm, mat, 3.0, raiz)

NOMBRES = {"Concreto": "Concreto_techo_marquesina_accesos", "Pasto": "Terreno_base", "Techo": "Techo_lamina",
           "Vidrio": "Vidrios", "Marco_negro": "Marcos_aluminio", "Marco_acero": "Marcos_acero",
           "Pintura_marron": "Bandas_y_fascias", "Pintura_blanca": "Cielo_marquesina", "Puerta_blanca": "Puertas",
           "Interior_oscuro": "Interior_acceso", "Asfalto": "Calle", "Pintura_amarilla": "Marcas_calle", "Hangar_metal": "Hangar_enfrente", "Hangar_cupula": "Hangar_cupula", "Pintura_beige": "Nave_techo_verde_paredes", "Techo_verde": "Nave_techo_verde", "Palma_tronco": "Palmas_troncos", "Palma_corona": "Palmas_capiteles", "Palma_hoja": "Palmas_hojas", "Arbusto": "Arbustos", "Poste_madera": "Postes_luz", "Carro_blanco": "Auto_blanco", "Montana": "Montanas", "Ladrillo": "Edificio_ladrillo", "Metal_gris": "Equipos_metal", "Metal_blanco": "Equipos_split",
           "Metal_oscuro": "Equipos_oscuros", "Guirnalda": "Guirnalda", "Bola_roja": "Bolas_rojas", "Bola_plata": "Bolas_plata", "Bola_azul": "Bolas_azules", "Pintura_vino": "Letrero_y_viga", "Baldosa": "Porche_baldosa", "Terracota": "Macetas", "Techo_anexo": "Techo_habitacion", "Puerta_negra": "Puerta_habitacion", "Poste": "Columnas_marquesina"}
for clave, bm in list(acc.items()):
    if clave in ("P", "A"):
        continue
    padre = decoracion if clave in ("Guirnalda", "Bola_roja", "Bola_plata", "Bola_azul") else (entorno if clave in ("Pasto","Asfalto","Pintura_amarilla","Hangar_metal","Hangar_cupula","Pintura_beige","Techo_verde","Palma_tronco","Palma_corona","Palma_hoja","Arbusto","Poste_madera","Carro_blanco","Montana","Ladrillo") else raiz)
    esc = {"Pasto": 4.0, "Asfalto": 5.0, "Concreto": 2.5, "Ladrillo": 3.0}.get(clave, uv_esc[clave])
    a_objeto(NOMBRES.get(clave, clave), bm, MATS[clave], esc, padre)

# letrero con textura: plano al frente de la caja marron
me = bpy.data.meshes.new("Letrero_DIDA")
yL = -HY - MQ_D + 0.1 - 0.075
v = [(-SW / 2, yL, SZ - SH / 2), (SW / 2, yL, SZ - SH / 2),
     (SW / 2, yL, SZ + SH / 2), (-SW / 2, yL, SZ + SH / 2)]
me.from_pydata(v, [], [(0, 1, 2, 3)]); me.update()
uvl = me.uv_layers.new()
for lp, uv in zip(me.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
    uvl.data[lp.index].uv = uv
me.materials.append(mats_letrero)
ob = bpy.data.objects.new("Letrero", me); col.objects.link(ob); ob.parent = raiz
for p in me.polygons: p.use_smooth = False
if me.polygons[0].normal.y > 0:       # normal hacia -Y
    me.flip_normals()

for o in col.objects:
    if o.type == "MESH":
        for p in o.data.polygons:
            p.use_smooth = False


# ================================================================== ARBOLES REALES (Poly Haven CC0, reducidos)
import random
DESC = os.path.join(SALIDA, "descargas", "modelos")

def _cargar_arbol_descargado(clave, ratio, altura):
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(DESC, clave, clave + "_1k.gltf"))
    nuevos = [o for o in bpy.data.objects if o not in antes]
    malla = [o for o in nuevos if o.type == "MESH"][0]
    bpy.ops.object.select_all(action="DESELECT")
    malla.parent = None
    for o in nuevos:
        if o is not malla: bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = malla; malla.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    md = malla.modifiers.new("red", "DECIMATE"); md.ratio = ratio
    bpy.ops.object.modifier_apply(modifier="red")
    zs = [v.co.z for v in malla.data.vertices]; xs = [v.co.x for v in malla.data.vertices]; ys = [v.co.y for v in malla.data.vertices]
    malla.data.transform(Matrix.Translation((-(max(xs) + min(xs)) / 2, -(max(ys) + min(ys)) / 2, -min(zs))))
    k = altura / (max(zs) - min(zs)); malla.data.transform(Matrix.Scale(k, 4))
    escena.collection.objects.unlink(malla) if malla.name in escena.collection.objects else None
    for c in list(malla.users_collection): c.objects.unlink(malla)
    print("arbol", clave, "tris", sum(len(p.vertices) - 2 for p in malla.data.polygons))
    return malla


def crear_arbol(nombre, semilla, alto, ancho, tipo):
    """Arbol de copa ancha (saman) o redondeada (mango): tronco, ramas y masas de follaje irregulares."""
    rnd = random.Random(semilla); bm = bmesh.new()
    zt = alto * (0.42 if tipo == "saman" else 0.32)
    q = bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=ancho * 0.045, radius2=ancho * 0.026, depth=zt)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((0, 0, zt / 2)), verts=q["verts"])
    for f in bm.faces: f.material_index = 0
    for k in range(5):
        az = 2 * math.pi * k / 5 + rnd.uniform(-0.3, 0.3); tilt = math.radians(rnd.uniform(30, 55)); L = ancho * rnd.uniform(0.28, 0.4)
        q = bmesh.ops.create_cone(bm, cap_ends=True, segments=7, radius1=ancho * 0.02, radius2=ancho * 0.009, depth=L)
        M = Matrix.Translation((0, 0, zt * 0.8)) @ Euler((0, 0, az)).to_matrix().to_4x4() @ Euler((0, tilt, 0)).to_matrix().to_4x4() @ Matrix.Translation((0, 0, L / 2))
        bmesh.ops.transform(bm, matrix=M, verts=q["verts"])
    for f in bm.faces: f.material_index = 0
    if tipo == "saman":
        n, centro, rad = 34, Vector((0, 0, alto - ancho * 0.2)), (ancho * 0.42, ancho * 0.42, ancho * 0.17)
    else:
        n, centro, rad = 22, Vector((0, 0, alto * 0.62)), (ancho * 0.38, ancho * 0.38, alto * 0.30)
    for i in range(n):
        while True:
            d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
            if d.length <= 1: break
        pos = centro + Vector((d.x * rad[0], d.y * rad[1], d.z * rad[2]))
        r = ancho * rnd.uniform(0.15, 0.24)
        antes = set(bm.faces)
        q = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
        for v in q["verts"]:
            v.co *= 1.0 + rnd.uniform(-0.16, 0.16); v.co.z *= 0.72
        bmesh.ops.transform(bm, matrix=Matrix.Translation(pos), verts=q["verts"])
        for f in set(bm.faces) - antes: f.material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    proyectar_uv(bm, 2.0)
    me = bpy.data.meshes.new(nombre); bm.to_mesh(me); bm.free()
    me.materials.append(material("Corteza", color=(0.17, 0.13, 0.10), rug=0.9))
    me.materials.append(material("Follaje", rug=0.8, set_tex=("follaje_albedo.jpg", None, "follaje_normal.jpg"), doble=True))
    for pl in me.polygons: pl.use_smooth = pl.material_index == 1
    return bpy.data.objects.new(nombre, me)

ARB_BASE = {"a": crear_arbol("Arbol_saman", 3, 13.0, 17.0, "saman"), "b": crear_arbol("Arbol_mango", 9, 8.0, 8.5, "mango")}
ARBOLES = [  # (tipo, x, y, escala, giro)
    ("a", -32.0, -12.0, 1.9, 10), ("b", -29.0, -22.0, 1.5, 80), ("a", -40.0, -6.0, 1.6, 200),
    ("b", -19.0, -20.0, 1.0, 150), ("a", 24.0, -12.0, 1.3, 40), ("b", 32.0, -4.0, 1.7, 120),
    ("a", 20.0, 16.0, 1.4, 300), ("b", -9.0, 22.0, 1.3, 60), ("a", -40.0, 20.0, 1.8, 250),
    ("b", 40.0, 12.0, 1.5, 330), ("a", -14.0, -38.0, 1.1, 20), ("b", 10.0, -39.0, 1.0, 100),
    ("a", -12.0, -43.0, 1.6, 140), ("b", 52.0, -30.0, 1.2, 10), ("a", -55.0, -30.0, 1.5, 70),
]
for i, (t, x, y, k, g) in enumerate(ARBOLES):
    ob = bpy.data.objects.new("Arbol_%02d" % i, ARB_BASE[t].data)
    ob.location = (x, y, 0); ob.rotation_euler = (0, 0, math.radians(g)); kk = k * (0.62 if t == "a" else 0.85); ob.scale = (kk, kk, kk)
    col.objects.link(ob); ob.parent = entorno


# ================================================================== VEGETACION DE FAB (Quixel Megascans + banano), licencia Fab Standard
DESC_FAB = os.path.join(SALIDA, "descargas")

def importar_fab(ruta, conservar=None, altura=None, tam_tex=1024):
    """Importa un glTF/GLB, deja solo las mallas pedidas (o todas), las une en una pieza, la centra en XY,
    apoya en Z=0 y la escala a 'altura' metros. Devuelve la malla base (sin collection)."""
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=ruta)
    nuevos = [o for o in bpy.data.objects if o not in antes]
    mallas = [o for o in nuevos if o.type == "MESH" and (conservar is None or o.name in conservar)]
    bpy.context.view_layer.update()
    mats_mundo = {o: o.matrix_world.copy() for o in mallas}     # posicion/rotacion que heredaban del padre del glTF
    bpy.ops.object.select_all(action="DESELECT")
    for o in mallas:
        o.parent = None
        o.matrix_world = mats_mundo[o]
        o.select_set(True)
    for o in nuevos:
        if o not in mallas: bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = mallas[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(mallas) > 1: bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    vs = [v.co for v in ob.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    k = (altura / (mx.z - mn.z)) if altura else 1.0
    ob.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z)))
    for c in list(ob.users_collection): c.objects.unlink(ob)
    for im in bpy.data.images:                     # texturas mas livianas para el GLB
        if im.size[0] > tam_tex and "Billboard" not in im.name:
            im.scale(tam_tex, tam_tex)
    print("fab", os.path.basename(ruta), "tris", sum(len(q.vertices) - 2 for q in ob.data.polygons), "alto", round((mx.z - mn.z) * k, 2))
    return ob

PALMA_FAB = [importar_fab(os.path.join(DESC_FAB, "fab_palma", "standard", "ukgkcilia_tier_2_nonUE.gltf"), {"SM_ukgkcilia_Var%s_LOD1" % v}, h)
             for v, h in (("A", 1.5), ("B", 1.75), ("C", 1.6), ("D", 1.1))]
BANANO_FAB = importar_fab(os.path.join(DESC_FAB, "fab_banano", "banana_tree.glb"), None, 4.2)

def poner(nombre, base, x, y, k, giro, z=0.0):
    ob = bpy.data.objects.new(nombre, base.data)
    ob.location = (x, y, z); ob.rotation_euler = (0, 0, math.radians(giro)); ob.scale = (k, k, k)
    col.objects.link(ob); ob.parent = entorno

# bananos a los lados de la entrada (como en las fotos) y uno junto a la habitacion
for i, (x, y, k, g) in enumerate([(-6.0, -HY - 1.2, 1.0, 20), (-7.4, -HY - 2.0, 0.8, 140), (6.2, -HY - 1.3, 0.95, 250),
                                  (7.6, -HY - 2.2, 0.75, 80), (-17.5, AY1 + 1.6, 0.9, 300)]):
    poner("Banano_%02d" % i, BANANO_FAB, x, y, k, g)
# macizos de palma Alexandra: jardin de la fachada, esquinas y frente de la habitacion
MACIZOS = [(-10.5, -HY - 1.0), (-9.0, -HY - 1.6), (9.5, -HY - 1.0), (11.0, -HY - 1.7), (-3.2, -HY - 1.0), (3.0, -HY - 1.0),
           (-12.6, -HY - 0.6), (12.8, -HY - 0.6), (-24.0, AY1 + 1.2), (-21.0, AY1 + 1.0), (-16.0, AY1 + 1.0), (-27.2, -2.0)]
for i, (x, y) in enumerate(MACIZOS):
    poner("Palma_Alexandra_%02d" % i, PALMA_FAB[i % 4], x, y, 1.0 + 0.15 * (i % 3), (i * 67) % 360)

if not decoracion.children:
    bpy.data.objects.remove(decoracion)

# ================================================================== EXPORTAR
bpy.ops.object.select_all(action="DESELECT")
for o in col.objects:
    o.select_set(True)
ruta = os.path.join(SALIDA, "dida_edificio")
bpy.ops.wm.save_as_mainfile(filepath=ruta + ".blend")
bpy.ops.export_scene.gltf(filepath=ruta + ".glb", export_format="GLB", use_selection=True,
                          export_apply=True, export_cameras=False, export_lights=False,
                          export_image_format="AUTO", export_yup=True)
bpy.ops.export_scene.fbx(filepath=ruta + ".fbx", use_selection=True, path_mode="COPY", embed_textures=False,
                         apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y", object_types={"MESH", "EMPTY"})

# ================================================================== RENDERS
def preparar_cielo():
    w = bpy.data.worlds.new("Cielo"); escena.world = w; w.use_nodes = True
    nt = w.node_tree; nt.nodes.clear()
    sky = nt.nodes.new("ShaderNodeTexSky"); sky.sky_type = "NISHITA"
    sky.sun_elevation = math.radians(48); sky.sun_rotation = math.radians(215)
    sky.sun_size = math.radians(0.6); sky.air_density = 1.0; sky.dust_density = 1.5; sky.altitude = 80
    bg = nt.nodes.new("ShaderNodeBackground"); bg.inputs["Strength"].default_value = 1.0
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(sky.outputs["Color"], bg.inputs["Color"]); nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

preparar_cielo()
escena.render.engine = "CYCLES"
escena.cycles.samples = 96
escena.cycles.use_denoising = True
try:
    escena.cycles.denoiser = "OPENIMAGEDENOISE"
except Exception:
    pass
escena.render.resolution_x, escena.render.resolution_y = 1600, 900
escena.render.image_settings.file_format = "PNG"
escena.view_settings.view_transform = "AgX"
escena.view_settings.look = "AgX - Punchy"
escena.view_settings.exposure = -2.6
prefs = bpy.context.preferences.addons["cycles"].preferences
try:
    for tipo in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
        prefs.compute_device_type = tipo
        prefs.get_devices()
        if any(d.type == tipo for d in prefs.devices):
            for d in prefs.devices:
                d.use = (d.type == tipo)
            escena.cycles.device = "GPU"
            print("GPU:", tipo)
            break
except Exception as e:
    print("sin GPU", e)

VISTAS = {
    "01_frente":        ((3.5, -19.0, 1.7), (0.0, -6.0, 3.8), 20),
    "02_tres_cuartos":  ((-11.0, -18.0, 1.8), (2.0, -4.0, 4.0), 20),
    "03_posterior":     ((-28.0, 27.0, 2.2), (2.0, 7.0, 3.0), 24),
    "04_costado_este":  ((38.0, -6.0, 2.2), (12.0, 2.0, 3.5), 24),
    "06_entrada_hacia_afuera": ((0.0, -12.8, 1.65), (0.0, -60.0, 6.0), 16),
    "07_aerea_entorno": ((45.0, 14.0, 48.0), (0.0, -38.0, 0.0), 26),
    "08_esquina_frente_izquierda": ((-17.0, -20.0, 1.6), (-4.0, -3.0, 3.8), 14),
    "09_esquina_atras_izquierda": ((-21.0, 21.0, 1.6), (-4.0, 4.0, 3.6), 14),
    "10_atras_derecha": ((6.0, 13.0, 1.6), (-12.0, -1.0, 3.0), 14),
    "11_atras_habitacion": ((-31.0, 9.0, 1.6), (-8.0, -2.0, 3.0), 14),
    "12_frente_habitacion": ((-34.0, -2.0, 1.6), (-12.0, -2.0, 3.2), 14),
    "13_aerea_distribucion": ((-8.0, -22.0, 95.0), (-8.0, -8.0, 0.0), 30),
    "05_aerea":         ((30.0, -42.0, 30.0), (0.0, 3.0, 2.0), 28),
}
cam_data = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("Camara", cam_data); escena.collection.objects.link(cam); escena.camera = cam
tgt = bpy.data.objects.new("objetivo", None); escena.collection.objects.link(tgt)
tc = cam.constraints.new("TRACK_TO"); tc.target = tgt; tc.track_axis = "TRACK_NEGATIVE_Z"; tc.up_axis = "UP_Y"
solo = [a for a in sys.argv[sys.argv.index("--") + 2:]] if len(sys.argv) > sys.argv.index("--") + 2 else None
for nombre, (pos, mira, lente) in VISTAS.items():
    if solo and not any(s in nombre for s in solo):
        continue
    cam.location = pos; tgt.location = mira; cam_data.lens = lente
    escena.render.filepath = os.path.join(SALIDA, "renders", nombre + ".png")
    bpy.ops.render.render(write_still=True)
    print("render", nombre)
print("LISTO")
