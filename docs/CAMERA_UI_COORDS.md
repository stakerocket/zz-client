# Координаты: 2D UI vs 2D карта

## Dimetric Fallout 1/2

Бой: `Camera2D` (ортогональ 2D). Классика Fallout — 2:1: ширина гекса = 2× высоты.
Сетка: `ZZGridView.grid_to_world` жмёт Y на `1/√3`. Юниты стоят вертикально, пол — диметрия.
Риг: [`scripts/battle/battle_camera_rig.gd`](../scripts/battle/battle_camera_rig.gd) — фокус, pixel snap, zoom_default 1.15 / zoom_overview 0.7.
Pitch 30° / yaw 45° — 3D-эквивалент той же 2:1 проекции; карту не крутим в ромб, поле остаётся прямоугольным как в Fallout.

## Две системы координат

Чат/панели — **2D Control** (`CanvasLayer`). Карта — **2D мир** (`Camera2D`).

Stretch: `canvas_items` + design **1280×720** (`aspect=ignore`).

| Источник | Пространство |
| --- | --- |
| `Control.get_global_rect()` | canvas UI |
| `Viewport.get_canvas_transform()` | viewport камеры |

Сравнивать напрямую нельзя — отступ «мимо» HUD и дыра над картой.

## Рабочий подход

Файл: [`scripts/main.gd`](../scripts/main.gd).

1. **Верх CharDock** — из `get_global_rect()` у `char_dock` (и окно, и fullscreen).
2. **CharDock** на `CanvasLayer` уже в viewport; мир → viewport через `get_canvas_transform() * world` (учитывает `Camera2D`).
3. **Сдвиг камеры** — RMB-драг с порогом 6 px, `clamp_camera_to_ground()` по `GroundLayer` (`half_view = viewport_size * 0.5 / zoom`, `edge_padding` по умолчанию 0). Верхний запас `@export padding_top` (110 экранных px, в мир `/ zoom`) даёт место макушке и индикаторам северного ряда. Если карта уже экрана по оси — центр по этой оси. Кламп и `limit_top` после драга, смены зума и resize.
4. **Зум** — два режима: старт боя `ZOOM_DEFAULT = 1.15`, обзор `ZOOM_OVERVIEW = 0.7`. Колёсико вниз / Tab → обзор, вверх → бой. Зум к курсору, короткий Tween.
5. **Земля** — Sprite2D `bg.jpg` по `ground_plane_size()`. Чёрная `TopVoidMask` на `GroundLayer` закрывает void за `ground_rect`, выше фона вьюпорта и ниже юнитов/HUD. Макушки, ники и клики верхнего ряда не перекрываются.
6. Маска и камера живут только пока `world.visible` в бою.

## Запрещено

```gdscript
# ПЛОХО — разные пространства
gap = char_dock.get_global_rect().position.y - world_to_screen(map_south).y
```

```gdscript
# ХОРОШО
var dock_y = _ui_to_viewport(Vector2(0, char_dock.get_global_rect().position.y)).y
var south_s = get_viewport().get_canvas_transform() * Vector2(map_cx, map_south)
# сравнивать south_s.y с dock_y только в одной системе координат
```

Не решать дыру автоподгоном зума и не раздувать dirt bed под весь экран.
Лобби/логин не включают `Camera2D`.
