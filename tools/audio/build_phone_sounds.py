"""Синтезирует звуки телефона: уведомление, щелчок камеры, щелчок меню. Записей не использует.

Запуск: pip install numpy scipy && python tools/audio/build_phone_sounds.py
"""
from pathlib import Path

import numpy as np
from scipy.io import wavfile

SR = 44100
OUT = Path("assets/audio/phone")


def span(seconds):
    return np.arange(int(SR * seconds)) / SR


def note(freq, seconds, fall):
    t = span(seconds)
    wave = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(4 * np.pi * freq * t) * np.exp(-t * 20)
    return wave * np.exp(-t * fall) * np.minimum(t * 400, 1)


def place(parts, seconds):
    out = np.zeros(int(SR * seconds))
    for start, part in parts:
        at = int(start * SR)
        out[at:at + len(part)] += part[:len(out) - at]
    return out


def save(name, wave, peak):
    wave = wave / np.abs(wave).max() * peak
    OUT.mkdir(parents=True, exist_ok=True)
    wavfile.write(OUT / name, SR, (wave * 32767).astype(np.int16))


rng = np.random.default_rng(3)
buzz_t = span(0.22)
buzz = np.sign(np.sin(2 * np.pi * 155 * buzz_t)) * np.sin(np.pi * buzz_t / 0.22) * 0.12
save("tone.wav", place([(0.0, buzz), (0.05, note(880, 0.3, 14)), (0.17, note(1318.5, 0.5, 9))], 0.75), 0.6)


def click(fall, seconds=0.06):
    t = span(seconds)
    return rng.normal(size=len(t)) * np.exp(-t * fall)


save("shutter.wav", place([(0.0, click(160)), (0.07, click(90) * 0.7), (0.1, click(200) * 0.5)], 0.2), 0.5)
t = span(0.04)
save("tick.wav", np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 170), 0.4)
