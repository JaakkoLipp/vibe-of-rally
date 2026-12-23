# Unlockable cars: implementation plan

**Goal:** four unlockable parody cars with their own looks and handling.
**Spec:** `docs/superpowers/specs/2026-12-23-unlockable-cars-design.md`
**Tech:** Godot 4.8, GDScript. Tests: `tests/run.sh [name]`.

## Constraints

- Near body 2000 to 3500 triangles, far body 400 to 700, player body at most 3500, wheel under 350. One draw call each.
- From the eye the road shows from 6 m on, and nothing of the player's body shows inside the cabin.
- A bad records file never stops the game.

## Review focus

1. A saved or cup car that is locked (records deleted): the game falls back to the Tarn 160, never crashes.
2. Browsing to a locked car and backing out: no mode starts with it.
3. A lap that unlocks a car in the middle of a race: the message is not lost.
4. The AI in the new cars, winter included: it finishes, it does not spin for ever.
5. A records file with odd values for the new keys: nothing unlocks, nothing breaks.

## Tasks

1. **Unlocks** (`src/race/unlocks.gd`, `records.gd`, `tests/test_unlocks.gd`): `Unlocks.is_open(car) -> bool`,
   `Unlocks.how(car) -> String`, `Unlocks.open_cars() -> Array[StringName]`; `Records.submit_medal(track, medal) -> bool`,
   `Records.medal(track) -> Medal`, `Records.submit_cup_win(level)`, `Records.cup_won() -> int`, `Records.podiums() -> bool`.
2. **Flow and menu** (`main.gd`, `game_menu.gd`, `settings.gd`, `test_game_flow.gd`): locked cars marked, start refused,
   news on unlock, medal from an old best lap awarded when its track is built.
3. **Driving data** (`data/cars/{wedge,lionne,pleiad,vierwerk}.tres`, tests): every car file loads, its torque and gears
   make sense, and the AI laps every track with it.
4. **Exteriors** (`car_shapes.gd`, `car_shapes_new.gd`, `test_car_art.gd` over every car file): budgets, sight line, liveries.
5. **Cockpit trim** (`cockpit_parts.gd`, `test_cockpit.gd` over every car file): colours and badge per car, hands reach.
6. **Look and finish:** screenshots of each car outside and from the seat, README, `docs/architecture.md`, full test run.
