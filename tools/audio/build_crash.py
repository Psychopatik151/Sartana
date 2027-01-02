"""Готовит звуки аварий и крики сбитых прохожих.

Запуск: pip install numpy scipy piper-tts && python tools/audio/build_crash.py
Записи Freesound из набора FSD50K (все CC0) скачиваются в raw_data/audio, голоса Piper в raw_data/piper.
Голоса dmitri, denis и ukrainian_tts обучены на записях CC0, настоящих людей из посёлка в них нет.
Фразы и их звук лежат парами: assets/audio/yells/yells.json и файлы .ogg. Нужен ffmpeg.
"""
import csv
import json
import subprocess
import urllib.request
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

SR = 44100
RAW, VOICES = Path("raw_data/audio"), Path("raw_data/piper")
CAR, YELLS = Path("assets/audio/car"), Path("assets/audio/yells")
CLIPS = "https://huggingface.co/datasets/Fhrozen/FSD50K/resolve/main/clips/dev/%s.wav"
PIPER = "https://huggingface.co/rhasspy/piper-voices/resolve/main/"
MODELS = {
    "dmitri": "ru/ru_RU/dmitri/medium/ru_RU-dmitri-medium.onnx",
    "denis": "ru/ru_RU/denis/medium/ru_RU-denis-medium.onnx",
    "tetiana": "uk/uk_UA/ukrainian_tts/medium/uk_UA-ukrainian_tts-medium.onnx",
}
# записи Freesound, все CC0: автор, название, в каких файлах игры
SOURCES = {
    "414848": ("Link-Boy", "metal bang.mp3", "car/hit.wav car/gate.wav"),
    "48980": ("Lunardrive", "Metal Door Slam_SoundSmith.wav", "car/hit.wav car/thump.wav car/gate.wav"),
    "340496": ("mickyman5000", "Metallic_Barrel_Hits_Various.wav", "car/hit.wav car/gate.wav"),
    "345440": ("Artmasterrich", "Thud_01", "car/hit.wav car/thump.wav car/body.wav"),
    "346693": ("Adam_N", "Body fall_03.wav", "car/thump.wav car/body.wav"),
    "367624": ("FxKid2", "Crash.wav", "car/hit.wav car/glass.wav"),
    "371786": ("Iamgiorgio", "G8_breaking window.mp3", "car/glass.wav"),
    "249931": ("hintringer", "pressing a light toggle switch", "car/switch.wav"),
    "220818": ("EricSueiro", "Man frightened yelling.wav", "yells/scream_man_1.ogg"),
    "336537": ("chrillz3r", "Scream, frightened", "yells/scream_man_2.ogg"),
    "391362": ("guamorims", "Cry of fear - Man.wav", "yells/scream_man_3.ogg"),
    "131709": ("oldedgar", "Jared Helm.wav", "yells/scream_man_4.ogg"),
    "384213": ("Vidrik", "Woman scream.wav", "yells/scream_woman_1.ogg"),
    "219663": ("saraonsins", "high-pitched scream.wav", "yells/scream_woman_2.ogg"),
}
# вскрики в миг удара: запись, начало и конец, с
SCREAMS = {"man": [("220818", 0, .8), ("336537", 1.05, 2.1), ("391362", 0, 1.0), ("131709", .15, .9)],
           "woman": [("384213", .65, 1.7), ("219663", 0, 1.2)]}
# что на экране, что произносит голос (если пишется иначе), голос
MEN = [
    ("Бля-а-а, нога!", "Бляаа, нога!", "dmitri"),
    ("Куда прёшь, сука?!", "", "denis"),
    ("Ты шо, охуел?!", "Ты шо, охуел?!", "dmitri"),
    ("Ёб твою мать! Глаза разуй!", "", "denis"),
    ("Права купил, а ездить не купил, блядь!", "", "dmitri"),
    ("Шоб у тебя колёса поотваливались, падла!", "", "denis"),
    ("Я ж за хлебом вышел, ёпта!", "", "dmitri"),
    ("Пиздец, рёбра! Всё, больничный!", "", "denis"),
    ("Стой, гандон! Я номера запомнил!", "", "dmitri"),
    ("Та шоб тебе кабачки не родили, мудак!", "", "denis"),
]
WOMEN = [
    ("Ой, мамо, вбивають!", "ой, мамо, вбивають!", "tetiana"),
    ("Та шоб тебе пiдняло й гепнуло, скотина!", "та шоб тебе підняло й гепнуло, скотина!", "tetiana"),
    ("Куди преш, сука, тут люди ходять!", "куди преш, сука, тут люди ходять!", "tetiana"),
    ("Йоб твою мать, мої яйця! Десяток був!", "йоб твою мать, мої яйця! десяток був!", "tetiana"),
    ("Я твою матір знаю, падлюко!", "я твою матір знаю, падлюко!", "tetiana"),
]
NEAR = [  # успел отскочить
    ("Э, блядь! Тут люди ходят!", "", "denis", "man"),
    ("Гонщик хуев!", "", "dmitri", "man"),
    ("Совсем ёбнулся?!", "", "denis", "man"),
    ("Та ти шо, здурiв, паразит?!", "та ти шо, здурів, паразит?!", "tetiana", "woman"),
    ("Тихiше, йолоп!", "тихіше, йолоп!", "tetiana", "woman"),
]


def fetch(url, path):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        urllib.request.urlretrieve(url, path)
    return path


def read(path, start=0.0, end=None):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").astype(float)
    return x[int(start * SR):int(end * SR) if end else None]


def clip(number, start=0.0, end=None):
    return read(fetch(CLIPS % number, RAW / f"{number}.wav"), start, end)


def onset(x):
    """Обрезает тишину до удара."""
    return x[max(np.argmax(np.abs(x) > .25 * np.abs(x).max()) - 60, 0):]


def band(x, low, high):
    return sosfilt(butter(2, [low, high], "bandpass", fs=SR, output="sos"), x)


def pitch(x, factor):
    """Ниже и медленнее при factor < 1."""
    return resample_poly(x, 100, round(100 * factor))


def mix(length, *layers):
    out = np.zeros(int(length * SR))
    for x, gain, at in layers:
        x = x / (np.abs(x).max() + 1e-9) * gain
        i = int(at * SR)
        n = min(len(x), len(out) - i)
        out[i:i + n] += x[:n]
    return out


def finish(x, peak=.89, drive=1.0, tail=.05):
    x = np.tanh(x / np.abs(x).max() * drive)
    n = int(tail * SR)
    x[-n:] *= np.linspace(1, 0, n)
    return x / np.abs(x).max() * peak


def save_wav(path, x):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(SR)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def save_ogg(path, x):
    save_wav(Path("/tmp/yell.wav"), x)
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "/tmp/yell.wav", "-c:a", "libvorbis", "-q:a", "3", str(path)], check=True)


def crash_sounds():
    bang, slam = onset(clip("414848")), onset(clip("48980"))
    barrel = onset(clip("340496", .45, 1.1))
    thud, fall, glass = onset(clip("345440")), onset(clip("346693")), onset(clip("367624"))
    save_wav(CAR / "hit.wav", finish(mix(1.5, (pitch(slam, .62), 1, 0), (pitch(bang, .7), .9, .006), (pitch(barrel, .55), .55, .02),
                                           (pitch(barrel, .8), .3, .13), (pitch(thud, .5), .8, 0), (band(glass, 400, 5000), .18, .05)), drive=1.8))
    save_wav(CAR / "glass.wav", finish(mix(2.2, (onset(clip("371786")), 1, 0), (glass, .5, .01)), tail=.3))
    save_wav(CAR / "thump.wav", finish(mix(.55, (pitch(thud, .55), 1, 0), (band(pitch(slam, .5), 50, 900), .5, 0), (pitch(fall, .7), .4, .01)), drive=1.3))
    save_wav(CAR / "gate.wav", finish(mix(2.2, (pitch(bang, .85), 1, 0), (pitch(barrel, .7), .7, .03), (pitch(barrel, 1.1), .35, .32),
                                          (pitch(slam, .8), .5, .0), (pitch(barrel, .9), .25, .62)), drive=1.5, tail=.3))
    save_wav(CAR / "body.wav", finish(mix(.8, (fall, 1, 0), (pitch(thud, .7), .8, .005)), drive=1.2))
    save_wav(CAR / "switch.wav", finish(onset(clip("249931", .7, .95)), peak=.5))


def speak(voice, text):
    from piper_tts import PiperVoice, SynthesisConfig
    path = VOICES / Path(MODELS[voice]).name
    fetch(PIPER + MODELS[voice], path)
    fetch(PIPER + MODELS[voice] + ".json", Path(str(path) + ".json"))
    model = speak.loaded.setdefault(voice, None) or PiperVoice.load(str(path))
    speak.loaded[voice] = model
    with wave.open("/tmp/say.wav", "wb") as f:
        model.synthesize_wav(text, f, syn_config=SynthesisConfig(
            speaker_id=2 if voice == "tetiana" else None, length_scale=.95, noise_scale=.8, noise_w_scale=.7))
    return read("/tmp/say.wav")


speak.loaded = {}


def shout(x, lift):
    """Из спокойной речи крик: выше, громче, с хрипом и без низов."""
    x = pitch(x, lift)
    x = x / np.abs(x).max()
    level = np.sqrt(sosfilt(butter(1, 12, fs=SR, output="sos"), x * x).clip(1e-5))
    x = x / (level + .08)
    x = band(x, 180, 9000) + 1.2 * band(x, 1400, 4200)
    return finish(x, peak=.85, drive=2.4)


def yells():
    table = {"man": [], "woman": [], "near_man": [], "near_woman": [], "scream_man": [], "scream_woman": []}
    rows = [("man", *row) for row in MEN] + [("woman", *row) for row in WOMEN] + [("near_" + row[3], *row[:3]) for row in NEAR]
    for kind, text, said, voice in rows:
        name = f"{kind}_{len(table[kind]) + 1}"
        save_ogg(YELLS / f"{name}.ogg", shout(speak(voice, said or text), {"dmitri": 1.12, "denis": 1.16, "tetiana": 1.08}[voice]))
        table[kind].append({"text": text.replace("i", "і"), "file": f"{name}.ogg"})
    for who, clips in SCREAMS.items():
        for number, start, end in clips:
            name = f"scream_{who}_{len(table['scream_' + who]) + 1}"
            save_ogg(YELLS / f"{name}.ogg", finish(clip(number, start, end), peak=.85, tail=.12))
            table["scream_" + who].append({"text": "", "file": f"{name}.ogg"})
    (YELLS / "yells.json").write_text(json.dumps(table, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")


def list_sources():
    """Дописывает записи в общий список. build_audio.py пишет его заново, поэтому этот скрипт запускайте после."""
    path = Path("assets/audio/audio_sources.csv")
    with open(path, newline="", encoding="utf-8") as f:
        old = [row for row in csv.reader(f) if row[0] not in SOURCES]
    with open(path, "w", newline="", encoding="utf-8") as f:
        table = csv.writer(f, lineterminator="\n")
        table.writerows(old)
        for number, (author, title, files) in SOURCES.items():
            table.writerow([number, author, title, "CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/",
                            f"https://freesound.org/s/{number}/", "вырезано, изменена высота, смешано", files])


if __name__ == "__main__":
    crash_sounds()
    yells()
    list_sources()
