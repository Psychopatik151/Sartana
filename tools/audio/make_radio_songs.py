"""Сочиняет для радио свои песни и позывные станций, помехи при настройке.

Мелодии свои, написаны для этой игры. Нужны: pip install numpy mido, программы fluidsynth и ffmpeg,
набор инструментов FluidR3_GM.sf2 (Debian и Ubuntu: fluid-soundfont-gm, лицензия MIT).
Запуск: python tools/audio/make_radio_songs.py [FluidR3_GM.sf2]. Результат: assets/audio/radio.
"""
import random
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import mido
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "assets/audio/radio"
FONT = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/sounds/sf2/FluidR3_GM.sf2"
RATE = 44100
TPB = 480
STEP = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
SHAPES = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10)}
ACCORDION, VIOLIN, CLARINET, GUITAR, STEEL, TUBA, BASS, BRASS, STRINGS, TRUMPET, PIANO, MANDOLIN = (
    21, 40, 71, 24, 25, 58, 33, 61, 48, 56, 1, 25)
KICK, SNARE, HAT, OPEN, CRASH, TAMB, CLAP = 36, 38, 42, 46, 49, 54, 39


def number(name):
    letter, sign, octave = re.match(r"([A-G])([#b]?)(-?\d)", name).groups()
    return STEP[letter] + {"#": 1, "b": -1, "": 0}[sign] + 12 * (int(octave) + 1)


def melody(text):
    """«A4 1» это нота и длина в четвертях, r пауза, | только для глаз."""
    words = text.replace("|", " ").split()
    return [(None if n == "r" else number(n), float(d)) for n, d in zip(words[::2], words[1::2])]


class Song:
    def __init__(self, seed):
        self.events = []
        self.tempos = []
        self.channels = {}
        self.random = random.Random(seed)

    def channel(self, program, pan=64, level=100):
        key = (program, pan, level)
        if key not in self.channels:
            number_ = [c for c in range(16) if c != 9][len(self.channels)]
            self.channels[key] = number_
            for message in (mido.Message("program_change", channel=number_, program=program),
                            mido.Message("control_change", channel=number_, control=10, value=pan),
                            mido.Message("control_change", channel=number_, control=7, value=level),
                            mido.Message("control_change", channel=number_, control=91, value=50)):
                self.events.append((0, 0, message))
        return self.channels[key]

    def note(self, channel, pitch, start, length, loud):
        # живые музыканты играют не по линейке
        start = max(0.0, start + self.random.gauss(0, 0.008))
        loud = int(min(127, max(1, loud + self.random.gauss(0, 5))))
        on, off = int(start * TPB), int((start + length * 0.93) * TPB)
        self.events.append((on, 2, mido.Message("note_on", channel=channel, note=pitch, velocity=loud)))
        self.events.append((max(off, on + 20), 1, mido.Message("note_off", channel=channel, note=pitch)))

    def line(self, channel, notes, start, loud=92, shift=0, tremolo=0.0):
        for pitch, length in notes:
            if pitch is not None and tremolo and length >= 1.0:
                for k in range(round(length / tremolo)):
                    self.note(channel, pitch + shift, start + k * tremolo, tremolo, loud - 10 * (k % 2))
            elif pitch is not None:
                self.note(channel, pitch + shift, start, length, loud)
            start += length

    def tempo(self, beat, bpm):
        self.tempos.append((int(beat * TPB), 0, mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm))))

    def render(self, name, quality=1):
        track = mido.MidiTrack()
        now = 0
        for tick, _, message in sorted(self.events + self.tempos, key=lambda e: (e[0], e[1])):
            track.append(message.copy(time=tick - now))
            now = tick
        file = mido.MidiFile(ticks_per_beat=TPB, tracks=[track])
        with tempfile.TemporaryDirectory() as folder:
            file.save(f"{folder}/song.mid")
            subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.5", "-r", str(RATE), "-F", f"{folder}/song.wav",
                            FONT, f"{folder}/song.mid"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            encode(f"{folder}/song.wav", name, quality)


def encode(source, name, quality=1):
    """Как у песен из архивов: моно, одна громкость."""
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", source, "-af",
                    "silenceremove=stop_periods=-1:stop_duration=1.5:stop_threshold=-55dB,"
                    "loudnorm=I=-16:TP=-1.5:LRA=9,aresample=32000", "-ac", "1", "-c:a", "libvorbis",
                    "-q:a", str(quality), "-map_metadata", "-1", str(OUT / f"{name}.ogg")], check=True)


def chord(text, low=52):
    root, kind = re.match(r"([A-G][#b]?)(m|7)?", text).groups()
    pitch = number(root + "3")
    while pitch > low + 7:
        pitch -= 12
    return pitch, [pitch + 12 * (pitch + s < low) + s for s in SHAPES[kind or ""]]


def polka():
    """Кавунова полька: две четверти, аккордеон с кларнетом, в конце всё на тон выше."""
    s = Song(1)
    s.tempo(0, 126)
    a = melody("E5 .5 A5 .5 G#5 .5 A5 .5 | C6 .5 B5 .5 A5 1 | F5 .5 A5 .5 G5 .5 F5 .5 | E5 1 C5 1 |"
               "D5 .5 F5 .5 A5 .5 D6 .5 | C6 .5 B5 .5 A5 .5 E5 .5 | G#5 .5 B5 .5 D6 .5 B5 .5 | A5 1.5 r .5")
    b = melody("G5 1 E5 .5 G5 .5 | C6 1.5 G5 .5 | F5 .5 G5 .5 A5 .5 B5 .5 | D6 1 B5 1 |"
               "A5 .5 C6 .5 A5 .5 F5 .5 | E5 .5 A5 .5 C6 1 | B5 .5 G#5 .5 E5 .5 G#5 .5 | A5 2")
    parts = {"A": (a, "Am Am Dm Am Dm Am E7 Am"), "B": (b, "C C G G F Am E7 Am"), "I": ([], "Am E7 Am E7")}
    lead, second = s.channel(ACCORDION, 54, 105), s.channel(CLARINET, 84, 88)
    chords, bass, violin = s.channel(ACCORDION, 74, 70), s.channel(TUBA, 64, 105), s.channel(VIOLIN, 40, 78)
    at = 0.0
    for k, name in enumerate("IAABBAAIBBAABBAAB"):
        notes, harmony = parts[name]
        up = 2 if k > 10 else 0
        s.line(lead if k % 4 != 3 else second, notes, at, 95, up)
        if k > 4:
            s.line(violin, notes, at, 70, up - 12)
        for bar, title in enumerate(harmony.split()):
            root, tones = chord(title)
            start = at + bar * 2
            s.note(bass, root - 12 + up, start, 0.5, 100)
            s.note(bass, root - 5 + up, start + 1, 0.5, 92)
            for off in (0.5, 1.5):
                for tone in tones:
                    s.note(chords, tone + up, start + off, 0.3, 72)
                s.note(9, SNARE, start + off, 0.2, 62)
                s.note(9, TAMB, start + off, 0.2, 55)
            s.note(9, KICK, start, 0.3, 92)
            s.note(9, KICK, start + 1, 0.3, 80)
        if notes:
            s.note(9, CRASH, at, 1, 55)
        at += 2 * len(harmony.split())
    for tone in chord("Bm")[1]:
        s.note(chords, tone, at, 1, 95)
    s.note(bass, chord("Bm")[0] - 12, at, 1, 105)
    s.render("kavunova_polka")


def waltz():
    """Вечір над Кальміусом: медленный вальс, скрипка, гитара и аккордеон."""
    s = Song(2)
    s.tempo(0, 104)
    a = melody("A4 1 D5 1 F5 1 | E5 2 D5 1 | Bb4 1 D5 1 G5 1 | F5 2 E5 1 |"
               "E5 1 G5 1 Bb5 1 | A5 2 F5 1 | E5 1 F5 .5 E5 .5 C#5 1 | D5 3")
    b = melody("C5 1 F5 1 A5 1 | C6 2 A5 1 | Bb5 1 A5 1 G5 1 | A5 3 |"
               "G5 1 Bb5 1 D6 1 | A5 2 F5 1 | G5 1 E5 1 C#5 1 | D5 3")
    parts = {"A": (a, "Dm Dm Gm Gm C7 F A7 Dm"), "B": (b, "F F Bb F Gm Dm A7 Dm"), "I": ([], "Dm Gm A7 Dm")}
    violin, accordion = s.channel(VIOLIN, 54, 98), s.channel(ACCORDION, 78, 92)
    guitar, bass, pad = s.channel(GUITAR, 44, 100), s.channel(32, 64, 105), s.channel(STRINGS, 90, 52)
    at = 0.0
    for k, name in enumerate("IAABAIABBA"):
        notes, harmony = parts[name]
        s.line(accordion if k in (2, 4, 7) else violin, notes, at, 86)
        if k > 6:
            s.line(accordion, notes, at, 62, -12)
        for bar, title in enumerate(harmony.split()):
            root, tones = chord(title)
            start = at + bar * 3
            s.note(bass, root - 12, start, 1.5, 88)
            for off in (1, 2):
                for n, tone in enumerate(tones):
                    s.note(guitar, tone, start + off + n * 0.02, 0.9, 66)
            for off, tone in enumerate(tones[:3]):
                s.note(guitar, tone + 12, start + off + 0.5, 0.5, 46)
            if k > 2:
                for tone in tones:
                    s.note(pad, tone, start, 3, 52)
        at += 3 * len(harmony.split())
    for n, tone in enumerate(chord("Dm")[1]):
        s.note(guitar, tone, at + n * 0.15, 4, 75)
    s.render("vechir_nad_kalmiusom")


def disco():
    """Весілля на Куркчі: свадебная эстрада, прямая бочка, духовые и аккордеон."""
    s = Song(3)
    s.tempo(0, 124)
    a = melody("E5 .5 G5 .5 B5 1 A5 .5 G5 .5 F#5 1 | E5 .5 A5 .5 C6 1 B5 .5 A5 .5 G5 1 |"
               "F#5 .5 A5 .5 D6 1 C6 .5 B5 .5 A5 1 | B5 3 r 1 | E5 .5 G5 .5 C6 1 B5 .5 A5 .5 G5 1 |"
               "A5 1.5 G5 .5 E5 2 | F#5 .5 G5 .5 A5 .5 F#5 .5 D#5 1 B4 1 | E5 3 r 1")
    b = melody("B5 1.5 B5 .5 B5 .5 C6 .5 B5 1 | A5 1.5 A5 .5 A5 .5 B5 .5 A5 1 | A5 1 F#5 .5 A5 .5 D6 1 C6 1 |"
               "B5 3 D5 1 | E5 1 G5 1 C6 1 E6 1 | D6 1.5 B5 .5 G5 2 | A5 .5 B5 .5 A5 .5 F#5 .5 D#5 1 F#5 1 | E5 3 r 1")
    parts = {"A": (a, "Em Am D G C Am B7 Em"), "B": (b, "Em Am D G C G B7 Em"), "I": ([], "Em C D B7")}
    lead, accordion = s.channel(81, 58, 62), s.channel(ACCORDION, 74, 100)
    brass, bass, pad = s.channel(BRASS, 40, 84), s.channel(38, 64, 98), s.channel(STRINGS, 92, 62)
    trumpet = s.channel(TRUMPET, 50, 84)
    at = 0.0
    for k, name in enumerate("IABABIBAB"):
        notes, harmony = parts[name]
        up = 1 if k > 5 else 0
        s.line(accordion, notes, at, 92, up)
        if name == "B":
            s.line(trumpet, notes, at, 82, up)
            s.line(lead, notes, at, 70, up)
        for bar, title in enumerate(harmony.split()):
            root, tones = chord(title)
            start = at + bar * 4
            for beat in range(4):
                s.note(9, KICK, start + beat, 0.3, 102)
                s.note(9, OPEN, start + beat + 0.5, 0.3, 60)
                if beat % 2:
                    s.note(9, SNARE, start + beat, 0.3, 86)
                    s.note(9, CLAP, start + beat, 0.3, 70)
                s.note(bass, root - 12 + up, start + beat, 0.45, 96)
                s.note(bass, root + up, start + beat + 0.5, 0.45, 88)
                for tone in tones:
                    s.note(accordion, tone + up, start + beat + 0.5, 0.25, 50)
            for tone in tones:
                s.note(pad, tone + 12 + up, start, 4, 56)
            if name != "A":
                for off in (0, 0.75, 1.5):
                    for tone in tones:
                        s.note(brass, tone + 12 + up, start + off, 0.4, 80)
        s.note(9, CRASH, at, 1, 90)
        at += 4 * len(harmony.split())
    for tone in chord("Em")[1]:
        s.note(brass, tone + 13, at, 2, 100)
    s.note(bass, chord("Em")[0] - 11, at, 2, 105)
    s.note(9, CRASH, at, 2, 100)
    s.render("vesillia_na_kurkchi")


def dance():
    """Танец у клуба: греческий танец, который начинается шагом и кончается бегом."""
    s = Song(4)
    a = melody("D5 .5 F#5 .5 A5 .5 F#5 .5 G5 .5 F#5 .5 E5 .5 D5 .5 | C#5 .5 E5 .5 G5 .5 E5 .5 F#5 .5 E5 .5 D5 .5 C#5 .5 |"
               "D5 .5 F#5 .5 A5 .5 D6 .5 C#6 .5 B5 .5 A5 1 | B5 .5 A5 .5 G5 .5 F#5 .5 G5 1 B5 1 |"
               "A5 .5 G5 .5 F#5 .5 G5 .5 A5 1 F#5 1 | E5 .5 F#5 .5 G5 .5 F#5 .5 E5 1 C#5 1 |"
               "C#5 .5 D5 .5 E5 .5 G5 .5 F#5 .5 E5 .5 C#5 .5 E5 .5 | D5 2 A5 1 D5 1")
    b = melody("B5 1 B5 .5 C#6 .5 D6 1 C#6 .5 B5 .5 | A#5 1 A#5 .5 B5 .5 C#6 1 F#5 1 |"
               "B5 .5 A5 .5 G5 .5 F#5 .5 E5 1 D5 1 | C#5 2 F#5 2 | G5 1 B5 .5 G5 .5 D6 1 B5 1 |"
               "A5 1 F#5 .5 A5 .5 D6 2 | C#6 .5 B5 .5 A5 .5 G5 .5 F#5 .5 E5 .5 C#5 1 | D5 3 r 1")
    parts = {"A": (a, "D A D G D A A7 D"), "B": (b, "Bm F# Bm F# G D A D"), "I": ([], "D A D A")}
    lead, second = s.channel(STEEL, 50, 110), s.channel(STEEL, 84, 84)
    guitar, bass, fiddle = s.channel(GUITAR, 70, 92), s.channel(32, 64, 108), s.channel(VIOLIN, 36, 74)
    at = 0.0
    for k, name in enumerate("IAABBAABBAAB"):
        notes, harmony = parts[name]
        s.line(lead, notes, at, 100, 0, 0.125 if k < 7 else 0.25)
        if k > 2:
            s.line(second, notes, at, 78, -12, 0.25)
        if k > 6:
            s.line(fiddle, notes, at, 76)
        bars = harmony.split()
        for bar, title in enumerate(bars):
            root, tones = chord(title)
            start = at + bar * 4
            s.tempo(start, 84 + 92 * (start / 368) ** 1.4)
            for beat in (0, 2):
                s.note(bass, root - 12 + (7 if beat else 0), start + beat, 0.9, 98)
                for tone in tones:
                    s.note(guitar, tone, start + beat + 1, 0.4, 76)
                    if k > 4:
                        s.note(guitar, tone, start + beat + 1.5, 0.3, 58)
            if k > 2:
                for beat in range(4):
                    s.note(9, TAMB, start + beat + 0.5, 0.2, 58)
                    s.note(9, CLAP if beat % 2 else KICK, start + beat, 0.2, 66)
        at += 4 * len(bars)
    for channel, up in ((lead, 12), (guitar, 0), (fiddle, 12)):
        for tone in chord("D")[1]:
            s.note(channel, tone + up, at, 1.5, 105)
    s.note(bass, chord("D")[0] - 12, at, 1.5, 110)
    s.render("tanets_u_kluba")


def jingles():
    """Позывные: несколько нот, по которым станцию узнаёшь не глядя."""
    for name, program, bpm, text, title in (
            ("jingle_pochti_evropa", 81, 132, "E5 .5 G5 .5 C6 .5 D6 .5 E6 1.5 r .5", "C"),
            ("jingle_kavun", ACCORDION, 126, "A4 .5 C5 .5 E5 .5 A5 .5 G#5 .5 B5 .5 A5 1", "Am"),
            ("jingle_garazh", STEEL, 96, "E4 .5 A4 .5 C5 .5 B4 .5 A4 2", "Am"),
            ("jingle_chir_chir", STEEL, 112, "D5 .25 D#5 .25 F#5 .5 G5 .5 A5 .5 D6 1.5", "D")):
        s = Song(name)
        s.tempo(0, bpm)
        notes = melody(text)
        s.line(s.channel(program, 64, 108), notes, 0.0, 105, 0, 0.125 if name.endswith("chir") else 0.0)
        end = sum(length for _, length in notes) - notes[-1][1]
        for tone in chord(title)[1]:
            s.note(s.channel(PIANO, 64, 90), tone, end, 2, 90)
        s.note(s.channel(BASS, 64, 105), chord(title)[0] - 12, end, 2, 105)
        s.note(9, CRASH, end, 2, 70)
        s.render(name)


def static():
    """Помехи, пока ручка настройки едет между станциями. Петля."""
    noise = np.random.default_rng(5)
    n = RATE * 2
    x = np.fft.irfft(np.fft.rfft(noise.normal(size=n)) * np.interp(
        np.fft.rfftfreq(n, 1 / RATE), [0, 300, 900, 4000, 9000, RATE / 2], [0, 0.2, 1, 0.7, 0.1, 0]), n)
    t = np.arange(n) / RATE
    x = x / np.abs(x).max() * (0.6 + 0.3 * np.sin(2 * np.pi * 2.5 * t))
    x += 0.07 * np.sin(2 * np.pi * 900 * t + 260 * np.sin(2 * np.pi * 0.5 * t))  # свист соседней станции
    with tempfile.NamedTemporaryFile(suffix=".raw") as raw:
        raw.write((x * 0.4 * 32767).astype("<i2").tobytes())
        raw.flush()
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", raw.name,
                        "-c:a", "libvorbis", "-q:a", "1", "-map_metadata", "-1", str(OUT / "static.ogg")], check=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for make in (polka, waltz, disco, dance, jingles, static):
        make()
