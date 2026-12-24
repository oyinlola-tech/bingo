extends Node
## Browser touch scrolling needs Godot's mouse-to-touch emulation on some
## Web exports. Limit it to touch browsers so desktop pointer behavior stays normal.
var bridge: JavaScriptObject

func _ready() -> void:
	if not OS.has_feature("web"):
		return
	var candidate: JavaScriptObject = JavaScriptBridge.get_interface("window").bingoInputs
	if candidate and candidate.enabled():
		bridge = candidate
		Input.set_emulate_touch_from_mouse(true)

func is_active() -> bool:
	return bridge != null
