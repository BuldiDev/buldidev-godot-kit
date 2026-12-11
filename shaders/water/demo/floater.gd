extends Node3D
## Demo helper: keeps this node on the water surface using OceanWater.get_height(), the same
## height the shader draws. Tilts with the slope by sampling four points around it.
## It reads the water at the physics rate and moves towards it every frame, so it stays smooth
## on fast screens without reading the water more often.
## Far from the camera it reads the water less often and stops tilting: from there nobody
## sees the difference, and a full update costs five get_height() calls.

@export var water: OceanWater
## How far from the center the four slope samples are (m).
@export var sample_radius: float = 0.8
## How quickly it follows the water (higher = stiffer).
@export var follow_speed: float = 6.0
## Beyond this distance from the camera (m) it only reads the water every far_every physics ticks,
## with a single height sample and no tilt.
@export var far_distance: float = 40.0
@export_range(1, 60) var far_every: int = 6
## Steps get_height() uses to find the right flat point: fewer = cheaper, a bit less exact.
@export_range(1, 6) var height_steps: int = 2

var _water_y: float
## Random start so far floaters don't all read the water on the same tick.
var _tick: int = randi()
## Last water reading: height and slope (normal), and whether to tilt (close to the camera).
var _normal := Vector3.UP
var _tilt := true


func _ready() -> void:
	_water_y = global_position.y


# Reading the water is the costly part: it happens at the physics rate (60 Hz) whatever the
# screen does.
func _physics_process(_delta: float) -> void:
	if water == null:
		return
	var p := global_position
	var camera := get_viewport().get_camera_3d()
	_tilt = not (camera and p.distance_squared_to(camera.global_position) > far_distance * far_distance)
	if not _tilt:
		_tick += 1
		if _tick % far_every == 0:
			_water_y = water.get_height(p, height_steps)
		return
	_water_y = water.get_height(p, height_steps)
	var hx := water.get_height(p + Vector3(sample_radius, 0, 0), height_steps) - water.get_height(p - Vector3(sample_radius, 0, 0), height_steps)
	var hz := water.get_height(p + Vector3(0, 0, sample_radius), height_steps) - water.get_height(p - Vector3(0, 0, sample_radius), height_steps)
	_normal = Vector3(-hx, 2.0 * sample_radius, -hz).normalized()


# Moving towards it happens every drawn frame: physics runs at 60 Hz, and on a faster screen
# (120, 144, 165 Hz) an object moved only there would stand still for a frame or two and jump.
func _process(delta: float) -> void:
	if water == null:
		return
	var t := 1.0 - exp(-follow_speed * delta)
	global_position.y = lerpf(global_position.y, _water_y, t)
	if not _tilt:
		return
	var target := Basis(Quaternion(Vector3.UP, _normal)) * Basis(Vector3.UP, rotation.y)
	# orthonormalized: frame after frame the small rounding errors pile up, and slerp refuses a
	# basis that is no longer a pure rotation (the object would snap round for a moment)
	global_basis = global_basis.orthonormalized().slerp(target.orthonormalized(), t)
