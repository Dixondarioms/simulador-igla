"""Pruebas del lado Python del facsimil: el filtro de lineas del puente y la
orientacion que manda la IMU falsa.

La conversion de la IMU a ejes de Godot (entrada.gd) espera que, con el eje X
del sensor a lo largo del tubo, yaw=0 apunte a +y del sensor (el frente),
yaw=90 a +x (a la derecha) y el pitch levante la boca hacia +z. Si esto se
rompe, la mira se moveria al reves en el simulador.

    python -m unittest discover -s tests
"""

from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "hardware"))

from imu_falsa import botones_en, cuaternion, rotar  # noqa: E402
from puente_serial import linea_valida  # noqa: E402

TUBO = (1.0, 0.0, 0.0)


def _cerca(a, b, tol=1e-6):
    return all(abs(x - y) < tol for x, y in zip(a, b))


def _a_godot(v):
    """Lo mismo que entrada.gd: sensor z arriba -> Godot y arriba."""
    x, y, z = v
    return (x, z, -y)


class TestOrientacion(unittest.TestCase):
    def test_de_frente_apunta_al_norte(self):
        d = rotar(cuaternion(0, 0), TUBO)
        self.assertTrue(_cerca(d, (0, 1, 0)), d)
        self.assertTrue(_cerca(_a_godot(d), (0, 0, -1)))

    def test_yaw_positivo_es_a_la_derecha(self):
        d = _a_godot(rotar(cuaternion(90, 0), TUBO))
        self.assertTrue(_cerca(d, (1, 0, 0)), d)

    def test_pitch_levanta_la_boca(self):
        d = _a_godot(rotar(cuaternion(0, 30), TUBO))
        self.assertAlmostEqual(d[1], math.sin(math.radians(30)))
        self.assertLess(d[2], 0)

    def test_yaw_y_pitch_se_recuperan(self):
        for yaw, pitch in [(-40, 5), (25, 60), (170, -3)]:
            x, y, z = _a_godot(rotar(cuaternion(yaw, pitch), TUBO))
            self.assertAlmostEqual(math.degrees(math.atan2(x, -z)), yaw, places=6)
            self.assertAlmostEqual(math.degrees(math.asin(y)), pitch, places=6)

    def test_cuaternion_unitario(self):
        q = cuaternion(33, 12)
        self.assertAlmostEqual(sum(c * c for c in q), 1.0)


class TestPuente(unittest.TestCase):
    def test_linea_buena_pasa_tal_cual(self):
        self.assertEqual(linea_valida(b'{"q":[1,0,0,0]}\r\n'), b'{"q":[1,0,0,0]}')

    def test_basura_de_arranque_se_descarta(self):
        for linea in (b"ets Jun  8 2016 00:22:57", b"\xff\xfe\x00", b"{roto", b"[1,2]", b""):
            self.assertIsNone(linea_valida(linea), linea)


class TestGuion(unittest.TestCase):
    def test_secuencia_en_orden(self):
        self.assertEqual(botones_en(0.5)["tapa"], 0)
        self.assertEqual(botones_en(1.5)["tapa"], 1)
        self.assertEqual(botones_en(2.1)["bcu"], 1)
        b = botones_en(14.6)
        self.assertEqual((b["g1"], b["g2"]), (1, 1))
        self.assertEqual(botones_en(17)["g1"], 0)


if __name__ == "__main__":
    unittest.main()
