extends Control
## Live ink Summoner for character creation and the Tailor wardrobe. One small world, drawn only while visible.

const Model := preload("res://client/characters/studio05_character_model.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const Style := preload("res://client/draw_style/draw_style.gd")
const CharacterLight := preload("res://client/character_light.gd")

var viewport: SubViewport
var model
var _camera: Camera3D
var _look := {}


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.size = Vector2i(CardTokens.PORTRAIT_MIN_PIXELS)
	add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = CardTokens.PORTRAIT_AMBIENT
	environment.ambient_light_energy = CardTokens.PORTRAIT_AMBIENT_ENERGY
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = CardTokens.PORTRAIT_LIGHT_ANGLE
	light.light_energy = CardTokens.PORTRAIT_LIGHT_ENERGY
	light.light_color = CardTokens.PORTRAIT_LIGHT
	viewport.add_child(light)
	CharacterLight.light_scene(viewport, environment, CardTokens.PORTRAIT_KEY_ENERGY, CardTokens.PORTRAIT_RIM_ENERGY)
	_camera = Camera3D.new()
	_camera.fov = CardTokens.PORTRAIT_FOV
	viewport.add_child(_camera)
	var character := Model.new()
	Style.dress_hero(character)
	viewport.add_child(character)
	model = character
	var picture := TextureRect.new()
	picture.texture = viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	resized.connect(_fit_resolution)
	visibility_changed.connect(_update_rendering)
	_fit_resolution()
	if not _look.is_empty():
		_dress()


## `look` is SummonerLook.look_of: hair, hair_color, iris, skin (Color), outfit.
func show_look(look: Dictionary) -> void:
	_look = look.duplicate(true)
	if viewport != null:
		_dress()


func _dress() -> void:
	if model == null or _look.is_empty():
		return
	var skin: Color = _look.get("skin", Color(0, 0, 0, 0))
	if not model.load_summoner(str(_look.get("hair", "")), int(_look.get("iris", -1)), str(_look.get("hair_color", "")), str(_look.get("outfit", "")), skin):
		return
	model.set_pose("idle", 0.0, 0.0, true, Vector2(0.0, 1.0), false)
	model.apply_pose(0.0)
	_fit_camera()
	_update_rendering()


func _fit_resolution() -> void:
	if viewport == null:
		return
	var on_screen := size * get_global_transform_with_canvas().get_scale()
	var pixels := on_screen.clamp(CardTokens.PORTRAIT_MIN_PIXELS, CardTokens.PORTRAIT_MAX_PIXELS)
	viewport.size = Vector2i(maxi(16, int(pixels.x)), maxi(16, int(pixels.y)))
	_fit_camera()
	_update_rendering()


func _fit_camera() -> void:
	if model == null or _camera == null or not model.is_summoner():
		return
	var bounds: AABB = model.preview_bounds()
	var aspect := float(viewport.size.x) / maxf(float(viewport.size.y), 1.0)
	var framed := maxf(bounds.size.y * CardTokens.PORTRAIT_FRAME_PAD, bounds.size.x * CardTokens.PORTRAIT_FRAME_PAD / maxf(aspect, 0.1))
	var distance := framed / (2.0 * tan(deg_to_rad(_camera.fov * 0.5)))
	var target := Vector3(0.0, bounds.get_center().y, 0.0)
	_camera.position = target + Vector3(0.0, 0.0, distance)
	_camera.look_at(target)


func _update_rendering() -> void:
	if viewport == null:
		return
	var summoner := false
	if model != null:
		summoner = model.is_summoner()
	var on := is_visible_in_tree() and summoner
	set_process(on)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_update_rendering()


func _process(delta: float) -> void:
	if model != null and model.is_summoner():
		model.apply_pose(delta)
