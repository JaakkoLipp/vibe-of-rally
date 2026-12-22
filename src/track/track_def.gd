class_name TrackDef
extends Resource
## The layout of one closed loop. points[0] is the start line, the loop runs in array order.

@export var title := ""
## Control points of the centre line, y = road height.
@export var points: PackedVector3Array
## Road width at each point.
@export var widths: PackedFloat32Array
## Bank at each point in radians. Positive raises the right edge (the outside of a left turn).
@export var banks: PackedFloat32Array
## {from, to, surface}: parts of the lap (0..1) and the id of their surface in data/surfaces.
@export var zones: Array[Dictionary] = []
