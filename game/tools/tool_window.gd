extends Node
## Keeps a tool's window off the screen (./dev tool-win and the capture scripts, which add this
## as an autoload through override.cfg): Windows puts a window started far off-screen back into
## the corner of the screen, where it showed over the game the person was playing (the user,
## 2026-12-03: "what is this?"). Moved off once it is up, and kept there.

var _frames := 0


func _process(_delta: float) -> void:
	_frames += 1
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	if _frames < 120 or _frames % 60 == 0:
		if DisplayServer.window_get_position().x < 20000:
			DisplayServer.window_set_position(Vector2i(30000, 30000))
