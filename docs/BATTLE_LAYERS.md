# Слои боевой арены

`World/Grid` — combat arena (группа `combat_arena`). Имена `World`, `Grid`, `Units` сохранены.

Порядок снизу вверх:

1. `GroundLayer` — `bg.jpg` и тайлы `hex_80x40`
2. `ShadowsLayer` — контактные овалы юнитов и тени укрытий (строго ниже HexOverlay)
3. `HexOverlay` — hover / path / range / unit outlines
4. `EntitiesYSort` (`y_sort_enabled`) — юниты и стоячие укрытия как прямые дети (узлы `Units` / `Props` сохранены)
5. `FXLayer` — трассеры, wall burst, всплывающий урон, лейбл ОД пути

У `World` и `Grid` y-sort выключен, иначе слои сортировались бы по Y.

## Пивоты

- Юнит: origin в центре ступней. Спрайт висит вверх. Тень читает `unit.global_position`, не Hip — bob/присед/выстрел овал не поднимают.
- Укрытие: визуал и тень на центре основания footprint. Y-sort узла пропа остаётся по южному краю кластера, чтобы юнит перед укрытием рисовался позже.

## Snap

Тайл диметрии `80×40`. Гайд расстановки в редакторе и рантайме: шаг `40×20` (`ZZGridView.SNAP_PX`). Формулы `grid_to_world` / `world_to_grid` не менялись.

## Ассеты

`client/assets/battle/`: `hex_80x40.png`, `shadow_oval_52x26.png`, `dummy_unit_70x95.png`, `cover_low_80x50.png`, `cover_high_80x110.png`.

Юниты в матче рисуют `l1_base`. Dummy — запасной спрайт, если боевой текстуры нет.

`half` → low cover; `block` / `block_wall` / `full` / окно → high; `car` — high, масштаб по footprint.

Сервер не шлёт damaged-kind: тень укрытия прячется вместе с пропом (Space или снятие клетки).
