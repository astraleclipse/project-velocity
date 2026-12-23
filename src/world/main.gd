extends Node3D
## Project Velocity — main scene entry point (M2 graybox).
##
## M2 scope: a lit, sky-and-material graybox world in which the flight model
## and chase camera can be playtested for feel. Real world scenes/missions
## arrive in M4+.

const CAPTURE_DELAY_FRAMES := 90 ## let the camera spring settle before grabbing

@onready var _player := $Player

var _capture_frames_left := -1


func _ready() -> void:
	# Screenshot hook: launch with a "--capture" user argument to save one
	# settled frame as a PNG and quit. This lets rendering be verified
	# programmatically before handing the window to a human.
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	if "--capture" in args:
		_capture_frames_left = CAPTURE_DELAY_FRAMES


func _process(_delta: float) -> void:
	if _capture_frames_left <= 0:
		return
	_capture_frames_left -= 1
	if _capture_frames_left > 0:
		return
	var img := get_viewport().get_texture().get_image()
	var path := OS.get_user_data_dir() + "/pv_capture.png"
	var err := img.save_png(path)
	print("PV_CAPTURE error=", err, " path=", path)
	get_tree().quit()


func _unhandled_input(_event: InputEvent) -> void:
	if _event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused