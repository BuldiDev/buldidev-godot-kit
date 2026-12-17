extends Node3D
## Something that lives behind the sky, for the sky tear demo: a huge sword that is thrust out
## of the newest tear, point first, and pulled back in.
##
## Nothing special happens here: the sword's material (behind_sky.gdshader) hides whatever is
## further than the sky's sheet unless a gap is in front of it, so this script only slides
## this node along a straight line, from behind the sheet to in front of it, through the
## middle of the tear. The node's origin is the sword's point, and its +Y is where it points.
##
## It works with anything else: see "Objects behind the sky" in the README.

## It has come out as far as it goes: the demo shakes the camera.
signal arrived

@export var tear: SkyTear
## Where the sky's sheet is: sky_distance in the sword's material (m).
@export var sky_distance: float = 150.0
## How far behind the sheet the sword's point starts, and how far in front of it it stops (m).
## The sword is 240 m long: with a shorter reach its hilt stays behind the sky, in the gap.
@export var depth: float = 300.0
@export var reach: float = 110.0
## It doesn't come straight at the camera: it leans this much along the tear (degrees), so
## you see its flank, and what is still behind the sky shows along the gap.
@export_range(0.0, 80.0) var slant: float = 20.0
## Time to come through, and to go back (s).
@export var thrust_time: float = 0.8
@export var return_time: float = 0.6
## Turns around its own length while it comes.
@export var spin: float = 0.5
## When it stops it springs back and forth this far (m) and rocks this much (degrees).
@export var recoil: float = 7.0
@export var rock: float = 7.0

var _from := Vector3.ZERO   # the sword's point when it is all behind the sky
var _to := Vector3.ZERO     # and when it is out
var _basis := Basis.IDENTITY   # how it is turned when it is out
var _out := 0.0             # 0 all behind the sky, 1 out
var _coming := false
var _stopped := 0.0         # seconds since it came out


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
	_basis = Basis(right, forward, right.cross(forward))
	_coming = true
	_stopped = 0.0
	visible = true
	_place()


func _process(delta: float) -> void:
	if not visible:
		return
	var before := _out
	_out = move_toward(_out, 1.0 if _coming else 0.0,
			delta / maxf(thrust_time if _coming else return_time, 0.001))
	if _coming and _out >= 1.0:
		if before < 1.0:
			arrived.emit()
		else:
			_stopped += delta
	_place()
	if _out <= 0.0 and not _coming:
		visible = false


func _place() -> void:
	# slow far away, faster and faster as it gets here, and it stops dead. On the way back
	# the same thing in reverse: it is snatched away and slows down in the distance
	var k := _out * _out
	# the stop: a spring that dies out, along the sword and around it
	var spring := exp(-7.0 * _stopped) * sin(34.0 * _stopped) if _coming and _out >= 1.0 else 0.0
	var forward := _basis.y
	global_basis = _basis.rotated(forward, (1.0 - k) * spin * TAU + deg_to_rad(rock) * spring)
	global_position = _from.lerp(_to, k) + forward * recoil * spring
