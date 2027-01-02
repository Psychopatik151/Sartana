# Сборка главного героя

Обычно это не нужно: готовая модель лежит в `assets/models/hero`. Ручные правки в `hero.glb` команды ниже перезапишут.

Тело взято из базовой модели MakeHuman (CC0), скелет и 46 анимаций без изменений из `assets/models/mannequin/mannequin.glb`. Одежда, обувь, сумка, волосы и текстуры созданы этими скриптами. Фотографии как текстуры не используются.

1. Распакуйте в `raw_data/makehuman` и `raw_data/mpfb2` архивы репозиториев [makehuman](https://github.com/makehumancommunity/makehuman) и [mpfb2](https://github.com/makehumancommunity/mpfb2). Другие папки задаются переменными `MAKEHUMAN` и `MPFB`.
2. `pip install bpy numpy scipy pillow trimesh embreex`
3. Из корня проекта:

```
python tools/models/hero/garments.py     # складки ткани, 3-5 минут
python tools/models/hero/tex.py          # текстуры
python tools/models/hero/assemble.py tex # сетка и текстура кожи
python tools/models/hero/export.py hero/hero.glb
```

Результат появится в папке `hero`, скопируйте его в `assets/models/hero`. Потом добавьте пузо и мышцы, без этого шага фигура в игре не меняется:

```
python tools/models/hero/body_shapes.py assets/models/hero/hero.glb
```

Этот шаг можно повторять отдельно, ему нужен только архив makehuman. Промежуточные файлы `*.npz`, `*.npy`, `parts.pkl` можно удалить.

| Файл | Что в нём менять |
| --- | --- |
| `face.py` | форма лица |
| `hair.py` | причёска |
| `garments.py` | длина и свобода одежды |
| `parts.py`, `assemble.py` | обувь, сумка, капюшон, молния |
| `body_shapes.py` | насколько велики пузо (`BELLY`) и мышцы (`GAIN`) |
| `export.py` | цвета и блеск материалов, таблица `MAT` |
