"""Музыка клуба «Спарта»: своя, без чужих записей и семплов, всё синтезируется здесь.
python tools/audio/make_club_music.py    (нужны numpy и ffmpeg)
Петля 32 такта, 120 ударов в минуту. Ритм: бас-бочка на каждую долю, по нему же мигает неон (BPM в scripts/sparta.gd)."""
import os, subprocess, tempfile, wave
import numpy as np

SR, BPM, BARS = 44100, 120, 32
BEAT = 60 / BPM
N = round(BARS * 4 * BEAT * SR)
rng = np.random.default_rng(21)
hz = lambda m: 440 * 2 ** ((m - 69) / 12)
CHORDS = [(57, 60, 64, 67), (53, 57, 60, 64), (60, 64, 67, 71), (55, 59, 62, 65)]  # Am7 Fmaj7 Cmaj7 G7
ROOTS = [33, 29, 36, 31]


def put(mix, at, sound, gain):
    """хвост звука переходит в начало, чтобы петля не щёлкала"""
    i = round(at * SR) % N
    np.add.at(mix, (np.arange(len(sound)) + i) % N, sound * gain)


def env(length, attack, decay):
    t = np.arange(round(length * SR)) / SR
    return t, np.minimum(t / attack, 1) * np.exp(-t / decay) * np.clip((length - t) / .01, 0, 1)


def smooth(x, k):
    spec = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spec / (1 + (f / k) ** 4), len(x))


def kick():
    t, e = env(.34, .002, .11); return np.sin(2 * np.pi * (47 * t + 5.2 * (1 - np.exp(-t / .03)))) * e


def noise(length, decay, low):
    t, e = env(length, .001, decay); x = rng.standard_normal(len(t)); return (x - smooth(x, low)) * e


def bass(m, length):
    t, e = env(length, .005, .22); f = hz(m)
    return smooth(sum(np.sin(2 * np.pi * f * k * t) / k for k in range(1, 7)), 420) * e


def stab(chord, length):
    t, e = env(length, .004, .17)
    x = sum(np.sin(2 * np.pi * hz(m) * k * d * t) / k ** 1.4 for m in chord for k in range(1, 6) for d in (.997, 1.003))
    return smooth(x, 1900) * e


def pad(chord, length):
    t = np.arange(round(length * SR)) / SR; e = np.clip(t / .5, 0, 1) * np.clip((length - t) / .5, 0, 1)
    return smooth(sum(np.sin(2 * np.pi * hz(m) * d * t + m) for m in chord for d in (.996, 1, 1.004)), 1400) * e


def pluck(m):
    t, e = env(.5, .003, .14); return (np.sin(2 * np.pi * hz(m) * t) + .35 * np.sin(4 * np.pi * hz(m) * t)) * e


drums, music = np.zeros(N), np.zeros(N)
K, CLAP, HAT, OPEN = kick(), noise(.2, .05, 900), noise(.06, .014, 6000), noise(.2, .06, 5000)
MELODY = [76, None, 72, None, 74, 76, None, 69, None, 72, None, 71, 69, None, 67, None]
for bar in range(BARS):
    at, c = bar * 4 * BEAT, bar % 4
    full = not 15 <= bar < 17
    for q in range(4):
        if full: put(drums, at + q * BEAT, K, .95)
        put(drums, at + (q + .5) * BEAT, OPEN, .13)
        if q % 2 and bar >= 4: put(drums, at + q * BEAT, CLAP, .26)
    for s in range(16):
        if bar >= 2: put(drums, at + s * BEAT / 4 + (s % 2) * .012, HAT, .05 + .04 * (s % 4 == 2))
        if full and s in (2, 5, 7, 10, 13, 15): put(music, at + s * BEAT / 4, bass(ROOTS[c] + 12 * (s in (7, 15)), .3), .42)
        if s in (3, 6, 11): put(music, at + s * BEAT / 4, stab(CHORDS[c], .4), .055)
        note = MELODY[(s + 5 * (bar % 2)) % 16]
        if 8 <= bar < 15 or bar >= 20:
            if note and (s + bar) % 3: 
                for k, g in ((0, 1), (3, .4), (6, .18)): put(music, at + (s + k) * BEAT / 4, pluck(note), .085 * g)
    put(music, at, pad(CHORDS[c], 4 * BEAT + .5), .022)
t = (np.arange(N) / SR) % BEAT
duck = 1 - .6 * np.exp(-t / .11)  # всё, кроме ударных, приседает под бочку
mix = np.tanh(1.15 * (drums + music * duck)); mix *= .84 / np.abs(mix).max()
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/audio/music/sparta_night.ogg')
with tempfile.TemporaryDirectory() as tmp:
    with wave.open(tmp + '/a.wav', 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(SR); f.writeframes((mix * 32767).astype('<i2').tobytes())
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', tmp + '/a.wav', '-c:a', 'libvorbis', '-q:a', '4', out], check=True)
print('RMS', round(float(np.sqrt((mix ** 2).mean())), 3), 'длина', N / SR, 'с', os.path.getsize(out) // 1024, 'КБ')
