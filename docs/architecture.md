# Architecture and interfaces

Read this before touching a module. Each module owns its files; talk to others only through what is listed here.
Forward is -Z, up is +Y, right is +X. Metres, seconds, radians, newtons unless a name says otherwise.

## Rules
- Godot 4.8, typed GDScript (`:=` or explicit types everywhere), tabs, one `class_name` per file.
- Short doc comments that say why. No external assets. Original names only.
- Mobile renderer, target 8.3 ms per frame on a Snapdragon 8 Gen 3. No per-frame allocations in hot paths,
  no node per particle/tree/stone, merge static meshes, share materials.
- Physics runs at 120 Hz in `_physics_process`; anything the player sees move that is not a physics body updates in
  `_process` and sets `physics_interpolation_mode = OFF`.
- Tests: `tests/run.sh <name part>`. Test files extend `TestCase` (`tests/lib/test_case.gd`), directly or through
  `tests/lib/figures.gd`.

## Simulation (`src/sim`)
`Car` (RigidBody3D, `src/sim/car.gd`), `CarSpec` (Resource: `Drive {REAR, FRONT, ALL}`, `Lever {H_PATTERN, SEQUENTIAL}`, gear ratios,
torque curve), `CarInput`, `Surface`, `WheelState`, `EngineModel`, `Ground`, `GroundHit`.
`car.ground: Ground` is what the wheels stand on. `car.reset_to(xform)` puts it down at rest; xform is on the ground.
Origin of a car: on the ground, middle of the wheelbase. `car.frozen` holds it on the grid.
Signals: `gear_changed(gear)`, `gear_ground`, `stalled`.

## Controls (`src/controls`)
`HandState` (RefCounted): `tracked`, `position`, `basis`, `grip`, in cockpit space (= car space).
`CockpitControls` (RefCounted): `setup(car, layout: CockpitLayout)`, `update(left, right, dt)` per rendered frame,
`set_toggle_grip(on)`, `release_all()`, `suspend()` (for a menu: the next update gives back what a hand still grips), `hold_point(hand) -> Vector3`, `reachable(at) -> int`. Fields: `holding[hand]`,
`wheel: WheelGrip` (`angle`), `gate: ShiftGate` (`knob`, `gear`), `handbrake`, `grinding`. Signals: `grabbed`, `released`,
`gear_clicked`, `gear_blocked`.
`CockpitLayout` (Resource): positions of wheel, lever and handbrake, and the maps between hand positions and their controls.
`Haptics` (RefCounted): `setup(car, hands: CockpitControls)`, `update(dt)`, then read `level(hand) -> Vector2(amplitude 0..1,
frequency Hz)`; one-shot `click(hand, strength)`. It never talks to OpenXR; the rig plays it.

## Track (`src/track`)
`TrackDef` (Resource, `data/tracks/<id>.tres`): `id`, `title`, `look` (`autumn`, `coast`, `canyon`), `blurb`,
`points: PackedVector3Array` (closed loop, y = height), `widths`, `banks` per point, `height_reach`,
`zones: Array[Dictionary]` of `{from, to, surface}` in 0..1 of the lap.
`Track` (RefCounted): `static build(def: TrackDef, snowy: bool) -> Track`. `snowy` is the season, stored as `winter`.
- `length: float`, `count: int`, `step: float` (about 2 m), sample i sits at `i * step`.
- per sample: `pos`, `dir` (unit, flat), `right` (unit, flat), `half_width`, `bank`, `curvature` (1/m), `surface`
  (index into `surfaces: Array[Surface]`), `curb_left`, `curb_right` (1 = curb here). `def: TrackDef`, `title`.
- `ground: TrackGround` (extends `Ground`): 512 m square centred on the origin, 1 m grid, `heights` (513 x 513, row = z),
  `height_at(x, z) -> float`, `near_sample(x, z) -> int`, `sample(x, z, hit)`.
- `locate(p: Vector3, hint := -1) -> Vector3`: x = s metres along the lap, y = metres right of the centre line, z = sample index.
- `point(s, d) -> Vector3` on the ground, `pose(s, d) -> Transform3D` facing along the track.
- `grid_pose(i) -> Transform3D`: start slot i, 0 = pole. The start line is at s = 0, slots are behind it, 2 per row.
Scenery of one track: `TrackScenery` (Node3D) builds `TrackMesh` (terrain and road), `Props`, `Scatter` and `ShadowBake`.
`TrackScenery.setup(track)`, `shade_at(p: Vector3) -> float` (0 = full sun, 1 = shadow), `set_lights(red_count, green)`.
`LapTimer` (RefCounted): `setup(track, lap_count)`, `start()`, `update(s, dt)`, `lap`, `lap_time`, `last`, `best`, `total`,
`finished`, `progress` (metres driven in the right direction since the start, for positions), signal `lap_done(number, time)`.
`RacingLine` (RefCounted): `static build(track, spec) -> RacingLine`, per track sample `offset`, `speed` (m/s, for full
grip use), `curvature`; `offset_at(s)`, `speed_at(s)`, `curvature_at(s)`, `lap_time`.

## Drivers and race (`src/drivers`, `src/race`)
`KeyboardDriver` (Node): `setup(car)`, `enabled`, `shift(delta)`, signal `auto_clutch_toggled(on)`.
`AiDriver` (RefCounted): `setup(car, track, line, profile: DriverProfile, skill: int, seed_value: int)`,
`update(dt, cars: Array[Car])`. Writes only `car.input`.
`DriverProfile` (Resource, `data/drivers/*.tres`): `name`, `style`, `blurb`, and the numbers that make one driver differ
from the next (`brake_late`, `corner_speed`, `line_use`, `line_bias`, `throttle_aggression`, `passing`, `defending`,
`mistake_rate`, `smoothness`).
`AutoShift` (RefCounted): `setup(car)`, `update(dt)`: picks `car.input.gear_request` and sets `car.input.auto_clutch`.
`Race` (Node): `setup(track, cars, drivers, laps, slots := [])`, `start_countdown()`, `rescue(i)`, `retire(i)`.
States `GRID, COUNTDOWN, RACING, FINISHED`. Fields: `state`, `order: Array[int]`, `timers: Array[LapTimer]`, `cars`,
`drivers`, `track`. Queries: `position_of(i) -> int` (1 = first), `gap_to_leader(i) -> float`, `results() -> Array[Dictionary]`.
Signals: `light(count)`, `go`, `car_finished(i)`, `cut(i)`, `splash(i)`, `over`.
`RaceFeed` (Node): `setup(race, player_index)`, `update(dt)`; signals `place_changed(now, before)`, `split(delta)`,
`final_lap`, `fastest_lap(who, time)`, `wrong_way(on)`. `best_splits` can be preset (time trial). `QUARTERS` = 4.
`PaceNotes` (RefCounted): `static build(track: Track) -> PaceNotes`, `notes: Array[Dictionary]` sorted by `s`, each
`{s, end, kind: Kind, side: int (+1 left, -1 right, 0), severity: int (1 = hairpin .. 6 = flat out), surface, text}`;
`enum Kind {TURN, CREST, SURFACE}`; `ahead(s, count := 2) -> Array[Dictionary]` (adds `distance`).
`PaceSign` (Node3D, `src/ui/pace_sign.gd`): `update(notes, speed)`: the next corner as a big arrow, the one after it small. It sits on the dash.
`Confetti` (Node3D): `burst(at: Vector3)`.

## Art (`src/art`, `shaders`)
`Palette` (static): named colour rows in one small texture. `colour(name, shade, winter, look)`, `uv(name, shade)`,
`texture(winter, look) -> ImageTexture`.
`MeshBuilder` (RefCounted): `paint(row, shade)` sets the colour for what follows, shapes such as `box`, `rod`, `ring`,
`loft`, `text`; `commit() -> ArrayMesh`.
`Materials` (static): shared shader materials (`world()`, `ground()`, `cockpit()`, `car_shadow()`, `sky()`, `water()`),
and `apply_look(look, winter)`. `apply_season(winter)` is the shorthand for the autumn look.
`CarBody` (Node3D): `setup(car, livery: int, is_player: bool)`, body and wheels; `wheel_transform(i, blend)`.
`Cockpit` (Node3D): `static layout_for(spec) -> CockpitLayout`, `setup(car, controls, livery)`, `set_board(lines)`,
`needle_angle(name)`, `lamp_on(name)`. Parts are made in `CockpitParts` (RefCounted).
`PadScenery` (Node3D, `src/track/pad_scenery.gd`): `static start_pose() -> Transform3D`, `setup(winter)`, `shade_at(p)`, `set_lights(red, green)`.
`WheelSpray` (Node3D): `setup(car)`, dust and snow. `TireMarks` (Node3D): `setup(cars, winter)`, `clear()`.
`GhostCar` (Node3D): `setup(spec: CarSpec)`, `play(lap: GhostLap)`, `stop()`, `move_to(t)` per rendered frame.
`SchoolGuide` (MeshInstance3D): the driving school's guide marks for the wheel, brake and lever, drawn in the cockpit.

## Audio (`src/audio`)
`CarAudio` (Node3D): `setup(car, controls or null, player: bool)`, `active_voices()`.
`Synth` (static): every sound is generated in code. `sound(name) -> AudioStreamWAV`, cached.
`Music` (Node): `play(name)` (`menu` and `podium`, from `data/audio`), `stop(fade)`, `volume`, `current()`.
`Ambience` (Node3D): `setup(track: Track or null, winter)`, `cheer(strength)`.
`UiSounds` (Node): `beep(high)`, `tick()`, `confirm()`.

## XR, controls for the player, and settings (`src/xr`, `src/player.gd`, `src/ui`, `src/settings.gd`)
`XrSession` (Node): `static var pretend` (tests play the VR paths without a headset), `start() -> bool`, `set_refresh(hz)`, `set_image_mode(mode)`, `enum ImageMode {MSAA_4X, MSAA_2X,
FOVEATED_LOW, FOVEATED_HIGH}`; signals `recenter_needed`, `focus_changed(on)`.
`PlayerRig` (XROrigin3D): child of the car. `left`, `right: HandState`, `throttle`, `brake`, `clutch`, `stick(hand)`,
`recenter(eye: Vector3)` (remembers that seat), `sit(eye)` (seats a new rig as last chosen), `play_haptics(levels)`; signals `button_down(button)`, `button_up(button)`.
`Player` (Node): `setup(car, in_vr)` builds the cockpit, controls, rig and keyboard; `driving` pauses the inputs;
`apply_settings()`, `recenter()`. Signals `menu_pressed`, `confirm_pressed`, `back_pressed`.
`FlatView` (Node): `setup(car, seat_camera)`, mouse look and the chase camera; signal `chase_changed(on)`.
`GameMenu` (Node3D): `open(kind)`, `close()`, `activate()`, `back()`, `navigate(dir)`; a `Callable` `info` gives the line above
the help text; signal `chosen(action, value)`. Its pages are listed in `Page`.
`MessagePanel` (Node3D): `show_text(title, body, seconds, colour)`, `show_table(title, rows, foot)`, `hide_text()`.
`Readout` (Node3D): `add_frame(ms)`, `frame_stats()`.
`Settings` (RefCounted, static): `enum Mode {RACE, TIME_TRIAL, TEST_PAD, CUP, SCHOOL}`, the options as static vars,
`get_value(key)`, `set_value(key, value)`, `load_file()`, `save_file()`, `car_ids()`, `track_ids()`, `reset()`.

## The game (`src/game_world.gd`, `src/main.gd`, `src/school.gd`, `src/race/cup.gd`, `src/race/records.gd`)

### GameWorld
`GameWorld` (Node3D) builds what one event needs and keeps the scenery while the place stays the same.
`configure(cup: Cup)` reads the menu, or the current race of a cup, into `mode`, `track_id`, `winter`, `level`, `car_id`.
`build(vr)` makes everything; `is_stale()` says the built world no longer matches the request, or its race has been run;
`wear_out()` asks for a rebuild on the next start; `clear()` frees it.
A track event has `track`, `race` (`Race`, with `LAPS` = 4 and `FIELD` = 6 cars: the player plus five AI), `feed`, `notes`,
`sign` (on the dash) and `confetti`. Time trial adds `recorder` and `ghost`. The test pad and the driving school have a
`PadScenery` and no race; the school adds a `School` node when it starts.
`ghost_path()`, `load_ghost()`, `keep_ghost(lap)` and `show_ghost(lap)` handle the saved lap. It is written on a worker thread;
`finish_saving()` waits for it. `ghost_time` is the time to beat, also while the ghost is switched off.
`quarter_times(lap)` turns a saved lap into the splits the feed compares against.
`show_outside(on)` swaps to the outside car on a flat screen.

### Flow in main.gd
`Screen` is `MENU`, `DRIVE`, `RESULTS` or `STANDINGS`. `_ready` loads settings and any saved cup, builds the world,
then opens the main menu. Race, cup, time trial and test pad are the same menu pages; each sets `Settings.mode` and then
`start`.

| From | Action | Leads to |
|---|---|---|
| Main menu | Race, Cup, Time trial, Test pad | Their page, then Start: `DRIVE` |
| Main menu | Driving school | `DRIVE` on the school. `school_done` is saved when it ends, and the menu then no longer starts on this row |
| Main menu | Options | Options page; Back returns |
| Cup page | New cup | Creates and saves a `Cup`, then `DRIVE` |
| Cup page | Continue cup (if one is saved) | `DRIVE` on the next race |
| `DRIVE` | Menu, Esc, P, or the headset comes off | Pause page over the car |
| Pause page | Resume | `DRIVE` |
| Pause page, or R while driving | Back on the road | Race `rescue(0)`, or the start pose on the pad |
| Pause page | Restart | `DRIVE` from the grid |
| Pause page | Main menu | Main menu (a school in progress sets `school_done`) |
| Race ends | Race `over` | `RESULTS` with the table, then A or Enter: `STANDINGS` in a cup, the Race page after a single race. The last race of a cup awards the trophy here |
| School ends | `finished` | `RESULTS` ("Well done"), then the main menu |
| `STANDINGS` | Enter or A | Next race of the cup, or, when the cup is over, the saved cup is cleared and the main menu opens |
| `STANDINGS` | Menu or Esc | Main menu; the cup stays saved |

Messages on the road have a rank (`_say`): a lesser one never replaces a more important one, and nothing replaces WRONG WAY.
Enter and A are ignored for the first 1.5 s of a screen, so a button held through the finish does not skip the results.

### Looks
Each track has a `look` in its `TrackDef`: `autumn` (Kettle Loop, and the test pad), `coast` (Skerry Coast) and `canyon`
(Ember Canyon). A look is a set of values; the season (`winter`) picks one of two sets inside it, so there is no separate
look per season.
`Materials`: `SUNS[look]` is the sun direction and `LIGHT[look][season]` the sky, ground and fog colours. `apply_look` sets
them as shader globals.
`Palette`: `ROWS` is the autumn palette; `LOOKS` overrides the rows that differ for `coast` and `canyon`. One texture per
look and season is built on first use.
In summer `Track.build` takes each road sample's surface from `zones` (gravel where no zone covers it); in winter every
sample is snow.

### Saved files (`user://`)
| File | Format | Written by | Notes |
|---|---|---|---|
| `settings.cfg` | ConfigFile, section `settings` | `Settings.save_file()` | Keys in `Settings.KEYS`. Written when the menu closes and on quit. |
| `records.cfg` | JSON (despite the extension) | `Records` | Best lap per track, season and car; best finish per track, season and level; trophies; best medal per track; hardest cup level won. |
| `cup.cfg` | JSON | `Cup.save()` | The cup in progress: car, skill, and the finishing order of each race. Deleted when its standings are closed. |
| `ghosts/<track>_<summer or winter>_<car>.ghost` | Binary, with a magic number, version and digest | `GameWorld.keep_ghost` | The best time-trial lap. `GhostLap.load_from` returns null for a damaged or old file. |

`Unlocks` (`src/race/unlocks.gd`) says which cars are open. It works that out from `Records` and saves nothing itself.
A car with no rule in `Unlocks.HOW` is open. `GameMenu` marks locked cars and will not start one, and `main.gd` names
a car when a lap or a finish opens it. A new car needs a file in `data/cars`, a style and measures in
`CarShapes.design` (its parts in `car_shapes_extra.gd`) and, to differ from the seat, an entry in `CockpitParts.TRIMS`.

Every JSON and ghost write goes to a `.tmp` file first and is then renamed (`Records.write_atomic`).
`Settings.path`, `Records.path`, `Cup.path` and `GameWorld.ghost_dir` are static, so tests point them elsewhere.
