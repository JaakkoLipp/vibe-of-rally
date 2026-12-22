class_name EngineMix
## How loud and how fast each engine loop plays. Shared by CarAudio and the offline renderer.

## Crossfade from band i to band i + 1 happens between these rpm. Chosen so that no loop
## is stretched much more than 45 %.
const FADES: Array[Vector2] = [Vector2(2100.0, 2750.0), Vector2(4300.0, 5400.0)]
## The overrun is quieter than full load.
const OFF_GAIN := 0.6


static func pitch(rpm: float, band: int) -> float:
	return maxf(rpm, 100.0) / Synth.band_rpm(band)


## Equal power weight of one band at this rpm.
static func band_weight(rpm: float, band: int) -> float:
	var w := 1.0
	if band > 0:
		var below := FADES[band - 1]
		w *= sin(clampf((rpm - below.x) / (below.y - below.x), 0.0, 1.0) * PI * 0.5)
	if band < FADES.size():
		var above := FADES[band]
		w *= cos(clampf((rpm - above.x) / (above.y - above.x), 0.0, 1.0) * PI * 0.5)
	return w


static func on_weight(throttle: float) -> float:
	return sin(clampf(throttle, 0.0, 1.0) * PI * 0.5)


static func off_weight(throttle: float) -> float:
	return cos(clampf(throttle, 0.0, 1.0) * PI * 0.5) * OFF_GAIN


## Overall level: rises gently with revs, about 6 dB from idle to the top.
static func level(rpm: float, redline: float) -> float:
	return lerpf(0.45, 0.9, clampf((rpm - 900.0) / maxf(redline - 900.0, 1.0), 0.0, 1.0))
