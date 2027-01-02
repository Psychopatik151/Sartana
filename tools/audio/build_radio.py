"""Скачивает песни со свободной лицензией для радио в машине и сжимает их.

Нужны: pip install requests pyarrow и ffmpeg. Запуск: python tools/audio/build_radio.py
Результат: assets/audio/radio/*.ogg и список авторов assets/audio/radio/radio_sources.csv.
Песни берутся из наборов данных с записями Free Music Archive и Jamendo на Hugging Face.
"""
import csv
import io
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pyarrow.parquet as pq
import requests

OUT = Path(__file__).resolve().parents[2] / "assets/audio/radio"
HUB = "https://huggingface.co/datasets/"
FMA = HUB + "benjamin-paine/free-music-archive-full/resolve/main/data/train-%05d-of-00972.parquet"
JAMENDO = HUB + "amaai-lab/JamendoMaxCaps/resolve/main/data/train-%05d-of-02272.parquet"
BY3 = ("CC BY 3.0", "https://creativecommons.org/licenses/by/3.0/")
BY4 = ("CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/")
SITE = "https://freemusicarchive.org/music/"
TRACK = "https://www.jamendo.com/track/"

# имя файла: набор, (файл, группа, строка), автор, название, лицензия, страница
SONGS = {
    "alive": (FMA, (886, 0, 46), "Mise", "Alive (Doing It Right)", BY4, SITE + "Mise/Alive_Doing_It_Right/MISE_-_Alive_Doing_It_Right_-_Single_-_01_Alive_Doing_It_Right"),
    "this_is_love": (FMA, (781, 0, 33), "Telepathic Teddy Bear", "This Is Love", BY4, SITE + "Telepathic_Teddy_Bear/Reactions/Telepathic_Teddy_Bear_-_Reactions_-_08_This_Is_Love"),
    "summer_is_gone": (FMA, (874, 0, 9), "Mike B. Fort", "The Summer Is Gone", BY4, SITE + "Mike_BFort/The_Single/The_Summer_Is_Gone"),
    "i_need_you": (FMA, (687, 0, 35), "Jey Row", "I Need You", BY4, "https://freemusicarchive.org/"),
    "disco_high": (FMA, (232, 0, 8), "UltraCat", "Disco High", BY3, SITE + "UltraCat/Disco_High/ultracat_-_01_-_disco_high"),
    "reality_show": (FMA, (131, 0, 34), "Chervona", "Reality Show", BY4, "https://freemusicarchive.org/"),
    "ochi_chyornie": (FMA, (131, 0, 35), "Chervona", "Ochi Chyornie", BY4, "https://freemusicarchive.org/"),
    "na_obochine": (JAMENDO, (2038, 0, 60), "ВОЛАНД", "На обочине", BY3, TRACK + "486868"),
    "vecher": (JAMENDO, (1100, 0, 18), "Александр Гусев", "Вечер", BY3, TRACK + "728680"),
    "insomnia": (JAMENDO, (1686, 0, 70), "Дмитрий Криштовчук", "Insomnia", BY3, TRACK + "1722061"),
    "folklore_allure": (JAMENDO, (511, 1, 37), "Kara Square", "Folklore Allure", BY3, TRACK + "1626493"),
    "balkan_waltz": (JAMENDO, (1449, 1, 52), "Toby Darling", "Balkan Waltz", BY3, TRACK + "1355917"),
    "ancient_greek_folk": (JAMENDO, (373, 1, 38), "Ivan Tregub", "Ancient Greek Folk", BY3, TRACK + "1465844"),
    "vyhodi_gulyat": (JAMENDO, (503, 1, 21), "Sergey Andreev", "Выходи со мной гулять", BY3, TRACK + "1616339"),
    "ogromnoe_solntse": (JAMENDO, (1585, 1, 48), "Денис Кадочников", "Огромное солнце", BY3, TRACK + "1565639"),
}


class Remote(io.RawIOBase):
    """Файл на сервере, из которого читаются только нужные куски."""

    def __init__(self, url):
        self.place, self.url = 0, url
        self.size = int(self._get(0, 1).headers["content-range"].split("/")[1])

    def _get(self, start, end):
        for attempt in range(12):  # сервер иногда отдаёт ссылку на недоступное зеркало
            try:
                answer = requests.get(self.url, headers={"Range": f"bytes={start}-{end - 1}"}, timeout=120)
                if answer.status_code == 206:
                    return answer
            except requests.RequestException:
                pass
            time.sleep(1 + attempt)
        raise OSError(self.url)

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.place

    def seek(self, offset, whence=0):
        self.place = offset + (0, self.place, self.size)[whence]
        return self.place

    def readinto(self, buffer):
        end = min(self.size, self.place + len(buffer))
        if end <= self.place:
            return 0
        data = self._get(self.place, end).content
        buffer[:len(data)] = data
        self.place += len(data)
        return len(data)


def record(source, place):
    number, group, row = place
    table = pq.ParquetFile(io.BufferedReader(Remote(source % number), 4 << 20), buffer_size=4 << 20)
    for index, batch in enumerate(table.iter_batches(batch_size=1, row_groups=[group], columns=["audio"])):
        if index == row:
            return batch.to_pylist()[0]["audio"]["bytes"]


def build(name):
    source, place = SONGS[name][:2]
    # моно и частоты до 16 кГц, как у FM-приёмника с одним динамиком; громкость у всех одна
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "-", "-map", "0:a", "-af",
                    "silenceremove=start_periods=1:start_threshold=-50dB,loudnorm=I=-16:TP=-1.5:LRA=9,aresample=32000",
                    "-ac", "1", "-c:a", "libvorbis", "-q:a", "1", "-map_metadata", "-1", str(OUT / f"{name}.ogg")],
                   input=record(source, place), check=True)
    print(name)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(build, sys.argv[1:] or SONGS))
    with open(OUT / "radio_sources.csv", "w", newline="", encoding="utf-8") as file:
        table = csv.writer(file, lineterminator="\n")
        table.writerow(["file", "author", "title", "license", "license_url", "source", "changes"])
        for name, (_, _, author, title, licence, page) in SONGS.items():
            table.writerow([f"{name}.ogg", author, title, *licence, page, "сведено в моно, сжато, выровнена громкость"])
