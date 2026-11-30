extends Control
## One option-styled pop-up (client/ink_popups.gd paint()) drawn centred in this control's rect. The owner sets
## `key` and `parts` and calls queue_redraw(); its own modulate/scale tweens still drive the fade and pop.
const InkPopups := preload("res://client/ink_popups.gd")

var key := "banner"
var parts: Dictionary = {}
var height := 54.0
var max_width := 480.0
var cover := Rect2()  ## last drawn rect, in this control's coordinates


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if str(parts.get("name", "")).is_empty():
		return
	cover = InkPopups.paint(self, key, size * 0.5, max_width, height, parts)
