class_name TrackDef
extends Resource
## The layout of one closed loop. points[0] is the start line, the loop runs in array order.

## File name under data/tracks, and the key of its records.
@export var id: StringName
@export var title := ""
## Which set of colours and scenery it wears: autumn, coast or canyon.
@export var look: StringName = &"autumn"
## One line for the menu.
@export var blurb: String
## Control points of the centre line, y = road height.
@export var points: PackedVector3Array
## Road width at each point.
@export var widths: PackedFloat32Array
## Bank at each point in radians. Positive raises the right edge (the outside of a left turn).
@export var banks: PackedFloat32Array
## Samples each side over which the road height is rounded. Less keeps crests sharp enough to jump.
@export var height_reach := 8
## {from, to, surface}: parts of the lap (0..1) and the id of their surface in data/surfaces.
@export var zones: Array[Dictionary] = []
