# Координаты: 2D UI vs 3D карта

## Две системы координат

Чат/панели — **2D Control** (`CanvasLayer`). Карта — **3D** (`Camera3D`).

Stretch: `canvas_items` + design **1280×720** (`aspect=ignore`).

| Источник | Пространство |
| --- | --- |
| `Control.get_global_rect()` | canvas UI |
| `Camera3D.unproject` / `project_ray_*` | viewport камеры |

Сравнивать напрямую нельзя.

## Сдвиг камеры

Файл: [`scripts/main.gd`](../scripts/main.gd).

1. Камера смотрит в `_focus` на земле. Сдвиг к чату или CharDock не делается.
2. RMB-драг с порогом 6 px, СКМ и WASD. После драга, resize и старта боя `_clamp_focus()`.
3. Упор по `DirtBed`: край земли не уходит за край экрана (`edge_padding` = 0). Верх может подняться на `padding_top` (110 экранных px), чтобы макушки северного ряда оставались в кадре. Если земля уже вида по оси — эта ось держится по центру.
4. Зум фиксирован (`ORTHO_SIZE_FIXED`). Дыру не закрывать подгонкой зума.

Лобби/логин не включают боевую камеру.

## Запрещено

```gdscript
# ПЛОХО — разные пространства
gap = chat.get_global_rect().position.y - camera.unproject_position(world).y
```

Не решать дыру автоподгоном зума и не раздувать dirt bed под весь экран.
