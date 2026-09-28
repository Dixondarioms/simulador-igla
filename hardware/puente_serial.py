"""Puente facsimil -> simulador Igla.

Lee las lineas JSON que manda el ESP32 por USB serial y las reenvia por UDP a
Godot (127.0.0.1:47900). En sentido contrario, lo que Godot manda al 47901
(tono, luz, vibracion) se escribe al serial.

Si el cable se suelta, sigue intentando reconectar: no hace falta reiniciar
nada al volver a enchufar el facsimil.

Uso:
    python puente_serial.py                 # busca el puerto solo
    python puente_serial.py --puerto COM5
    python puente_serial.py --listar        # muestra los puertos serie
"""

from __future__ import annotations

import argparse
import json
import socket
import sys
import time

PUERTO_GODOT = 47900
BAUDIOS = 115200
# Chips USB-serie tipicos de las placas ESP32 (Silicon Labs, WCH, Espressif,
# FTDI).
VIDS = {0x10C4, 0x1A86, 0x303A, 0x0403}


def linea_valida(linea: bytes) -> bytes | None:
    """El JSON listo para mandar si la linea es un objeto valido; si no, None.

    El ESP32 al arrancar escupe basura por el serial; mejor filtrarla aqui
    que dejar que Godot la intente leer."""
    try:
        texto = linea.decode("utf-8").strip()
    except UnicodeDecodeError:
        return None
    if not texto.startswith("{"):
        return None
    try:
        dato = json.loads(texto)
    except json.JSONDecodeError:
        return None
    if not isinstance(dato, dict):
        return None
    return texto.encode("utf-8")


def buscar_puerto() -> str | None:
    from serial.tools import list_ports
    for p in list_ports.comports():
        if p.vid in VIDS:
            return p.device
    return None


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--puerto", help="COM del facsimil (por defecto lo busca)")
    ap.add_argument("--udp", type=int, default=PUERTO_GODOT, help="puerto UDP de Godot")
    ap.add_argument("--listar", action="store_true", help="lista los puertos serie y sale")
    args = ap.parse_args(argv)

    try:
        import serial
        from serial.tools import list_ports
    except ImportError:
        print("Falta pyserial: pip install -r hardware/requirements.txt", file=sys.stderr)
        return 1

    if args.listar:
        for p in list_ports.comports():
            print(f"{p.device:8} vid={p.vid!s:6} {p.description}")
        return 0

    salida = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    vuelta = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    vuelta.bind(("127.0.0.1", args.udp + 1))
    vuelta.setblocking(False)

    while True:
        puerto = args.puerto or buscar_puerto()
        if not puerto:
            print("Esperando el facsimil (no se encontro ningun ESP32)...")
            time.sleep(2)
            continue
        try:
            conexion = serial.Serial(puerto, BAUDIOS, timeout=0.01)
        except serial.SerialException as e:
            print(f"No se pudo abrir {puerto}: {e}")
            time.sleep(2)
            continue
        print(f"Facsimil en {puerto}; reenviando a UDP {args.udp}")
        _reenviar(conexion, salida, vuelta, args.udp)
        conexion.close()
        print("Facsimil desconectado; reintentando...")
        time.sleep(1)


def _reenviar(conexion, salida, vuelta, puerto_udp: int) -> None:
    import serial
    cuenta = 0
    t_cuenta = time.monotonic()
    pendiente = b""
    while True:
        try:
            pendiente += conexion.read(4096)
        except serial.SerialException:
            return
        *lineas, pendiente = pendiente.split(b"\n")
        for linea in lineas:
            dato = linea_valida(linea)
            if dato is not None:
                salida.sendto(dato, ("127.0.0.1", puerto_udp))
                cuenta += 1
        try:
            while True:
                orden, _ = vuelta.recvfrom(512)
                conexion.write(orden.strip() + b"\n")
        except (BlockingIOError, ConnectionResetError):
            pass
        except serial.SerialException:
            return
        ahora = time.monotonic()
        if ahora - t_cuenta >= 5.0:
            print(f"  {cuenta / (ahora - t_cuenta):5.0f} mensajes/s")
            cuenta = 0
            t_cuenta = ahora


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        pass
