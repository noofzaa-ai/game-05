extends Label3D
## A hero's name tag over its head in the ink look (client/ink_battle_ui.gd, popup_style battle_ui): cream words in the
## readable face (Sarabun SemiBold, Thai + Latin) with a dark outline, on a small dry ink stroke that fits the words.
## A friend's card is shown by a cool tint on the words (set_friend), the stroke stays. Display only.

const InkPopups := preload("res://client/ink_popups.gd")
const FONT := "res://art/fonts/Sarabun-SemiBold.woff2"
const CREAM := Color("F6EBD0")
const FRIEND := Color("CFE2FF")  ## a friend's card (shape cue too: the owner's name leads the text)

var _stroke: Sprite3D
var _shown := ""


func _init() -> void:
	name = "PartyStatus"
	font = load(FONT)
	font_size = 36
	pixel_size = 0.0062
	outline_size = 10
	modulate = CREAM
	outline_modulate = Color("120C08")
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	render_priority = 3
	outline_render_priority = 2
	position.y = 2.35
	_stroke = Sprite3D.new()
	_stroke.texture = InkPopups.tex("bar_brush")
	_stroke.modulate = Color(InkPopups.col("ink"), 0.8)
	_stroke.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_stroke.no_depth_test = true
	_stroke.shaded = false
	_stroke.render_priority = 1
	_stroke.position.z = -0.01
	add_child(_stroke)


func set_friend(friend: bool) -> void:
	modulate = FRIEND if friend else CREAM


func _process(_delta: float) -> void:
	if text == _shown or font == null:
		return
	_shown = text
	var lines := text.split("\n")
	var w := 0.0
	for line in lines:
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var h := font.get_height(font_size) * lines.size()
	var tex := _stroke.texture
	if tex == null:
		return
	# the stroke: the words' box plus room for the brush's loaded start and its streaky tail
	var want := Vector2(w + font_size * 2.2, h + font_size * 0.7) * pixel_size
	_stroke.pixel_size = want.x / float(tex.get_width())
	_stroke.scale = Vector3(1.0, (want.y / (tex.get_height() * _stroke.pixel_size)), 1.0)
	_stroke.position.x = font_size * 0.35 * pixel_size
