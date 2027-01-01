# Сартана

3D-игра с открытым миром на Godot. Место действия: посёлок Сартана летом 2021 года, масштаб 1:1.

Сейчас в проекте есть рельеф 4096 × 4096 м, улица Генерала Куркчі у школы №8 и герой, за которого можно бегать. За пределами этого квартала дома и дороги пока нарисованы на земле.

## Как запустить

1. Скачайте Godot 4.8: в Steam или с [сайта](https://godotengine.org/download/archive/4.8-stable/), обычную версию, не .NET. Версия у всех должна быть одинаковой.
2. Скачайте репозиторий через GitHub Desktop: **File → Clone repository**.
3. В Godot нажмите **Импорт** и выберите файл `project.godot`.
4. Дождитесь конца импорта и нажмите **F5**.

Плагин Terrain3D 1.1.0 уже лежит в проекте и включён, ставить его отдельно не нужно.

| Клавиша | Персонаж | Полёт над картой |
| --- | --- | --- |
| WASD | бег | движение |
| Shift | спринт | быстрее |
| Ctrl | шагом | |
| Пробел | прыжок | |
| Q / E | | ниже / выше |
| Колесо мыши | камера ближе / дальше | |
| F2 | перейти в полёт | вернуться к персонажу |
| Esc | отпустить мышь, щелчок возвращает её | то же |

Слева вверху видны координаты X и Z. Север это минус Z.

Внешность героя: `scenes/hero.tscn`, модель и текстуры в `assets/models/hero`. Как изменить причёску, одежду или цвета, описано в [tools/models/hero/README.md](tools/models/hero/README.md).

## Что где лежит

| Папка | Содержимое |
| --- | --- |
| `world/main.tscn` | главная сцена |
| `world/terrain/` | рельеф, 64 куска по 512 × 512 м |
| `world/street_kurkchi.tscn` | улица у школы: дома, заборы, деревья, столбы |
| `world/entrance_sign.tscn` | въездной знак «Сартана 1780» с деревьями |
| `scenes/player.tscn` | персонаж |
| `assets/models/` | модели `.glb` |
| `assets/materials/` | общие материалы, цвет можно менять в редакторе |
| `scripts/` | скрипты игры |
| `tools/` | сборка рельефа, моделей и улицы |
| `addons/terrain_3d/` | плагин, руками не менять |

## Известные ограничения рельефа

- Исходные данные имеют шаг 30 м. В высоту входят крыши и деревья, поэтому местами есть ложные бугры.
- Русло Кальмиуса и балки ещё не врезаны. Вода пока только нарисована на земле.
- Ширина дорог условная.

## Как собрать рельеф заново

Обычно это не нужно. Команда перезаписывает `world/terrain`, и ручные правки рельефа пропадут.

1. Положите в папку `raw_data` файл `dem.tif` ([Copernicus DEM, лист N47 E037](https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N47_00_E037_00_DEM/Copernicus_DSM_COG_10_N47_00_E037_00_DEM.tif)).
2. Скачайте слои Overture Maps. Повторите команду для `land`, `water`, `segment` и `building`:
   `overturemaps download --bbox=37.62,47.13,37.76,47.23 -f geoparquet --type=land_use -o raw_data/land_use.parquet`
3. Выполните `python tools/build_maps.py`.
4. Выполните `godot --headless --script res://tools/import_terrain.gd`.

## Улица у школы: что настоящее, а что условное

- По данным OpenStreetMap: дороги, контуры и места зданий, школьный двор, остановки, три этажа школы.
- Условно, без проверки по фото: фасады, цвета, крыши, заборы, деревья, столбы, место музея, вывеска «Продукти».

Дома и предметы можно двигать прямо в `world/street_kurkchi.tscn`. Команды ниже пересоздают эту сцену, и ручные правки в ней пропадут.

```
pip install numpy pillow scipy shapely bpy
python tools/models/make_materials.py
python tools/build_street.py                 # нужны raw_data/height.r16 и raw_data/color.png
python tools/models/build_houses.py tools/models/street_buildings.json
python tools/models/build_school.py
python tools/models/build_props.py
godot --headless --import
godot --script res://tools/build_street.gd
```

## Въездной знак

Стоит на западном въезде, X −1951, Z 664, на обочине улицы Челюскінців. Это предположение: заправка в данных OpenStreetMap не подписана, но здесь у границы посёлка есть площадка с петлёй заезда. Чтобы передвинуть знак, переместите узел `EntranceSign` в `world/main.tscn`.

Форма и цвета сделаны по фото, высота 7 м и оборотная сторона условные. Пересобрать модель: `python tools/models/build_entrance_sign.py`.

Источники данных и лицензии: [CREDITS.md](CREDITS.md).
