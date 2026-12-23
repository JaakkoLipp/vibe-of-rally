# Vibe of Rally

First-person VR rally racing for the Valve Steam Frame. Sit in the car, grab the wheel, shift by hand, and race five
AI drivers. It also runs on a flat screen with a keyboard.

- **Race:** five opponents over four laps. You start last. Skill is Easy, Medium or Hard.
- **Cup:** four races: Kettle Loop, Skerry Coast, Ember Canyon, then Kettle Loop in winter. Points for the top six:
  10-8-6-5-4-3. The cup is saved after each race.
- **Time trial:** against the ghost of your best lap, for each track, season and car. Bronze, silver and gold medals.
- **Driving school:** wheel, clutch, H-pattern, handbrake turn and reverse, one step at a time. Start here.
- **Test pad:** open tarmac (or snow in winter) with cones to play on.
- **Tracks:** Kettle Loop, Skerry Coast and Ember Canyon, each in summer and winter.
- **Cars:** Tarn 160 (rear-wheel drive), Pika 130 (front-wheel drive) and Fjell T4 (all-wheel drive, sequential gear lever),
  plus four to unlock. All five opponents drive the car you pick.

| Unlockable car | What it is | How to unlock it |
|---|---|---|
| Lanza Cuneo | Rear drive wedge, engine behind you | Finish any race in the top three |
| Lionne 502 | Small all-wheel drive turbo | Set a bronze lap or better on all three tracks |
| Pleiad B22 | Planted, forgiving all-wheel drive | Finish a cup in the top three |
| Vierwerk S5 | 400 hp, wings, sequential lever | Win the cup on Medium or Hard |

**[Download the latest Steam Frame build](https://github.com/JaakkoLipp/vibe-of-rally/releases/latest/download/vibe-of-rally-steam-frame.zip)**
or the [Linux PC build](https://github.com/JaakkoLipp/vibe-of-rally/releases/latest/download/vibe-of-rally-linux-pc.zip).
Every push to `main` replaces the `latest` release. With a downloaded build, unzip it and do only steps 3 and 5.

## Set up

1. Install [Godot 4.8](https://godotengine.org/download) and its export templates (Editor > Manage Export Templates).
2. Open this folder in Godot and press **F5**. Without a headset it starts on the flat screen.
3. On the Steam Frame, turn on Developer Mode and pair it with the
   [SteamOS Devkit Client](https://partner.steamgames.com/doc/steamhardware/steamframe/loadgames) on your PC.
4. In Godot, export the preset **Steam Frame (Linux ARM64)**, or run `tools/export_frame.sh`.
5. In the Devkit Client, choose Title Upload: folder `build/steam_frame` (or the unzipped `vibe-of-rally-steam-frame`
   folder), start command `vibe_of_rally.arm64`, runtime Steam Linux Runtime 3.0 ARM64. Press Start.

## Controls

| | Steam Frame | Keyboard |
|---|---|---|
| Grab wheel, gear lever, handbrake | Grip (hold or toggle) | |
| Steer | Turn the wheel with your hands | A / D |
| Throttle, brake | Right trigger, left trigger | W, S |
| Clutch | Left stick down | Shift |
| Gears | Move the lever | E up, Q down |
| Quick handbrake, without grabbing the lever | A | Space |
| Recentre the seat | View | |
| Pause | Menu | Esc |
| Back on the road | Pause menu | R |
| Automatic gears and clutch | Options page | Options page; F1 toggles the automatic clutch |
| Look around, chase camera | | Right mouse button, C |

- A stall restarts by itself with the automatic clutch or in neutral. Otherwise hold the clutch down for half a second.
- The first start on a flat screen uses automatic gears. Later starts keep the Options setting.
- The clutch starts automatic on a flat screen. Press F1 to work it yourself with Shift.
- With automatic gears, hold the brake at a standstill to reverse.
- The sign on the dash shows the next corner: 1 is a hairpin, 6 is nearly flat out. The bar is the distance to it.
- The Fjell T4 and Vierwerk S5 have a sequential lever: pull back for up, push forward for down. The other cars have a
  five-speed H with reverse at the bottom right.

## Frame rate

The game asks SteamVR for 120 Hz (`build/steam_frame/vrpreferences.json`). Options has a 120/90 switch, a frame time
readout, and image modes. Start with 4x MSAA. The two foveated modes use eye tracking with FXAA instead, because MSAA and
foveation do not work together on the Frame in Godot 4.8
([godot#124165](https://github.com/godotengine/godot/issues/124165)).

## Tests

`tests/run.sh` runs everything headless. `tests/run.sh car` runs only the files with "car" in the name. Set `GODOT` to
the editor binary if `godot` is not on the PATH.

| | |
|---|---|
| `src/sim` | Driving model: tires, engine, drivetrain, suspension |
| `src/controls` | Grab logic and haptics |
| `src/track`, `src/race`, `src/drivers` | Tracks, race control, cup, ghosts, records, AI |
| `src/art`, `shaders` | Everything you see, built in code from one palette |
| `data` | Cars, surfaces, drivers and tracks, one file each, and the rendered music and ambience |
| `tools` | `export_frame.sh` makes the Steam Frame build. `make_tracks.py` and `render_music.py` wrote the tracks and the music. |

Interfaces: [docs/architecture.md](docs/architecture.md).
