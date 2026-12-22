# Vibe of Rally v1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A first-person VR rally racing game that runs natively on the Steam Frame and on a flat screen.

**Architecture:** `src/sim` is a self-contained car simulation driven only by `CarInput`; the player, the keyboard and
the AI all write to that object. `src/controls` holds the grab logic as plain objects that take hand positions, so
it tests without a headset. `src/track` turns one data file into ground, meshes, racing line and baked shadows.

**Tech stack:** Godot 4.8 stable, GDScript, Jolt, OpenXR, Mobile renderer.

**Spec:** `docs/superpowers/specs/2026-12-22-vibe-of-rally-v1-design.md`

## Global constraints
- Physics 120 Hz, 4 tire sub-steps, physics interpolation on. No VehicleBody3D.
- Car 1: rear drive, 1000 kg, 160 hp, 7 s. Car 2: front drive, 850 kg, 130 hp, 8 s. Car 3: all-wheel drive turbo, 1150 kg, 300 hp, 5 s.
- 5 opponents, 4 laps, 3 skill levels, same physics and inputs, no rubber-banding.
- Mobile renderer, 4x MSAA. No TAA, SSAO, motion blur or screen-space effects. Foliage is solid geometry.
- No external assets. Original names only.

## Review focus
1. Hand tracking lost or hand pulled far off the rim: the grab ends, the wheel does not jump. (Task 3)
2. Wheel turned past 180 degrees with both hands crossing: the angle never wraps by a full turn. (Task 3)
3. Car upside down or off the map: it is put back on the road. (Task 5)
4. Driving backwards over the line or cutting the course: no lap is counted. (Task 5)
5. Car parked on a slope with the brake on: it stays put. (Task 2)

## Tasks

### Task 1: Scaffold, test runner, tire and engine
**Files:** `project.godot`, `tests/run_tests.gd`, `src/sim/{tire_model,surface,engine_model,car_spec,car_input}.gd`, `tests/test_tire.gd`, `tests/test_engine.gd`
**Produces:** `TireModel.force(sx, sy, fz, surface, out)`, `Surface` resource, `EngineModel.torque(rpm, throttle, dt)`, `CarSpec` resource, `CarInput` with `throttle, brake, clutch, handbrake, steer_target, steer_held, gear_request, auto_clutch, quick_handbrake`
- [ ] Tests: peak grip sits at the peak slip; combined force never exceeds the friction limit; grip per newton falls with load; tarmac > gravel > snow and loose surfaces peak at a larger slip; curve peaks at 160 hp; turbo takes time to build.
- [ ] Implement, run, commit.

### Task 2: Car body
**Files:** `src/sim/car.gd`, `src/sim/wheel_state.gd`, `src/sim/ground.gd`, `data/cars/coupe.tres`, `tests/test_car_*.gd`, `tests/lib/test_driver.gd`
**Produces:** `Car` (RigidBody3D) with `spec, input, ground, wheels[4], rpm, gear, steer_angle, speed, engine_running, reset_to(xform)`; `Ground.sample(x, z, out: GroundHit)`
- [ ] Tests: 0-100 within 5% of 7 s; best braking 1.0 g within 10%, locked wheels stop longer; steady lateral 1.0 g within 10%; clutch dump at idle stalls, clutch down restarts; released wheel returns to centre at speed and countersteers in a slide; parked car moves under 2 cm in 5 s on flat ground and on a 10 degree slope.
- [ ] Implement, tune in the data file, run, commit.

### Task 3: Grab controls
**Files:** `src/controls/{grip_latch,wheel_grip,shift_gate,lever_grip,hand_state,cockpit_controls}.gd`, `tests/test_controls.gd`
**Produces:** `CockpitControls.update(left: HandState, right: HandState, dt)` writing to `CarInput`
- [ ] Tests: hold and toggle grip; one hand, two hands, hand-over-hand to full lock; no wrap past 180; break-away; all six gates; no diagonal jump between gates; grind without clutch, clean with clutch or matched revs; reverse blocked while rolling forward; sequential lever; handbrake analog; pedals live while shifting.
- [ ] Implement, run, commit.

### Task 4: XR rig, flat mode, menu
**Files:** `openxr_action_map.tres`, `tools/make_action_map.gd`, `src/xr/{xr_session,player_rig,glove}.gd`, `src/drivers/keyboard_driver.gd`, `src/ui/{menu,readout}.gd`, `src/settings.gd`, `src/main.{gd,tscn}`
- [ ] Tests: action map holds the Frame profile with every listed button; main scene runs 300 frames headless without errors.
- [ ] Implement, screenshot, commit, push (step 1).

### Task 5: Art, loop, timing, surfaces
**Files:** `src/art/*.gd`, `shaders/*.gdshader`, `src/track/*.gd`, `data/tracks/loop.tres`, `src/race/lap_timer.gd`, `tools/bake.gd`, `tests/test_track.gd`, `tests/test_lap_timer.gd`
- [ ] Tests: loop closes; no gap in height or direction; road width and grade limits; every surface present; lap only counts through all checkpoints forward; flipped or lost car is put back.
- [ ] Implement, screenshot both seasons, commit, push (steps 2 and 3).

### Task 6: AI race
**Files:** `src/track/racing_line.gd`, `src/drivers/ai_driver.gd`, `data/drivers/*.tres`, `src/race/race.gd`, `tests/test_ai.gd`, `tests/test_race.gd`
- [ ] Tests: AI laps both seasons without leaving the road for long; harder levels are faster; six cars finish 4 laps; AI only writes `CarInput`.
- [ ] Implement, run, commit, push (step 4).

### Task 7: Cars 2 and 3
**Files:** `data/cars/{hatch,turbo}.tres`, cockpit variants
- [ ] Tests: the Task 2 figures for 8 s and 5 s; turbo car uses the sequential lever; AI laps in each car.
- [ ] Implement, screenshot, commit, push (step 5).

### Task 8: Audio, polish, profiling, delivery
**Files:** `src/audio/*.gd`, `src/controls/haptics.gd`, `tests/bench_sim.gd`, `export_presets.cfg`, `build/steam_frame/vrpreferences.json`, `README.md`
- [ ] Measure the cost of six cars; move the tire solver to C++ only if it needs it.
- [ ] Export ARM64, check the binary and the pack, README in five steps, commit, push, draft PR (step 6).
