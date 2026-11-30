extends Control
## One option-styled pop-up (client/ink_popups.gd paint()) drawn centred in this control's rect. The owner sets
## `key` and `parts` and calls queue_redraw(); its own modulate/scale tweens still drive the fade and pop.
const InkPopups := preload("res://client/ink_popups.gd")

var key := "banner"
var parts: Dictionary = {}
var height := 54.0
var max_width := 480.0
var cover := Rect2()  ## last drawn rect, in this control's coordinates
var reduced_motion := false  ## no wipe-in
var _wipe := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows new parts: the option's brush wipe-in restarts (none with reduced motion).
func show_parts(new_parts: Dictionary) -> void:
	parts = new_parts
	_wipe = 1.0 if reduced_motion or InkPopups.wipe_seconds() <= 0.0 else 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _wipe < 1.0:
		_wipe = minf(1.0, _wipe + delta / maxf(InkPopups.wipe_seconds(), 0.01))
		queue_redraw()


func _draw() -> void:
	if str(parts.get("name", "")).is_empty():
		return
	var p := parts.duplicate()
	p["wipe"] = _wipe
	cover = InkPopups.paint(self, key, size * 0.5, max_width, height, p)
