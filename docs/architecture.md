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
- Tests: `tests/run.sh <name part>`; test files extend `TestCase` (`tests/lib/test_case.gd`).

## Simulation (`src/sim`) - done
`Car` (RigidBody3D, see `car.gd`), `CarSpec`, `CarInput`, `Surface`, `WheelState`, `EngineModel`, `Ground`, `GroundHit`.
`car.ground: Ground` is what the wheels stand on. `car.reset_to(xform)` puts it down at rest; xform is on the ground.
Origin of a car: on the ground, middle of the wheelbase. `car.frozen` holds it on the grid.

## Controls (`src/controls`)
`HandState {tracked, position, basis, grip}` in cockpit space (= car space).
`CockpitControls.setup(car, layout)`, `.update(left, right, dt)` per rendered frame, `.holding[hand]`, `.hold_point(hand)`,
`.wheel.angle`, `.gate.knob`, `.gate.gear`, `.handbrake`, `.grinding: bool`, `.set_toggle_grip(on)`, `.release_all()`.
`CockpitLayout`: positions of wheel, lever and handbrake.
`Haptics` (RefCounted): `setup(car, controls)`, `update(dt)`, then read `level(hand) -> Vector2(amplitude 0..1, frequency Hz)`;
one-shot `click(hand, strength)`. It never talks to OpenXR; the rig plays it.

## Track (`src/track`)
`TrackDef` (Resource, `data/tracks/loop.tres`): `points: PackedVector3Array` (closed loop, y = height), `widths`,
`banks` per point, `zones: Array` of `{from, to, surface}` in 0..1 of the lap, `title`.
`Track` (RefCounted): `static build(def: TrackDef, winter: bool) -> Track`
- `length: float`, `count: int`, `step: float` (about 2 m), sample i sits at `i * step`.
- per sample: `pos: PackedVector3Array`, `dir: PackedVector3Array` (unit, flat), `right: PackedVector3Array` (unit, flat),
  `half_width: PackedFloat32Array`, `curvature: PackedFloat32Array` (1/m, left positive), `surface: PackedByteArray`
  (index into `surfaces: Array[Surface]`), `curb_left`, `curb_right: PackedByteArray` (1 = curb here).
- `ground: TrackGround` (extends `Ground`), covering `TrackGround.SIZE` 512 m square centred on the origin, 1 m grid:
  `heights: PackedFloat32Array` (513 x 513, row = z), `height_at(x, z) -> float`, `sample(x, z, hit)`.
- `locate(p: Vector3, hint := -1) -> Vector3`: x = s metres along the lap, y = metres right of the centre line, z = sample index.
- `point(s, d) -> Vector3` on the ground, `pose(s, d) -> Transform3D` facing along the track.
- `grid_pose(i) -> Transform3D`: start slot i, 0 = pole. The start line is at s = 0, slots are behind it, 2 per row, staggered.
- `winter: bool`.
`LapTimer` (RefCounted): `setup(track, laps)`, `start()`, `update(s, dt)`, `lap`, `lap_time`, `last`, `best`, `total`, `finished`,
`progress` (metres driven in the right direction since the start, for positions), signal `lap_done(number, time)`.
`RacingLine` (RefCounted): `static build(track, spec) -> RacingLine`, per track sample `offset` (metres right of centre),
`speed` (m/s, for full grip use), `curvature`; `offset_at(s)`, `speed_at(s)`, `curvature_at(s)`.

## Drivers and race (`src/drivers`, `src/race`)
`KeyboardDriver` (Node), `AiDriver` (RefCounted): `setup(car, track, line, profile: DriverProfile, level: int, seed: int)`,
`update(dt, cars: Array[Car])`, writes only `car.input`.
`DriverProfile` (Resource, `data/drivers/*.tres`): `name`, `style`, style numbers.
`Race` (Node): `setup(track, cars, drivers, laps)`, states `GRID, COUNTDOWN, RACING, FINISHED`, `order: Array[int]`,
`position_of(i) -> int` (1 = first), `timers: Array[LapTimer]`, signals `light(count: int)`, `go`, `car_finished(i)`, `over`.

## Art (`src/art`, `shaders`)
`Palette`: named rows of one small texture. `MeshBuilder`: solid shapes with palette colours into one `ArrayMesh`.
`Materials`: shared shader materials. See the comments in those files.
`CarBody` (Node3D): `setup(car, livery: int, is_player: bool)`, body and wheels.
`Cockpit` (Node3D): `static layout_for(spec) -> CockpitLayout`, `setup(car, controls, livery)`, `set_board(lines: PackedStringArray)`.
`TrackScenery` (Node3D): `setup(track)`, `shade_at(p: Vector3) -> float` (0 = full sun, 1 = shadow).
`WheelSpray` (Node3D): `setup(car)`, dust and snow.

## Audio (`src/audio`)
`CarAudio` (Node3D): `setup(car, controls or null, is_player)`. `Synth`: static sound generation. `UiSounds`.

## XR and shell (`src/xr`, `src/ui`, `src/main.gd`)
`XrSession` (Node): `start() -> bool`, `set_refresh(hz)`, `set_image_mode(mode)`, signals `recenter_needed`, `focus_changed(on)`.
`PlayerRig` (XROrigin3D): child of the car. `left`, `right: HandState`, `recenter(eye: Vector3)`, trigger and stick values, button signals.
`Settings` (static): persistent options. `GameMenu` (Node3D), `Readout` (Node3D): in-world panels made of `Label3D`.
