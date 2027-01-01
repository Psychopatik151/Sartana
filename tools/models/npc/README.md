# Сборка прохожих

Обычно это не нужно: готовые модели лежат в `assets/models/npc`. Команды ниже их перезапишут.

Тело взято из базовой модели MakeHuman (CC0), скелет и анимации из `assets/models/mannequin/mannequin.glb` (CC0). Одежда, стрижки, бороды, кепки, платок и рисунок тканей созданы этими скриптами. Люди вымышленные, фотографии не используются, марок на одежде нет.

1. Подготовьте `raw_data/makehuman` и `raw_data/mpfb2`, как описано в [сборке героя](../hero/README.md).
2. `pip install bpy numpy scipy pillow trimesh embreex`
3. Из корня проекта:

```
python tools/models/npc/build_npc.py            # все модели, или имена: build_npc.py black polo
python tools/models/npc/build_anims.py anims.json
godot --headless --import
godot --headless --path . -s res://tools/models/npc/build_anims.gd -- anims.json
```

`anims.json` временный, его можно удалить.

| Файл | Что в нём менять |
| --- | --- |
| `people.py` | кто во что одет, цвета, полосы, лица, телосложение |
| `build_npc.py` | выкройки одежды, причёски, текстуры |
| `build_anims.py` | позы: подметает, смотрит в телефон, курит, падает, встаёт |
