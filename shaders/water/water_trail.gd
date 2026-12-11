@tool
class_name WaterTrail
extends Node3D
## Water trail by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
##
## Put it under anything that moves on the water (a boat, a swimmer, a floating crate): it
## leaves a foam wake behind it. No textures or particles: it only remembers where it has
## been, and OceanWater sends those points to the water shader, which draws the foam.
##
## How it works: every time the node has moved `spacing` meters it drops a point with the
## time. Points older than `lifetime` seconds are forgotten. The shader draws foam along the
## line through the points: narrow and thick right behind the object, wider and thinner as
## the points get older, until it fades away.

## Group OceanWater reads the trails from.
const GROUP := &"water_trail"

## How long the wake stays on the water (s).
@export var lifetime: float = 6.0
## Half width of the wake right behind the object (m).
@export var width: float = 0.8
## How much wider the wake gets as it ages (1 = twice as wide when it fades).
@export var spread: float = 2.5
## Distance between two points (m): lower = smoother curves, but more points to draw.
@export var spacing: float = 0.8
## Below this speed (m/s) no new wake is left (an object bobbing in place).
@export var min_speed: float = 0.3

## Points left behind: x, z = position, w = time they were dropped (y is unused).
var points := PackedVector4Array()
var _clock: float = 0.0
var _last := Vector3.INF
var _prev := Vector3.INF
var _speed: float = 0.0


func _enter_tree() -> void:
	add_to_group(GROUP)


func _process(delta: float) -> void:
	_clock += delta
	var p := global_position
	if _last == Vector3.INF:
		_last = p
		_prev = p
	if delta > 0.0:
		var step := Vector2(p.x - _prev.x, p.z - _prev.z).length()
		_speed = lerpf(_speed, step / delta, 1.0 - exp(-8.0 * delta))
	_prev = p
	var moved := Vector2(p.x - _last.x, p.z - _last.z).length()
	if moved >= spacing:
		_last = p
		if _speed >= min_speed:
			points.append(Vector4(p.x, 0.0, p.z, _clock))
	elif _speed < min_speed:
		# standing still: follow the object without leaving points
		_last = p
	while not points.is_empty() and _clock - points[0].w > lifetime:
		points.remove_at(0)


## Age 0 (just left) to 1 (gone) of a point dropped at `time`.
func age_of(time: float) -> float:
	return clampf((_clock - time) / lifetime, 0.0, 1.0)


## True while the object is moving fast enough to leave a wake.
func is_moving() -> bool:
	return _speed >= min_speed
