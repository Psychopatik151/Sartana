"""Синтезирует звуки драки: взмах, удары, блок и падение. Чужих записей нет.

Запуск: pip install numpy && python tools/audio/build_fight.py
"""
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path("assets/audio/fight")
rng = np.random.default_rng(8)


def noise(n, low, high):
    """Шум в полосе частот."""
    spectrum = np.fft.rfft(rng.normal(size=n))
    hz = np.fft.rfftfreq(n, 1 / SR)
    spectrum *= np.exp(-((hz / high) ** 4)) * (1 - np.exp(-((hz / low) ** 4)))
    out = np.fft.irfft(spectrum, n)
    return out / np.abs(out).max()


def thump(t, start, end, fall):
    """Низкий удар, тон быстро съезжает вниз."""
    hz = end + (start - end) * np.exp(-t * 35)
    return np.sin(2 * np.pi * np.cumsum(hz) / SR) * np.exp(-t * fall)


def save(name, x, peak):
    x = x * np.minimum(1, np.arange(len(x))[::-1] / (SR * 0.01))  # без щелчка в конце
    x = np.tanh(1.4 * x / np.abs(x).max())
    x = (x / np.abs(x).max() * peak * 32767).astype("<i2")
    with wave.open(str(OUT / (name + ".wav")), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(x.tobytes())


OUT.mkdir(parents=True, exist_ok=True)
time = lambda s: np.arange(int(SR * s)) / SR
t = time(0.24)
save("swing", noise(len(t), 350, 1900) * np.exp(-((t - 0.1) / 0.045) ** 2), 0.3)
for i, (hz, crack) in enumerate([(190, 2600), (165, 3200), (215, 2100)], 1):
    t = time(0.26)
    save(f"hit_{i}", thump(t, hz, 62, 17) + 0.75 * noise(len(t), 300, crack) * np.exp(-t * 60), 0.8)
t = time(0.18)
save("block", 0.6 * thump(t, 260, 120, 32) + noise(len(t), 250, 1300) * np.exp(-t * 55), 0.55)
t = time(0.5)
save("fall", thump(t, 110, 45, 11) + 0.5 * noise(len(t), 80, 900) * np.exp(-t * 18), 0.8)
