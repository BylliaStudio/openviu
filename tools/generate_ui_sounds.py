# Copyright (c) 2026 BylliaStudio. Openviu.
# Condiciones de uso en LICENSE. Créditos en NOTICE.
"""Genera los sonidos de la interfaz de Openviu (sintetizados, sin derechos de terceros).

    python tools/generate_ui_sounds.py

Escribe WAV mono de 16 bits en android/app/src/main/res/raw/, un juego por estilo:
  ui_<estilo>_move    al moverse con el mando
  ui_<estilo>_select  al pulsar OK
  ui_<estilo>_open    al abrir un panel
  ui_<estilo>_close   al cerrarlo

Estilos: glass (Cristal), bubble (Burbuja), click (Clic), minimal (Mínimo).
Para cambiar el carácter de un sonido, toca sus números abajo y vuelve a ejecutar.
"""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / 'android' / 'app' / 'src' / 'main' / 'res' / 'raw'


def env(i: int, n: int, attack: float = 0.004, curve: float = 6.0) -> float:
    """Ataque rápido y caída exponencial (suena a "toque", no a pitido)."""
    t = i / RATE
    a = min(1.0, t / attack) if attack > 0 else 1.0
    return a * math.exp(-curve * i / n)


def tone(freq, ms, amp, harmonics=((2.0, 0.25), (3.0, 0.08)), curve=6.0, attack=0.004):
    n = int(RATE * ms / 1000)
    out = []
    for i in range(n):
        t = i / RATE
        s = math.sin(2 * math.pi * freq * t)
        for mult, gain in harmonics:
            s += gain * math.sin(2 * math.pi * freq * mult * t)
        out.append(amp * env(i, n, attack=attack, curve=curve) * s)
    return out


def glide(f0, f1, ms, amp, curve=5.0, attack=0.003):
    """Tono que cae (o sube) de f0 a f1: da el efecto "bloop" de burbuja."""
    n = int(RATE * ms / 1000)
    out, phase = [], 0.0
    for i in range(n):
        p = i / n
        f = f0 * (f1 / f0) ** p
        phase += 2 * math.pi * f / RATE
        out.append(amp * env(i, n, attack=attack, curve=curve) * math.sin(phase))
    return out


def sweep(f0, f1, ms, amp, bright=0.15):
    n = int(RATE * ms / 1000)
    out, phase = [], 0.0
    for i in range(n):
        p = i / n
        f = f0 * (f1 / f0) ** p  # barrido exponencial: suena natural
        phase += 2 * math.pi * f / RATE
        e = math.sin(math.pi * p) ** 1.5  # campana: entra y sale suave
        out.append(amp * e * (math.sin(phase) + bright * math.sin(2 * phase)))
    return out


def click(ms, amp, tone_hz=2600, seed=1):
    """Golpecito seco: ráfaga de ruido muy corta + un poco de tono, como un botón físico."""
    rnd = random.Random(seed)
    n = int(RATE * ms / 1000)
    out, prev = [], 0.0
    for i in range(n):
        noise = rnd.uniform(-1, 1)
        hp = noise - prev  # filtro paso alto sencillo: quita lo grave, queda "clic"
        prev = noise
        t = i / RATE
        s = 0.6 * hp + 0.5 * math.sin(2 * math.pi * tone_hz * t)
        out.append(amp * math.exp(-14 * i / n) * s)
    return out


def whoosh(ms, amp, rising=True, seed=2):
    """Soplido de aire filtrado que sube o baja: para abrir y cerrar paneles."""
    rnd = random.Random(seed)
    n = int(RATE * ms / 1000)
    out, lp = [], 0.0
    for i in range(n):
        p = i / n
        k = (0.05 + 0.35 * (p if rising else 1 - p))  # el filtro se abre o se cierra
        lp += k * (rnd.uniform(-1, 1) - lp)
        out.append(amp * math.sin(math.pi * p) ** 2 * lp * 3)
    return out


def silence(ms):
    return [0.0] * int(RATE * ms / 1000)


def cat(*parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def write(name, samples):
    OUT.mkdir(parents=True, exist_ok=True)
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = min(1.0, 0.9 / peak)
    with wave.open(str(OUT / f'{name}.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(struct.pack('<h', int(s * scale * 32767)) for s in samples))
    print(f'{name}.wav  {len(samples) / RATE * 1000:.0f} ms')


PACKS = {
    # Cristal: agudo y brillante (el original).
    'glass': {
        'move': tone(1750, 38, 0.5, harmonics=((2.01, 0.35), (3.02, 0.12)), curve=9),
        'select': cat(tone(880, 70, 0.55, curve=5), tone(1318.5, 120, 0.55, curve=5)),
        'open': cat(sweep(520, 1150, 150, 0.45), silence(10)),
        'close': cat(sweep(1150, 520, 150, 0.45), silence(10)),
    },
    # Burbuja: grave, redondo y suave, sin armónicos brillantes.
    'bubble': {
        'move': glide(620, 430, 55, 0.6, curve=6, attack=0.006),
        'select': cat(glide(520, 700, 80, 0.55, curve=4), glide(700, 1040, 130, 0.5, curve=5)),
        'open': cat(sweep(300, 640, 170, 0.5, bright=0.0), silence(10)),
        'close': cat(sweep(640, 300, 170, 0.5, bright=0.0), silence(10)),
    },
    # Clic: seco y corto, como el botón de una tele clásica.
    'click': {
        'move': click(14, 0.7, tone_hz=2400, seed=3),
        'select': cat(click(14, 0.7, 2000, 4), silence(45), click(18, 0.8, 2800, 5)),
        'open': cat(whoosh(160, 0.6, rising=True), silence(10)),
        'close': cat(whoosh(160, 0.6, rising=False), silence(10)),
    },
    # Mínimo: casi imperceptible, para quien quiere solo una pista.
    'minimal': {
        'move': tone(980, 22, 0.25, harmonics=(), curve=10, attack=0.002),
        'select': tone(1170, 90, 0.3, harmonics=((2.0, 0.1),), curve=6),
        'open': cat(sweep(700, 950, 110, 0.22, bright=0.0), silence(10)),
        'close': cat(sweep(950, 700, 110, 0.22, bright=0.0), silence(10)),
    },
}

if __name__ == '__main__':
    # Borrar los nombres antiguos (un solo juego) si siguen ahí.
    for old in ('move', 'select', 'open', 'close'):
        (OUT / f'ui_{old}.wav').unlink(missing_ok=True)
    for pack, sounds in PACKS.items():
        for name, samples in sounds.items():
            write(f'ui_{pack}_{name}', samples)
