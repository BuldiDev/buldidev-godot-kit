extends "res://shaders/water/demo/floater.gd"
## Demo helper: a floater that also sails in a circle, so its WaterTrail child leaves a wake.

## Center of the circle (world x, z).
@export var center := Vector2.ZERO
## Radius of the circle (m).
@export var radius: float = 30.0
## Speed along the circle (m/s). Negative = the other way round.
@export var speed: float = 5.0

var _angle: float = 0.0


func _ready() -> void:
	super()
	_angle = atan2(global_position.z - center.y, global_position.x - center.x)


func _process(delta: float) -> void:
	_angle += speed / radius * delta
	global_position.x = center.x + cos(_angle) * radius
	global_position.z = center.y + sin(_angle) * radius
	# face along the circle: the tangent, with the bow on -Z
	var tangent := Vector2(-sin(_angle), cos(_angle)) * signf(speed)
	rotation.y = atan2(-tangent.x, -tangent.y)
	super(delta)
