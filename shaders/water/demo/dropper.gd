extends "res://shaders/water/demo/floater.gd"
## Demo helper: a floater that is lifted up every few seconds and dropped back into the water,
## to show its WaterSplash child.

## Seconds between two drops.
@export var interval: float = 7.0
## How high above the water it's dropped from (m).
@export var drop_height: float = 6.0

var _timer: float = 0.0
var _fall_speed: float = 0.0
var _falling := false


func _physics_process(delta: float) -> void:
	# while it falls the water doesn't hold it
	if not _falling:
		super(delta)


func _process(delta: float) -> void:
	if water == null:
		return
	_timer += delta
	if not _falling and _timer >= interval:
		_timer = 0.0
		_falling = true
		_fall_speed = 0.0
		global_position.y += drop_height
	if not _falling:
		super(delta)
		return
	_fall_speed += 9.8 * delta
	global_position.y -= _fall_speed * delta
	rotate_y(delta * 2.0)
	var surface := water.get_height(global_position, 2)
	if global_position.y <= surface:
		# in the water: from here it floats back up to the surface
		_falling = false
		_water_y = surface
