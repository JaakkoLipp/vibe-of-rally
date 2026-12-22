# Vibe of Rally

First-person VR rally racing for the Valve Steam Frame. Sit in the car, grab the wheel, shift by hand, race five AI
drivers. Also runs on a flat screen with a keyboard.

- **Race** five opponents over four laps. You start last.
- **Cup:** four races across all tracks, 10-8-6-5-4-3 points, saved between races.
- **Time trial** against the ghost of your best lap, with bronze, silver and gold times.
- **Driving school:** wheel, clutch, H-pattern, handbrake turn and reverse, one step at a time. Start here.
- Three tracks (Kettle Loop, Skerry Coast, Ember Canyon) in summer and winter, and three cars (rear, front and all-wheel drive).

**[Download the latest Steam Frame build](https://github.com/JaakkoLipp/vibe-of-rally/releases/latest/download/vibe-of-rally-steam-frame.zip)**
or the [Linux PC build](https://github.com/JaakkoLipp/vibe-of-rally/releases/latest/download/vibe-of-rally-linux-pc.zip).
GitHub makes both from every change to `main`. With a downloaded build, unzip it and do only steps 3 and 5.

## Set up

1. Install [Godot 4.8](https://godotengine.org/download) and its export templates (Editor > Manage Export Templates).
2. Open this folder in Godot and press **F5**. Without a headset it starts on the flat screen.
3. On the Steam Frame, turn on Developer Mode and pair it with the
   [SteamOS Devkit Client](https://partner.steamgames.com/doc/steamhardware/steamframe/loadgames) on your PC.
4. In Godot, export the preset **Steam Frame (Linux ARM64)**, or run `tools/export_frame.sh`.
5. In the Devkit Client, choose Title Upload: folder `build/steam_frame` (or the unzipped download), start command `vibe_of_rally.arm64`,
   runtime Steam Linux Runtime 3.0 ARM64. Press Start.

## Controls

| | Steam Frame | Keyboard |
|---|---|---|
| Grab wheel, gear lever, handbrake | Grip (hold or toggle) | |
| Steer | Turn the wheel with your hands | A / D |
| Throttle, brake | Right trigger, left trigger | W, S |
| Clutch | Left stick down | Shift |
| Gears | Move the lever | E up, Q down |
| Quick handbrake | A | Space |
| Recentre the seat | View | |
| Pause | Menu | Esc |
| Back on the road | Pause menu | R |
| Automatic gears, automatic clutch | Options | Options, F1 for the clutch |
| Look around, chase camera | | Right mouse button, C |

Stalled? Hold the clutch down for half a second and the engine restarts.
A flat screen starts with automatic gears; the headset starts with the clutch and the lever. With automatic gears, hold the brake at a
standstill to reverse.
The sign on the dash shows the next corner: 1 is a hairpin, 6 is nearly flat out. The bar is the distance to it.
The gear lever is a five-speed H with reverse at the bottom right. The Fjell T4 has a sequential lever: pull back for up.

## Frame rate

The game asks SteamVR for 120 Hz (`build/steam_frame/vrpreferences.json`). Options has a 120/90 switch, a frame time
readout, and image modes. Start with 4x MSAA. The two foveated modes use eye tracking with FXAA instead, because MSAA and
foveation do not work together on the Frame in Godot 4.8
([godot#124165](https://github.com/godotengine/godot/issues/124165)).

## Tests

`tests/run.sh` runs everything headless, `tests/run.sh car` only files with "car" in the name.

| | |
|---|---|
| `src/sim` | Driving model: tires, engine, drivetrain, suspension |
| `src/controls` | Grab logic and haptics |
| `src/track`, `src/race`, `src/drivers` | Tracks, race control, cup, ghosts, records, AI |
| `src/art`, `shaders` | Everything you see, built in code from one palette |
| `data` | Cars, surfaces, drivers and tracks, one file each, and the rendered music |
| `tools` | Export, and the scripts that made the tracks and the music |

Interfaces: [docs/architecture.md](docs/architecture.md).
