# Источники и лицензии

Машина (`assets/models/car_2103`): [Soviet Car. VAZ-2103 Zhiguli](https://sketchfab.com/3d-models/0afaec0b8352486b836e921c77381859), автор [assg709](https://sketchfab.com/assg709), лицензия [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Изменено: размер, материалы и цвета, отдельные колёса и руль, убраны шторки, добавлен вымышленный украинский номер.

Копейка (`assets/models/car_2101`) сделана из той же модели assg709, лицензия та же, CC BY 4.0. Изменено: фары, решётка, подфарники, задние фонари, отделка, цвета и номер, добавлена наклейка.

Машина (`assets/models/car_2114`): сделана из [Lada Samara Vaz 2108](https://sketchfab.com/3d-models/8fea11575f0845fa99e7db14ecb23fe2), автор [CristianMFQ](https://sketchfab.com/cristianFQ), лицензия [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Изменено: пять дверей вместо трёх, передок, бамперы, молдинги и спойлер как у ВАЗ-2114, материалы и цвета, отдельные колёса и руль, меньше треугольников, добавлен вымышленный украинский номер.

| Что | Источник | Лицензия |
| --- | --- | --- |
| Дороги, здания, вода, поля (раскраска земли, контрольные точки) | © участники [OpenStreetMap](https://www.openstreetmap.org/copyright), [Overture Maps Foundation](https://overturemaps.org), выпуск 2026-12-16. Часть контуров зданий: Microsoft ML Buildings | [ODbL](https://opendatacommons.org/licenses/odbl/) |
| Тело главного героя (`assets/models/hero`), изменено. Скелет и анимации героя взяты у манекена | [MakeHuman](https://github.com/makehumancommunity/makehuman) | [CC0 1.0](https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.ASSETS.md) |
| Тела прохожих (`assets/models/npc`), изменены. Анимации прохожих сделаны на основе анимаций манекена | [MakeHuman](https://github.com/makehumancommunity/makehuman) | [CC0 1.0](https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.ASSETS.md) |
| Рельеф (`world/terrain`) | Copernicus DEM GLO-30, изменён: перепроецирован, пересчитан на шаг 1 м, убраны крыши и деревья, врезаны реки, добавлены придуманные мелкие неровности | [Лицензия Copernicus DEM](https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/DEM/resources/license/License-COPDEM-30.pdf) |
| Улица у школы: дороги, контуры зданий, двор (`world/street_kurkchi.tscn`, `assets/models/houses`, `tools/*.json`) | © участники OpenStreetMap, Overture Maps, выпуск 2026-12-16 | ODbL |
| Тон земли и травы у школы (`tools/street_tone.png`) | Снимки Sentinel-2 L2A за июль и август 2021 года, изменены: медиана четырёх дат | [Лицензия Copernicus Sentinel](https://sentinels.copernicus.eu/documents/247904/690755/Sentinel_Data_Legal_Notice) |
| Манекен и анимации (`assets/models/mannequin`) | [Universal Animation Library (Standard)](https://quaternius.itch.io/universal-animation-library), Quaternius | CC0 1.0 |
| Музыка «Спарты» (`assets/audio/music`) | Сделана для этой игры скриптом `tools/audio/make_club_music.py`, чужих записей нет | |
| Звуки (`assets/audio`) | 52 записи [Freesound](https://freesound.org) из набора [FSD50K](https://zenodo.org/records/4060432), изменены: вырезаны куски, убран шум, выровнена громкость, сделаны петли. Полный список в [audio_sources.csv](assets/audio/audio_sources.csv), авторы с обязательной подписью ниже | CC0 1.0 и CC BY 3.0 |
| Крики прохожих (`assets/audio/yells`) | Фразы сочинены для этой игры и озвучены синтезатором [Piper](https://github.com/OHF-Voice/piper1-gpl): голоса dmitri, denis и ukrainian_tts из [piper-voices](https://huggingface.co/rhasspy/piper-voices), обучены на записях CC0. Вскрики из Freesound, они в audio_sources.csv | CC0 1.0 |
| Радио в машине (`assets/audio/radio`) | 15 песен из [Free Music Archive](https://freemusicarchive.org) и [Jamendo](https://www.jamendo.com), авторы ниже | CC BY 3.0 и CC BY 4.0 |
| Ещё четыре песни («Кавунова полька», «Вечір над Кальміусом», «Весілля на Куркчі», «Танец у клуба»), позывные станций и помехи | Написаны для этой игры: `tools/audio/make_radio_songs.py`. «Ансамбль «Скибка»» и «Оркестр сартанского двора» вымышлены. Инструменты из набора [FluidR3 GM](https://packages.debian.org/stable/fluid-soundfont-gm), Frank Wen | Набор инструментов: MIT |
| Мопеды и мотоциклы (`assets/models/mopeds`) | Сделаны для этой игры скриптами `tools/models/build_scooters.py` и `build_soviet_motos.py`, без логотипов и чужих моделей | |
| Шрифт Yeseva One в меню (`assets/fonts`) | [Yeseva One](https://fonts.google.com/specimen/Yeseva+One), Jovanny Lemonad | OFL 1.1, текст в `assets/fonts/yeseva_one_license.txt` |
| Плагин Terrain3D 1.1.0 | Cory Petkovsek, Roope Palmroos и соавторы | MIT, текст в `addons/terrain_3d/LICENSE.txt` |

Рельеф: produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. Организации, которые выпускают Copernicus DEM, не отвечают за использование этих данных.

Снимки: Contains modified Copernicus Sentinel data 2021.

Звуки по лицензии [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), все изменены:

- [startCarMoskwich412.wav](https://freesound.org/s/173062/), Zabuhailo
- [Car engine stopping](https://freesound.org/s/387675/), Jagadamba
- [Crunching, Wooden Fence, A.wav](https://freesound.org/s/352207/), [InspectorJ](https://www.jshaw.co.uk)
- [Chrysler LHS tire squeal 04 (04-25-2009).wav](https://freesound.org/s/71739/), audible-edge
- [reed-grass in wind 02.wav](https://freesound.org/s/323629/), klankbeeld
- [birds_early_morning_5.flac](https://freesound.org/s/194515/), Zabuhailo
- [Tortola Turca- Ariadna i Nerea.wav](https://freesound.org/s/342254/), Baldirideltasona
- [House Martin 4.wav](https://freesound.org/s/66018/), ERH
- [Birds.wav](https://freesound.org/s/122764/), Grigore
- [Skylark 02 130720_00.wav](https://freesound.org/s/204522/), klankbeeld
- [20170507_rooster.crowing.wav](https://freesound.org/s/392636/), dobroide
- [CPI Scooter Fast Start and acceleration.wav](https://freesound.org/s/97159/), loljames
- [Triumph start and idle.wav](https://freesound.org/s/107228/), lonemonk
- [Barking dog far away](https://freesound.org/s/433697/), dersuperanton
- [20110503_clucking.01.wav](https://freesound.org/s/120583/), dobroide
- [Rain_Pouring_03_LOOP.wav](https://freesound.org/s/18809/), Koops
- [Rain-Heavy-Loopable.wav](https://freesound.org/s/334149/), svampen
- [Thunder, Very Close, No Rain, B.wav](https://freesound.org/s/320049/), InspectorJ

Песни на радио, все сведены в моно, сжаты, выровнена громкость. Полный список в [radio_sources.csv](assets/audio/radio/radio_sources.csv):

- [Alive (Doing It Right)](https://freemusicarchive.org/music/Mise/Alive_Doing_It_Right/MISE_-_Alive_Doing_It_Right_-_Single_-_01_Alive_Doing_It_Right), Mise, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [This Is Love](https://freemusicarchive.org/music/Telepathic_Teddy_Bear/Reactions/Telepathic_Teddy_Bear_-_Reactions_-_08_This_Is_Love), Telepathic Teddy Bear, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [The Summer Is Gone](https://freemusicarchive.org/music/Mike_BFort/The_Single/The_Summer_Is_Gone), Mike B. Fort, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [I Need You](https://freemusicarchive.org/), Jey Row, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Disco High](https://freemusicarchive.org/music/UltraCat/Disco_High/ultracat_-_01_-_disco_high), UltraCat, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Reality Show](https://freemusicarchive.org/), Chervona, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [Ochi Chyornie](https://freemusicarchive.org/), Chervona, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [На обочине](https://www.jamendo.com/track/486868), ВОЛАНД, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Вечер](https://www.jamendo.com/track/728680), Александр Гусев, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Insomnia](https://www.jamendo.com/track/1722061), Дмитрий Криштовчук, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Folklore Allure](https://www.jamendo.com/track/1626493), Kara Square, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Balkan Waltz](https://www.jamendo.com/track/1355917), Toby Darling, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Ancient Greek Folk](https://www.jamendo.com/track/1465844), Ivan Tregub, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Выходи со мной гулять](https://www.jamendo.com/track/1616339), Sergey Andreev, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [Огромное солнце](https://www.jamendo.com/track/1565639), Денис Кадочников, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)

Страниц трёх песен (I Need You, Reality Show, Ochi Chyornie) в архиве найти не удалось, поэтому ссылка ведёт на главную. Автор и лицензия взяты из [набора данных FMA](https://huggingface.co/datasets/benjamin-paine/free-music-archive-full).

Эти подписи нужно показать и в самой игре, на экране «Авторы».
