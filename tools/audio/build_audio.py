"""Готовит звуки игры из записей Freesound, взятых из набора FSD50K.

Запуск: pip install numpy scipy && python tools/audio/build_audio.py
Только дождь и гром, остальные файлы не меняются: python tools/audio/build_audio.py weather
Записи скачиваются в raw_data/audio. Нужен ffmpeg. Результат: assets/audio и assets/audio/audio_sources.csv.
"""
import csv
import subprocess
import sys
import urllib.request
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.ndimage import label, maximum, maximum_filter1d, uniform_filter, uniform_filter1d
from scipy.signal import butter, istft, sosfiltfilt, stft

SR = 44100
RAW = Path("raw_data/audio")
OUT = Path("assets/audio")
CLIPS = "https://huggingface.co/datasets/Fhrozen/FSD50K/resolve/main/clips/dev/%s.wav"
CC0 = ("CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/")
BY = ("CC BY 3.0", "https://creativecommons.org/licenses/by/3.0/")
SOURCES = {  # номер записи на Freesound: (автор, название, лицензия)
    "162514": ("Chippy569", "21_500_Distant.wav", CC0),
    "162507": ("Chippy569", "19_500_4062.wav", CC0),
    "162510": ("Chippy569", "19_2500_4062.wav", CC0),
    "162513": ("Chippy569", "20_6500_4062.wav", CC0),
    "162520": ("Chippy569", "21_6500_Distant.wav", CC0),
    "173062": ("Zabuhailo", "startCarMoskwich412.wav", BY),
    "387675": ("Jagadamba", "Car engine stopping", BY),
    "387983": ("DCPoke", "Car Door Open and Close 01.wav", CC0),
    "420356": ("Eponn", "Crash.wav", CC0),
    "352207": ("InspectorJ", "Crunching, Wooden Fence, A.wav", BY),
    "71739": ("audible-edge", "Chrysler LHS tire squeal 04 (04-25-2009).wav", BY),
    "273113": ("sturmankin", "paving_10c_startassneakers_run.wav", CC0),
    "278925": ("sturmankin", "soil_11c_sneakers_run.wav", CC0),
    "401346": ("GiocoSound", "SFX_Steps_Gravel_Run.wav", CC0),
    "395564": ("SoundsForHim", "Running in forest/grass.MP3", CC0),
    "411846": ("SamuelGremaud", "WIND CROSSING REEDS - 2", CC0),
    "323629": ("klankbeeld", "reed-grass in wind 02.wav", BY),
    "194515": ("Zabuhailo", "birds_early_morning_5.flac", BY),
    "342254": ("Baldirideltasona", "Tortola Turca- Ariadna i Nerea.wav", BY),
    "66018": ("ERH", "House Martin 4.wav", BY),
    "122764": ("Grigore", "Birds.wav", BY),
    "204522": ("klankbeeld", "Skylark 02 130720_00.wav", BY),
    "395222": ("AGC66", "crickets2.wav", CC0),
    "392636": ("dobroide", "20170507_rooster.crowing.wav", BY),
    "391313": ("cabled_mess", "Rooster Crowing_27112016 [Processed]", CC0),
    "433697": ("dersuperanton", "Barking dog far away", BY),
    "120583": ("dobroide", "20110503_clucking.01.wav", BY),
    "18809": ("Koops", "Rain_Pouring_03_LOOP.wav", BY),
    "334149": ("svampen", "Rain-Heavy-Loopable.wav", BY),
    "50058": ("vibe_crc", "rain_session_13sec_2007.wav", CC0),
    "320049": ("InspectorJ", "Thunder, Very Close, No Rain, B.wav", BY),
    "194849": ("aaronstar", "NM-Mejor-Lado-Thunder-01.wav", CC0),
    "434352": ("mattoad", "2 distant thunder claps.wav", CC0),
    "378347": ("13FPanska_Mikova_Adela", "13FMikovaA_simson volnoběh.wav", CC0),
    "378349": ("13FPanska_Mikova_Adela", "13FMikovaA_simson motor.wav", CC0),
    "97159": ("loljames", "CPI Scooter Fast Start and acceleration.wav", BY),
    "321073": ("elliotlp", "Bubble Engine Starting", CC0),
    "107228": ("lonemonk", "Triumph start and idle.wav", BY),
}
TEST = {"107228"}  # эти записи лежат в проверочной части набора
rng = np.random.default_rng(2103)
used = {}


def clip(number, start=0.0, end=None):
    path = RAW / f"{number}.wav"
    if not path.exists():
        RAW.mkdir(parents=True, exist_ok=True)
        (RAW.parent / ".gdignore").touch()  # чтобы Godot не импортировал исходники
        urllib.request.urlretrieve((CLIPS.replace("/dev/", "/eval/") if number in TEST else CLIPS) % number, path)
    rate, data = wavfile.read(path)
    assert rate == SR and data.ndim == 1
    return data[int(start * SR):None if end is None else int(end * SR)] / 32768.0


def band(x, low=None, high=None, order=4):
    if low:
        x = sosfiltfilt(butter(order, low, "high", fs=SR, output="sos"), x)
    if high:
        x = sosfiltfilt(butter(order, high, "low", fs=SR, output="sos"), x)
    return x


def fade(x, fade_in=0.01, fade_out=0.05):
    x = x.copy()
    a, b = int(fade_in * SR), int(fade_out * SR)
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


def level(x, rms_db, peak=0.97):
    """Выравнивает громкость, выбросы мягко прижимает."""
    x = (x - x.mean()) * 10 ** (rms_db / 20) / x.std()
    return np.where(abs(x) > 0.7, np.sign(x) * (0.7 + (peak - 0.7) * np.tanh((abs(x) - 0.7) / (peak - 0.7))), x)


def loop(x, seconds, tonal=False):
    """Петля без щелчка: хвост плавно переходит в начало. Для мотора ищет совпадение фазы."""
    n = int(seconds * SR)
    length = len(x) - n
    if tonal:
        tail = x[:n]
        best = max(range(length - SR // 15, length), key=lambda i: float(np.dot(tail, x[i:i + n])))
        length = best
    t = np.linspace(0, 1, n)
    up, down = (t, 1 - t) if tonal else (np.sin(t * np.pi / 2), np.cos(t * np.pi / 2))
    y = x[:length].copy()
    y[:n] = x[:n] * up + x[length:length + n] * down
    return y


def denoise(x, strength=1.6):
    """Убирает ровное шипение записи: оставляет только то, что громче обычного уровня в своей полосе."""
    _, _, z = stft(x, SR, nperseg=1024)
    power = uniform_filter(abs(z) ** 2, (3, 5))
    floor = np.percentile(power, 30, axis=1, keepdims=True) * strength
    # Слабые одиночные пятна не связаны с голосом и журчат, их убираем целиком
    spots, count = label(power > floor)
    strong = np.append(False, maximum(power / (floor + 1e-15), spots, range(1, count + 1)) > 5)
    gain = uniform_filter(np.where(strong[spots], np.clip(1 - floor / (power + 1e-15), 0.03, 1), 0.03), (3, 3))
    return istft(z * gain, SR, nperseg=1024)[1][:len(x)]


def even(x, seconds=0.5):
    """Сглаживает порывы и редкие щелчки, чтобы в петле не было узнаваемых мест."""
    x = x / np.sqrt(uniform_filter1d(x ** 2, int(seconds * SR), mode="wrap")) ** 0.8
    peak = maximum_filter1d(abs(x), SR // 50, mode="wrap")
    peak = uniform_filter1d(np.maximum(peak / (2.2 * np.median(peak)), 1), SR // 50, mode="wrap")
    return x / peak / x.std()


def texture(parts, seconds, grain, density=2):
    """Длинный ровный шум из случайных кусков записи."""
    n, g = int(seconds * SR), int(grain * SR)
    y, window = np.zeros(n + g), np.sin(np.linspace(0, np.pi, g))
    for at in range(0, n, g // density):
        x = parts[rng.integers(len(parts))]
        i = rng.integers(0, len(x) - g)
        y[at:at + g] += x[i:i + g] * window
    y[:g] += y[n:n + g]
    return y[:n]


def save(name, x, sources, ogg=False):
    path = OUT / name
    path.parent.mkdir(parents=True, exist_ok=True)
    wav = path.with_suffix(".wav")
    wavfile.write(wav, SR, (np.clip(x, -1, 1) * 32767).astype("<i2"))
    if ogg:
        path = path.with_suffix(".ogg")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "4",
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path], check=True)
        wav.unlink()
    else:
        path = wav
    for number in sources:
        used.setdefault(number, []).append(path.relative_to(OUT).as_posix())
    print(f"{path.relative_to(OUT)}  {len(x) / SR:.1f} с")


def loudness(x, window=0.05):
    """Громкость самого громкого момента в дБ с поправкой на слух (кривая A)."""
    f = np.fft.rfftfreq(len(x), 1 / SR) ** 2
    curve = 1.2589 * 12194 ** 2 * f ** 2 / (
        (f + 20.6 ** 2) * np.sqrt((f + 107.7 ** 2) * (f + 737.9 ** 2)) * (f + 12194 ** 2))
    n = int(window * SR)
    power = np.convolve(np.fft.irfft(np.fft.rfft(x) * curve, len(x)) ** 2, np.ones(n) / n, "same")
    return 10 * np.log10(power.max())


def steps(name, number, low, count=6, length=0.3, loud=-19):
    """Вырезает отдельные шаги: самые чёткие одиночные удары, по разным местам записи."""
    x = band(clip(number), low)
    hop = SR // 200
    env = np.sqrt(np.convolve(x ** 2, np.ones(hop * 4) / (hop * 4), "same"))[::hop]
    size, span = len(env), int(length * 200)
    order = np.argsort(-env)
    clarity = {}
    for i in order[:size // 3]:
        if i < 20 or i + 70 >= size or any(abs(i - j) < 50 for j in clarity):
            continue
        # до удара тихо, после него нет второго такого же
        clarity[i] = env[i] / (env[i - 18:i - 6].mean() + env[i + 12:i + span].max() + 1e-6)
    picked = sorted(clarity, key=clarity.get, reverse=True)[:count]
    assert len(picked) == count, (name, len(picked))
    for k, i in enumerate(sorted(picked)):
        before = x[(i - 8) * hop:i * hop]  # файл начинается прямо перед ударом, чтобы звук не опаздывал
        start = (i - 8) * hop + int(np.argmax(abs(before) > 0.1 * abs(x[(i - 8) * hop:(i + 4) * hop]).max())) - int(0.006 * SR)
        part = fade(x[start:start + int(length * SR)], 0.005, 0.12)
        for _ in range(8):  # острый щелчок прижимается, поэтому громкость подбирается в несколько проходов
            part = level(part, 20 * np.log10(part.std()) + loud - loudness(part), 0.92)
        save(f"steps/{name}_{k + 1}", part, [number])


def weather():
    """Гроза: петля ливня и три раската. Свой генератор случайных чисел, чтобы результат не зависел от остальных звуков."""
    global rng
    rng = np.random.default_rng(1807)
    rain = [band(clip(number, start), 120) for number, start in [("18809", 0), ("334149", 0), ("50058", 2.5)]]
    rain = texture([x / x.std() for x in rain], 24, 4, 4)  # куски внахлёст, конец уже сведён с началом
    save("weather/rain", level(rain, -21), ["18809", "334149", "50058"], True)
    # Первый раскат близкий и резкий, два других далёкие. Громкость по пику, чтобы удар не искажался
    for k, (number, start, end, high, fade_out, peak) in enumerate([
        ("320049", .42, 9.4, None, 5.5, .92), ("194849", 4.4, 13.4, 5000, 4.5, .8), ("434352", 4.95, 12.9, 2500, 4.0, .7),
    ]):
        x = fade(band(clip(number, start, end), 25, high), .01, fade_out)
        save(f"weather/thunder_{k + 1}", x * peak / abs(x).max(), [number], True)


def write_sources():
    with open(OUT / "audio_sources.csv", "w", newline="", encoding="utf-8") as out:
        table = csv.writer(out, lineterminator="\n")
        table.writerow(["freesound_id", "author", "title", "license", "license_url", "source_url", "changes", "files"])
        for number, (author, title, (license_name, license_url)) in SOURCES.items():
            table.writerow([number, author, title, license_name, license_url, f"https://freesound.org/s/{number}/",
                            "вырезано, отфильтровано, выровнена громкость", " ".join(used[number])])


if sys.argv[1:] == ["weather"]:
    weather()
    with open(OUT / "audio_sources.csv", newline="", encoding="utf-8") as old:
        for row in csv.DictReader(old):
            used.setdefault(row["freesound_id"], row["files"].split())
    write_sources()
    sys.exit()

# Мотор. Рядом частота вспышек: обороты = частота * 30 (четыре цилиндра, четыре такта)
def even(x, db=-19):
    """Равняет петли мотора по громкости, на треть учитывая чувствительность уха (кривая A): иначе низкие обороты тихие."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    ear = 1.26 * 12194 ** 2 * f ** 4 / ((f ** 2 + 20.6 ** 2) * (f ** 2 + 12194 ** 2)
                                        * np.sqrt((f ** 2 + 107.7 ** 2) * (f ** 2 + 737.9 ** 2)))
    power = abs(np.fft.rfft(x - x.mean())) ** 2
    return level(x, db - 3 * np.log10((power * ear ** 2).sum() / power.sum()))


save("car/engine_idle", even(loop(band(clip("162514"), 28, 9000), .25, True)), ["162514"])
save("car/engine_load_low", even(loop(band(clip("162507"), 28), .2, True)), ["162507"])
save("car/engine_load_mid", even(loop(band(clip("162510"), 28), .25, True)), ["162510"])
save("car/engine_load_high", even(loop(band(clip("162513"), 28), .2, True)), ["162513"])
save("car/engine_coast_mid", even(loop(band(clip("173062", 3.3, 6.8), 28), .25, True)), ["173062"])
save("car/engine_coast_high", even(loop(band(clip("162520"), 28), .2, True)), ["162520"])
save("car/engine_start", level(fade(clip("173062", 0, 2.2), .01, .9), -18), ["173062"])
save("car/engine_stop", level(fade(clip("387675", 2.7, 4.6), .03, .4), -20), ["387675"])
save("car/door_open", level(fade(clip("387983", .36, 1.3), .01, .25), -20), ["387983"])
save("car/door_close", level(fade(clip("387983", 2.72, 3.25), .01, .2), -17), ["387983"])

# Шины
bang, planks = clip("420356", 0, 1.3), clip("352207", .45, .95) * .5  # удар в забор: железо и доски
bang[int(.03 * SR):][:len(planks)] += planks
save("car/crash", level(fade(bang, .002, .5), -15), ["420356", "352207"])
save("car/skid", level(loop(band(clip("71739", 3.5, 13.5), 480), 1.0), -17), ["71739"])
gravel = band(clip("401346"), 150)
save("car/gravel_roll", level(texture([gravel], 6, .18, 14), -20), ["401346"])
noise = np.fft.irfft(np.fft.rfft(rng.standard_normal(6 * SR)) / np.sqrt(np.arange(3 * SR + 1) + 50.0))
spectrum = np.fft.rfft(noise)
f = np.fft.rfftfreq(len(noise), 1 / SR)
noise = np.fft.irfft(spectrum * (f / 90) ** 2 / (1 + (f / 90) ** 2) / (1 + (f / 1100) ** 2))
save("car/road_roll", level(noise, -20), [])  # шорох асфальта, сделан из шума

# Шаги
steps("asphalt", "273113", 60)
steps("soil", "278925", 60)
steps("gravel", "401346", 60, length=.34)
steps("grass", "395564", 150, length=.34)

# Фон
reeds, gusts = even(band(clip("411846", .3, 9.9), 180)), even(band(clip("323629"), 180))
save("ambience/wind_leaves", level(texture([reeds, reeds, gusts], 40, 4), -23), ["411846", "323629"], True)
hum = even(band(clip("194515", 9, 17), 60, 900))
save("ambience/village_hum", level(even(texture([hum], 30, 3.5)), -23), ["194515"], True)
save("ambience/crickets", level(loop(even(band(clip("395222"), 3300)), 1.0), -25), ["395222"], True)

# Отдельные голоса, игра сама расставляет их вокруг игрока. Громкость такая, чтобы пики не искажались
for name, number, start, end, low, high, rms in [
    ("sparrows_1", "194515", .1, 3.9, 2300, None, -24), ("sparrows_2", "194515", 3.6, 8.4, 2300, None, -24),
    ("sparrows_3", "194515", 9.5, 13.2, 2500, None, -24),
    ("dove", "342254", .1, 3.55, 380, 2200, -20), ("martins", "66018", .1, 4.9, 2300, None, -25),
    ("songbird_1", "122764", .2, 6.0, 2300, None, -27), ("songbird_2", "122764", 9, 15.5, 2300, None, -27),
    ("skylark_1", "204522", .8, 11.5, 2000, None, -22), ("skylark_2", "204522", 11.8, 22.8, 2000, None, -22),
    ("rooster_1", "392636", .75, 2.85, 450, None, -20), ("rooster_2", "391313", 0.0, 2.3, 400, None, -20),
    ("dog", "433697", .15, 2.8, 200, None, -23), ("hen", "120583", 0.0, 1.38, 250, None, -22),
]:
    voice = denoise(band(clip(number, start, end), low, high))
    voice = fade(voice, .25 if end - start > 3 else .02, min((end - start) / 8, 1.2))
    voice *= 10 ** (rms / 20) / voice.std()
    assert abs(voice).max() < 0.97, name
    save(f"voices/{name}", voice, [number], True)


def steady(x, seconds=0.25):
    """Убирает плавное затихание: в записи мотор удаляется."""
    return x / np.sqrt(uniform_filter1d(x ** 2, int(seconds * SR)))


# Мопеды. Двухтактный мотор даёт вспышку на каждый оборот: обороты = частота * 60
save("moped/two_stroke_idle", level(loop(band(clip("378347", .1, 4.4), 60, 9000), .25, True), -20), ["378347"])
save("moped/two_stroke_mid", level(loop(steady(band(clip("378349", 1.15, 2.2), 60, 9000)), .15, True), -19), ["378349"])
save("moped/two_stroke_high", level(loop(steady(band(clip("97159", 4.3, 6.4), 60, 10000)), .2, True), -19), ["97159"])
save("moped/two_stroke_start", level(fade(clip("321073", .15, 1.7), .01, .5), -19), ["321073"])
save("moped/two_stroke_stop", level(fade(band(clip("378349", 4.6, 6.1), 60), .03, .5), -22), ["378349"])
save("moped/boxer_idle", level(loop(band(clip("107228", 6, 12), 28), .3, True), -18), ["107228"])
save("moped/boxer_start", level(fade(clip("107228", .35, 2.8), .01, .9), -18), ["107228"])

# Гроза
weather()

write_sources()
