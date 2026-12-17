extends Node3D
## Something that lives behind the sky, for the sky tear demo: a huge sword that comes out of
## the newest tear, point first, and goes back in.
##
## Nothing special happens here: the sword's material (behind_sky.gdshader) hides whatever is
## further than the sky's sheet unless a gap is in front of it, so this script only slides
## this node along the sword's own line, from behind the sheet to in front of it, through the
## middle of the tear. The node's origin is the sword's point, and its +Y is where it points.

@export var tear: SkyTear
## Where the sky's sheet is: sky_distance in the sword's material (m).
@export var sky_distance: float = 150.0
## How far behind the sheet the sword's point starts, and how far in front of it it stops (m).
## The sword is 240 m long: with a shorter reach its hilt stays behind the sky, in the gap.
@export var depth: float = 260.0
@export var reach: float = 110.0
## It doesn't come straight at the camera: it leans this much along the tear (degrees), so
## you see its flank, and what is still behind the sky shows along the gap.
@export_range(0.0, 80.0) var slant: float = 20.0
## Time to come through, or to go back (s).
@export var travel_time: float = 2.5

var _from := Vector3.ZERO   # the sword's point when it is all behind the sky
var _to := Vector3.ZERO     # and when it is out
var _out := 0.0             # 0 all behind the sky, 1 out
var _coming := false


## Comes through the newest open tear, or goes back if it is out.
func toggle() -> void:
	if _coming:
		_coming = false
		return
	var direction := tear.last_tear_center() if tear else Vector3.ZERO
	var camera := get_viewport().get_camera_3d()
	if direction == Vector3.ZERO or camera == null:
		return
	var along := tear.last_tear_tangent()
	if along == Vector3.ZERO:
		along = direction.cross(Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT).normalized()
	if along.y > 0.0:
		along = -along   # toward the lower end of the tear: the sword points down
	var forward := along * sin(deg_to_rad(slant)) - direction * cos(deg_to_rad(slant))
	var through := camera.global_position + direction * sky_distance   # where it crosses the sheet
	_from = through - forward * depth
	_to = through + forward * reach
	# the flat of the blade (the node's X and Y) across the tear, facing the camera
	var right := forward.cross(along).normalized()
	global_basis = Basis(right, forward, right.cross(forward))
	_coming = true
	visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	_out = move_toward(_out, 1.0 if _coming else 0.0, delta / maxf(travel_time, 0.001))
	# slow at both ends of the trip
	global_position = _from.lerp(_to, _out * _out * (3.0 - 2.0 * _out))
	if _out <= 0.0 and not _coming:
		visible = false
