# Слои боевой арены

`World/Grid` — combat arena (группа `combat_arena`). Имена `World`, `Grid`, `Units` сохранены.

Порядок снизу вверх:

1. `GroundLayer` — `bg.jpg` и тайлы `hex_80x40`
2. `HexOverlay` — hover / path / range / unit outlines
3. `EntitiesYSort` (`y_sort_enabled`) — юниты, укрытия и их `DropShadow`
4. `FXLayer` — трассеры, wall burst, всплывающий урон, лейбл ОД пути, ники юнитов (маркер `HeadMarker`)

У `World` и `Grid` y-sort выключен, иначе слои сортировались бы по Y.

## Пивоты

- Юнит: origin в центре ступней. Спрайт висит вверх. `DropShadow` — ребёнок юнита в `(0, 0)` между стоп, `show_behind_parent`. Ник сидит на `HeadMarker` с фиксированным отступом и в бою рисуется на `FXLayer`.
- Укрытие: визуал и `DropShadow` на центре основания footprint. Тень — ребёнок пропа, `show_behind_parent`, тот же цвет/наклон что у юнита. Y-sort узла пропа остаётся по южному краю кластера, чтобы юнит перед укрытием рисовался позже вместе со своей тенью.

## Snap

Тайл диметрии `80×40`. Гайд расстановки в редакторе и рантайме: шаг `40×20` (`ZZGridView.SNAP_PX`). Формулы `grid_to_world` / `world_to_grid` не менялись.

## Ассеты

`client/assets/battle/`: `hex_80x40.png`, `dummy_unit_70x95.png`, `cover_low_80x50.png`, `cover_high_80x110.png`.

Юниты в матче рисуют `l1_base`. Dummy — запасной спрайт, если боевой текстуры нет.

`half` → low cover; `block` / `block_wall` / `full` / окно → high; `car` — high, масштаб по footprint.

Сервер не шлёт damaged-kind: `DropShadow` прячется вместе с пропом (Space или снятие клетки). Общая плотность тени: `ZZShadowSync.DROP_SHADOW_COLOR`.
