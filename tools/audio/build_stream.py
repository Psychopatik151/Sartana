"""Журчание для туалета героя: шум, собранный с нуля, без чужих записей. Запуск: python tools/audio/build_stream.py"""
import wave
import numpy as np

RATE, LENGTH = 44100, 4.0
rnd = np.random.default_rng(8)
n = int(RATE * LENGTH)
spectrum = np.fft.rfft(rnd.normal(size=n))
freq = np.fft.rfftfreq(n, 1 / RATE)
# шум струи вокруг 2,5 кГц и тихие низы, обратное преобразование само даёт бесшовный круг
sound = np.fft.irfft(spectrum * (np.exp(-((np.log2(freq + 1) - 11.3) / 0.9) ** 2) + 0.15 * (freq < 500)), n)
sound /= np.abs(sound).max()
for _ in range(150):  # капли: короткие затухающие свисты
    t = np.arange(int(RATE * 0.035)) / RATE
    drop = np.sin(2 * np.pi * (rnd.uniform(500, 1400) * t + 9000 * t * t)) * np.exp(-t * 130)
    sound[(rnd.integers(n) + np.arange(len(t))) % n] += drop * rnd.uniform(0.1, 0.45)
sound = (sound / np.abs(sound).max() * 0.7 * 32767).astype("<i2")
with wave.open("assets/audio/needs/stream.wav", "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(RATE)
    f.writeframes(sound.tobytes())
