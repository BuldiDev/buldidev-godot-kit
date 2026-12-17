extends CharacterBody3D
## Player of the sky tear demo: walk with WASD, look around with the right mouse button,
## draw on the sky with the left one, F to call something through the last tear. The camera shakes when the sky rips.

@export var tear: SkyTear
## Something that lives behind the sky (demo_visitor.gd): F sends it through the last tear.
@export var visitor: Node3D
@export var walk_speed: float = 5.0
@export var run_speed: float = 10.0
@export var jump_speed: float = 5.5
@export var look_speed: float = 0.2
## Strongest shake, in degrees.
@export var shake: float = 1.6

var _pitch := 0.0
var _looking := false
var _pressed_at := Vector2.ZERO   # where the left button went down
var _trauma := 0.0
var _shake_time := 0.0

@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	_pitch = _camera.rotation_degrees.x
	if tear:
		tear.tear_started.connect(func() -> void: _trauma = 1.0)
	if visitor and visitor.has_signal(&"arrived"):
		visitor.connect(&"arrived", func() -> void: _trauma = 0.8)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_looking = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and tear:
			if event.pressed:
				_pressed_at = event.position
				tear.begin_stroke(_camera.project_ray_normal(event.position))
			elif not tear.end_stroke() and event.position.distance_to(_pressed_at) < 8.0:
				# a click, not a line: close the tear under the pointer
				tear.heal_at(_camera.project_ray_normal(event.position))
	elif event is InputEventMouseMotion:
		if _looking:
			rotation_degrees.y -= event.relative.x * look_speed
			_pitch = clampf(_pitch - event.relative.y * look_speed, -60.0, 89.0)
		elif tear:
			tear.add_stroke_point(_camera.project_ray_normal(event.position))
	elif event is InputEventKey and event.pressed and not event.echo and tear:
		if event.keycode == KEY_R:
			tear.heal()
		elif event.keycode == KEY_F and visitor:
			visitor.toggle()
		elif event.keycode == KEY_E:
			# a slanted line across the middle of the view
			var size := get_viewport().get_visible_rect().size
			tear.tear_between(_camera.project_ray_normal(size * Vector2(0.3, 0.2)),
					_camera.project_ray_normal(size * Vector2(0.72, 0.6)))


func _physics_process(delta: float) -> void:
	var input := Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var wanted := global_basis * Vector3(input.x, 0.0, input.y).limit_length(1.0)
	wanted *= run_speed if Input.is_physical_key_pressed(KEY_SHIFT) else walk_speed
	# quick to start and to stop on the ground, little control in the air
	var grip := 12.0 if is_on_floor() else 2.0
	velocity.x = move_toward(velocity.x, wanted.x, grip * run_speed * delta)
	velocity.z = move_toward(velocity.z, wanted.z, grip * run_speed * delta)
	if is_on_floor():
		if Input.is_physical_key_pressed(KEY_SPACE):
			velocity.y = jump_speed
	else:
		velocity += get_gravity() * delta
	move_and_slide()


func _process(delta: float) -> void:
	_trauma = maxf(_trauma - delta * 1.4, 0.0)
	_shake_time += delta * 38.0
	# squared: strong at first, then it dies off quickly
	var amount := _trauma * _trauma * shake
	_camera.rotation_degrees = Vector3(
			_pitch + amount * sin(_shake_time * 1.3),
			amount * sin(_shake_time * 1.7 + 2.0),
			amount * 0.6 * sin(_shake_time * 2.3 + 4.0))
