extends Node3D
## Demo helper: keeps this node on the water surface using OceanWater.get_height(), the same
## height the shader draws. Tilts with the slope by sampling four points around it.
## Far from the camera it reads the water less often and stops tilting: from there nobody
## sees the difference, and a full update costs five get_height() calls.

@export var water: OceanWater
## How far from the center the four slope samples are (m).
@export var sample_radius: float = 0.8
## How quickly it follows the water (higher = stiffer).
@export var follow_speed: float = 6.0
## Beyond this distance from the camera (m) it only updates every far_every frames,
## with a single height sample and no tilt.
@export var far_distance: float = 40.0
@export var far_every: int = 6
## Steps get_height() uses to find the right flat point: fewer = cheaper, a bit less exact.
@export_range(1, 6) var height_steps: int = 2

var _water_y: float
## Random start so far floaters don't all update on the same frame.
var _tick: int = randi()


func _ready() -> void:
	_water_y = global_position.y


# Every drawn frame, not every physics tick: physics runs at 60 Hz, and on a faster screen
# (120, 144, 165 Hz) a moving object would stand still for a frame or two and then jump.
func _process(delta: float) -> void:
	if water == null:
		return
	var p := global_position
	var t := 1.0 - exp(-follow_speed * delta)
	var camera := get_viewport().get_camera_3d()
	if camera and p.distance_squared_to(camera.global_position) > far_distance * far_distance:
		_tick += 1
		if _tick % far_every == 0:
			_water_y = water.get_height(p, height_steps)
		global_position.y = lerpf(p.y, _water_y, t)
		return
	_water_y = water.get_height(p, height_steps)
	var hx := water.get_height(p + Vector3(sample_radius, 0, 0), height_steps) - water.get_height(p - Vector3(sample_radius, 0, 0), height_steps)
	var hz := water.get_height(p + Vector3(0, 0, sample_radius), height_steps) - water.get_height(p - Vector3(0, 0, sample_radius), height_steps)
	var normal := Vector3(-hx, 2.0 * sample_radius, -hz).normalized()
	global_position.y = lerpf(p.y, _water_y, t)
	var target := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rotation.y)
	# orthonormalized: frame after frame the small rounding errors pile up, and slerp refuses a
	# basis that is no longer a pure rotation (the object would snap round for a moment)
	global_basis = global_basis.orthonormalized().slerp(target.orthonormalized(), t)
