"""Facsimil de mentira: manda por UDP lo mismo que el puente del hardware.

Sirve para probar el simulador sin ESP32. Mueve la mira de lado a lado
(barrido senoidal) y, con --guion, ademas acciona los controles en el orden
de la secuencia: tapa, fuente, IFF, gatillo a la primera etapa y a fondo.

    python imu_falsa.py                        # solo mueve la mira
    python imu_falsa.py --guion                # y hace la secuencia
    python imu_falsa.py --yaw 10 --amplitud 0  # quieta, 10 grados a la derecha

Solo usa la biblioteca estandar.
"""

from __future__ import annotations

import argparse
import json
import math
import socket
import time

PUERTO_GODOT = 47900


def _mult(a, b):
    aw, ax, ay, az = a
    bw, bx, by, bz = b
    return (aw * bw - ax * bx - ay * by - az * bz,
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw)


def cuaternion(yaw_deg: float, pitch_deg: float):
    """(w, x, y, z) del BNO con el eje X del sensor a lo largo del tubo.

    El BNO da su orientacion con z hacia arriba. Con yaw=0 y pitch=0 el tubo
    apunta a +y del sensor, que el simulador toma como el frente.
    Primero se levanta la boca (giro sobre y), luego se gira el rumbo (sobre
    z)."""
    gz = math.radians(90.0 - yaw_deg) * 0.5
    gy = math.radians(-pitch_deg) * 0.5
    qz = (math.cos(gz), 0.0, 0.0, math.sin(gz))
    qy = (math.cos(gy), 0.0, math.sin(gy), 0.0)
    return _mult(qz, qy)


def rotar(q, v):
    """Aplica el cuaternion q al vector v (para las pruebas)."""
    w, x, y, z = q
    p = (0.0, *v)
    conj = (w, -x, -y, -z)
    r = _mult(_mult(q, p), conj)
    return r[1:]


# (desde_s, hasta_s, control): el control queda apretado en ese intervalo.
GUION = [
    (1.0, 10_000.0, "tapa"),
    (2.0, 2.2, "bcu"),
    (9.0, 9.2, "iff"),
    (12.0, 16.0, "g1"),
    (14.5, 14.7, "g2"),
]


def marcas_calibracion(fov_v: float, aspecto: float = 16 / 9, centro=(0.0, 0.0)):
    """(yaw, pitch) de las tres marcas de calibracion (centro, arriba a la
    izquierda y abajo a la derecha, a +-0.8 del centro) para una pantalla
    que, vista desde el operador, abarca fov_v grados de alto."""
    tv = math.tan(math.radians(fov_v) / 2)
    th = tv * aspecto
    marcas = []
    for ux, uy in ((0.0, 0.0), (-0.8, 0.8), (0.8, -0.8)):
        x, y, z = ux * th, uy * tv, -1.0
        n = math.sqrt(x * x + y * y + z * z)
        marcas.append((centro[0] + math.degrees(math.atan2(x, -z)), centro[1] + math.degrees(math.asin(y / n))))
    return marcas


def botones_en(t: float) -> dict:
    b = {n: 0 for n in ("tapa", "bcu", "iff", "g1", "g2", "modo")}
    for desde, hasta, nombre in GUION:
        if desde <= t < hasta:
            b[nombre] = 1
    return b


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--puerto", type=int, default=PUERTO_GODOT)
    ap.add_argument("--yaw", type=float, default=0.0, help="centro del barrido, grados")
    ap.add_argument("--pitch", type=float, default=2.0)
    ap.add_argument("--amplitud", type=float, default=15.0, help="grados a cada lado")
    ap.add_argument("--periodo", type=float, default=10.0, help="segundos por barrido")
    ap.add_argument("--guion", action="store_true", help="accionar los controles")
    ap.add_argument("--segundos", type=float, default=0.0, help="0 = sin fin")
    ap.add_argument("--calibrar", type=float, metavar="FOV",
                    help="hacer la calibracion para una pantalla de FOV grados de alto")
    args = ap.parse_args(argv)

    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    destino = ("127.0.0.1", args.puerto)
    t0 = time.monotonic()
    t_botones = -1.0
    print(f"Mandando a {destino} (Ctrl+C para parar)")
    try:
        while True:
            t = time.monotonic() - t0
            if args.segundos and t > args.segundos:
                break
            yaw = args.yaw + args.amplitud * math.sin(2 * math.pi * t / args.periodo)
            pitch = args.pitch
            gatillo = 0
            if args.calibrar:
                # 3 s en cada marca y el gatillo al final de cada una.
                marcas = marcas_calibracion(args.calibrar, centro=(args.yaw, args.pitch))
                i = min(int(t // 3.0), len(marcas) - 1)
                yaw, pitch = marcas[i]
                gatillo = int(t < 3.0 * len(marcas) and t % 3.0 > 2.5)
            w, x, y, z = cuaternion(yaw, pitch)
            s.sendto(json.dumps({"q": [w, x, y, z]}).encode(), destino)
            if t - t_botones >= 0.05:
                t_botones = t
                b = botones_en(t) if args.guion else {}
                if args.calibrar:
                    b = {"g1": gatillo}
                s.sendto(json.dumps({"b": b, "cal": [3, 3, 3, 0]}).encode(), destino)
            time.sleep(0.01)
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
