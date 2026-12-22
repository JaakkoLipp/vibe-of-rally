class_name DriverProfile
extends Resource
## One opponent: a name and the habits that make them drive differently from the others. One file each in data/drivers.

@export var name := "Driver"
@export var style := ""
@export_multiline var blurb := ""
## 0 = brakes early and gently, 1 = as late and hard as the tires allow.
@export_range(0.0, 1.0) var brake_late := 0.5
## Multiplies the speed carried through bends.
@export_range(0.9, 1.05) var corner_speed := 1.0
## Share of the racing line's offset that is used: below 1 stays nearer the middle.
@export_range(0.5, 1.0) var line_use := 1.0
## Metres right of the racing line this driver likes to run.
@export_range(-0.6, 0.6) var line_bias := 0.0
## How hard the right foot goes back down.
@export_range(0.0, 1.0) var throttle_aggression := 0.5
## Willingness to go for small gaps.
@export_range(0.0, 1.0) var passing := 0.5
## How much the line moves over to cover a car behind.
@export_range(0.0, 1.0) var defending := 0.3
## Chance of a mistake at any one braking zone, before the skill level.
@export_range(0.0, 0.3) var mistake_rate := 0.04
## 0 = busy hands, 1 = very calm inputs.
@export_range(0.0, 1.0) var smoothness := 0.5
