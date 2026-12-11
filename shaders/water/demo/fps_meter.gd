extends Label
## On-screen performance readout for the demo: FPS, frame time, draw calls and triangles.
## V toggles vsync: with it on, FPS stops at the monitor's refresh rate and you can't compare.

## How often the numbers refresh (s): averaging over a window keeps them readable.
@export var refresh_time: float = 0.5

var _elapsed: float = 0.0
var _frames: int = 0


func _ready() -> void:
	add_theme_font_size_override("font_size", 18)
	add_theme_color_override("font_outline_color", Color.BLACK)
	add_theme_constant_override("outline_size", 6)
	position = Vector2(12, 8)
	# CPU/GPU times are only measured when asked for
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(delta: float) -> void:
	_elapsed += delta
	_frames += 1
	if _elapsed < refresh_time:
		return
	var fps := _frames / _elapsed
	_elapsed = 0.0
	_frames = 0
	var vsync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	text = "%d FPS  (%.2f ms)\nCPU %.2f ms  GPU %.2f ms\nDraw calls %d\nTriangles %s\nVsync %s  [V]" % [
		roundi(fps), 1000.0 / fps,
		RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()),
		RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		_thousands(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))),
		"on" if vsync else "off",
	]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		var on := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if on else DisplayServer.VSYNC_ENABLED)


func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out
