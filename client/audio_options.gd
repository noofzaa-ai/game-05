extends RefCounted
## Device-local volume settings (beta feedback 2026-12-12: "no way to lower the volume in a fight"): three sliders,
## Master / Music / Effects, each 0..1, saved in user://audio.cfg like graphics_options.gd / language_options.gd.
## The ONE place volumes are stored; the fight menu (client/fight_menu.gd) writes here, the Audio autoload
## (client/audio/audio_director.gd _ready) applies the saved values at boot.
## A slider SCALES the bus mix of default_bus_layout.tres instead of replacing it: bus volume = the layout's own dB
## + the slider in dB, so 100% is exactly the sound designer's mix. Music also scales Ambience; Effects also scales UI
## (the clicks), so "music" and "effects" mean what a player expects. 0 mutes the buses.
const PATH := "user://audio.cfg"
const CHANNELS := ["master", "music", "effects"]
const BUSES := {"master": ["Master"], "music": ["Music", "Ambience"], "effects": ["SFX", "UI"]}
const DEFAULT := 1.0
static var revision := 0
static var _loaded := false
static var _values := {}
static var _layout_db := {}  ## bus -> its dB in the bus layout (read once, before any slider changed it)


static func value(channel: String) -> float:
	_load_once()
	return float(_values.get(channel, DEFAULT))


## The player's choice: applied at once and saved (persist = false while a slider is dragged; save() at the end).
## Unknown channels are ignored.
static func set_value(channel: String, linear: float, persist: bool = true) -> void:
	if not channel in CHANNELS:
		return
	_load_once()
	_values[channel] = clampf(linear, 0.0, 1.0)
	revision += 1
	apply_channel(channel)
	if persist:
		save()


static func save() -> void:
	_load_once()
	var config := ConfigFile.new()
	for id in CHANNELS:
		config.set_value("audio", id, float(_values.get(id, DEFAULT)))
	config.save(PATH)


## Puts every saved volume on the buses (the Audio autoload calls it once at boot).
static func apply_all() -> void:
	for channel in CHANNELS:
		apply_channel(channel)


static func apply_channel(channel: String) -> void:
	var v := value(channel)
	for bus in BUSES.get(channel, []):
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		if not _layout_db.has(bus):
			_layout_db[bus] = AudioServer.get_bus_volume_db(index)
		AudioServer.set_bus_volume_db(index, float(_layout_db[bus]) + linear_to_db(v) if v > 0.0 else -80.0)
		AudioServer.set_bus_mute(index, v <= 0.0)


## Pure: the bus dB for a layout dB and a slider value (tests).
static func bus_db(layout_db: float, linear: float) -> float:
	return layout_db + linear_to_db(clampf(linear, 0.0, 1.0)) if linear > 0.0 else -80.0


## "75%" for a slider value.
static func percent_text(linear: float) -> String:
	return "%d%%" % roundi(clampf(linear, 0.0, 1.0) * 100.0)


## Test hook: forget what was loaded (the next read loads PATH again).
static func reload_settings() -> void:
	_loaded = false
	revision += 1


static func _load_once() -> void:
	if _loaded:
		return
	_loaded = true
	_values = {}
	for id in CHANNELS:
		_values[id] = DEFAULT
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	for id in CHANNELS:
		var saved: Variant = config.get_value("audio", id, DEFAULT)
		if saved is float or saved is int:
			_values[id] = clampf(float(saved), 0.0, 1.0)
