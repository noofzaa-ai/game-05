extends RefCounted
## The fight menu (client/fight_menu.gd, beta feedback 2026-12-12): the gear in the fight HUD, volume sliders saved in
## client/audio_options.gd (one source, applied to the buses on top of the layout mix), and Retreat through the
## EXISTING journey commands only (journey_retreat at a camp, journey_abandon between stages; mid-fight: disabled),
## offline (LocalSession) and online (a fake room session whose answer comes later, plus the real server room).
## The player's saved audio file is put back afterwards.

const Menu := preload("res://client/fight_menu.gd")
const AudioOptions := preload("res://client/audio_options.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const Session := preload("res://client/session/local_session.gd")
const RemoteJourney := preload("res://client/session/remote_journey.gd")
const F := preload("res://tests/online_fixture.gd")
const Journey := preload("res://logic/journey.gd")
const Manager := preload("res://server/rooms/manager.gd")


## A stand-in for the online room session: commands are pending until answer() (like the wire).
class FakeRoom extends RefCounted:
	signal command_completed(id: int, result: Dictionary)
	var journey
	var sent: Array = []
	var leader := true
	var players := 1
	func is_remote() -> bool: return true
	func is_lobby() -> bool: return false
	func is_leader() -> bool: return leader
	func party_view() -> Dictionary: return {} if players <= 1 else {"leader": 1 if leader else 2}
	func command(request: Dictionary) -> Dictionary:
		sent.append(request.duplicate())
		return {"ok": false, "pending": true, "id": sent.size(), "error": "pending"}
	func answer(result: Dictionary) -> void:
		command_completed.emit(sent.size(), result)


func _frames(ctx, count: int) -> void:
	for i in count:
		await ctx.process_frame


func run(ctx) -> void:
	var had := FileAccess.file_exists(AudioOptions.PATH)
	var saved_text := FileAccess.get_file_as_string(AudioOptions.PATH) if had else ""
	_words(ctx)
	_audio(ctx)
	_rules(ctx)
	_offline(ctx)
	_server_room(ctx)
	await _panel(ctx, Vector2(1280, 720), false)
	await _panel(ctx, Vector2(1280, 720), true)
	await _online_panel(ctx)
	if had:
		var file := FileAccess.open(AudioOptions.PATH, FileAccess.WRITE)
		file.store_string(saved_text)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AudioOptions.PATH))
	AudioOptions.reload_settings()
	AudioOptions.apply_all()


func _words(ctx) -> void:
	var missing: Array = []
	for key in ["fm_open", "fm_title", "fm_sound", "fm_master", "fm_music", "fm_effects", "fm_off", "fm_graphics", "fm_leave",
			"fm_retreat", "fm_confirm_q", "fm_confirm_yes", "fm_confirm_no", "fm_cost_retreat", "fm_cost_abandon", "fm_bag",
			"fm_no_mid_fight", "fm_no_leader", "fm_no_over", "fm_no_journey", "fm_keeps_running", "fm_sending", "fm_failed"]:
		var entry = CardTokens.STRINGS.get(key)
		if not entry is Array or str(entry[0]).is_empty() or str(entry[1]).is_empty():
			missing.append(key)
	ctx.check("fight menu: every word is in Thai and English %s" % [missing], missing.is_empty())


func _audio(ctx) -> void:
	var master := AudioServer.get_bus_index("Master")
	var music := AudioServer.get_bus_index("Music")
	var ambience := AudioServer.get_bus_index("Ambience")
	ctx.check("fight menu audio: the buses exist", master >= 0 and music >= 0 and ambience >= 0)
	AudioOptions.set_value("music", 1.0)
	var music_full := AudioServer.get_bus_volume_db(music)
	ctx.check("fight menu audio: 100% keeps the bus layout's own mix (Music -4 dB)", absf(music_full - (-4.0)) < 0.05)
	AudioOptions.set_value("music", 0.5)
	ctx.check("fight menu audio: 50% music = layout dB + linear_to_db(0.5) on Music and Ambience",
		absf(AudioServer.get_bus_volume_db(music) - (-4.0 + linear_to_db(0.5))) < 0.05 and absf(AudioServer.get_bus_volume_db(ambience) - AudioOptions.bus_db(-6.0, 0.5)) < 0.05)
	AudioOptions.set_value("master", 0.0)
	ctx.check("fight menu audio: 0 mutes the Master bus", AudioServer.is_bus_mute(master))
	AudioOptions.reload_settings()
	ctx.check("fight menu audio: the values persist in user://audio.cfg", is_equal_approx(AudioOptions.value("music"), 0.5) and is_equal_approx(AudioOptions.value("master"), 0.0))
	AudioOptions.set_value("effects", 0.3, false)
	AudioOptions.reload_settings()
	ctx.check("fight menu audio: a drag (persist off) is not written until save()", is_equal_approx(AudioOptions.value("effects"), 1.0))
	AudioOptions.set_value("nope", 0.2)
	ctx.check("fight menu audio: an unknown channel is ignored", not AudioOptions._values.has("nope"))
	for channel in AudioOptions.CHANNELS:
		AudioOptions.set_value(channel, 1.0)
	ctx.check("fight menu audio: master back on", not AudioServer.is_bus_mute(master))


func _rules(ctx) -> void:
	var f := F.make()
	var j = f["journey"]
	ctx.check("fight menu rules: no journey -> nothing to retreat from", Menu.retreat_option(null)["command"] == "")
	ctx.check("fight menu rules: choosing (between stages) -> journey_abandon, bag lost", Menu.retreat_option(j) == {"command": "journey_abandon", "text": "fm_cost_abandon"})
	j.choose(0)
	ctx.check("fight menu rules: in a fight -> disabled with the reason", Menu.retreat_option(j) == {"command": "", "text": "fm_no_mid_fight"})
	j.state = Journey.CHOOSING
	j.completed = j.first_camp - 1
	j.choose(0)
	ctx.check("fight menu rules: at a camp -> journey_retreat, bag goes home", j.is_at_camp() and Menu.retreat_option(j) == {"command": "journey_retreat", "text": "fm_cost_retreat"})
	ctx.check("fight menu rules: online, not the leader -> disabled", Menu.retreat_option(j, true, false)["text"] == "fm_no_leader")
	ctx.check("fight menu rules: a lobby -> nothing", Menu.retreat_option(j, true, true, true)["command"] == "")
	j.retreat()
	ctx.check("fight menu rules: an ended run -> disabled", Menu.retreat_option(j)["text"] == "fm_no_over")
	var waves := F.squad_fight(["greatsword"])
	ctx.check("fight menu rules: an auto-battler wave fight stays in_stage -> no retreat mid-fight (needs a Boss rule)", Menu.retreat_option(waves.journey)["text"] == "fm_no_mid_fight")
	# the cost words agree with the rules they describe
	var g := F.make(5)
	g.run.bag.gold = 40
	var before: int = g.profile.stash.gold
	g.journey.abandon()
	ctx.check("fight menu rules: abandon really drops the bag and keeps the stash (as fm_cost_abandon says)", g.journey.state == Journey.ABANDONED and g.run.bag.gold == 0 and g.profile.stash.gold == before)


func _offline(ctx) -> void:
	var f := F.make(9)
	var j = f["journey"]
	var session := Session.new(f["profile"], f["rules"], f["camp"], f["loot"])
	session.journey = j
	session.run = j.run
	j.completed = j.first_camp - 1
	session.command({"type": "journey_choose", "index": 0})
	j.run.bag.gold = 25
	var before: int = f["profile"].stash.gold
	var option := Menu.retreat_option(j)
	var result: Dictionary = session.command({"type": option["command"]})
	ctx.check("fight menu offline: the camp retreat goes through the existing command and banks the bag",
		result["ok"] and j.state == Journey.RETREATED and f["profile"].stash.gold == before + 25)


## The real room authority: a leader's journey_retreat at a camp ends the run; the remote view then disables the button.
func _server_room(ctx) -> void:
	var manager := Manager.new()
	var made: Dictionary = manager.create("fight-menu-1", 77, [{"id": 1, "profile": F.make(1).profile.to_dict()}])
	ctx.check("fight menu online: a legacy room starts", made.get("ok", false))
	if not made.get("ok", false):
		return
	var room = manager.rooms["fight-menu-1"].room
	var remote := RemoteJourney.new()
	var meta := {"state": room.journey.state, "current": room.journey.current, "stage": room.journey.stage_number(), "path": [], "choices": [], "players": [1], "treasure_pending": false}
	remote.update(meta, room.journey.run)
	ctx.check("fight menu online: mid-fight the remote view disables Retreat", Menu.retreat_option(remote, true, true)["command"] == "")
	ctx.check("fight menu online: the server refuses a retreat mid-fight", not room.command(1, 1, {"type": "journey_retreat"}).get("ok", false))
	room.journey.state = Journey.CHOOSING
	room.journey.completed = room.journey.first_camp - 1
	room.journey.choose(0)
	meta.state = room.journey.state
	meta.current = room.journey.current
	remote.update(meta, room.journey.run)
	ctx.check("fight menu online: at a camp the remote view offers journey_retreat", Menu.retreat_option(remote, true, true)["command"] == "journey_retreat")
	var answer: Dictionary = room.command(1, 2, {"type": "journey_retreat"})
	ctx.check("fight menu online: the server takes journey_retreat at a camp and ends the run", answer.get("ok", false) and room.journey.state == Journey.RETREATED and room.status == "finished")


func _panel(ctx, screen: Vector2, phone: bool) -> void:
	var label := "phone" if phone else "desktop"
	var f := F.make(11)
	var j = f["journey"]
	var session := Session.new(f["profile"], f["rules"], f["camp"], f["loot"])
	session.journey = j
	session.run = j.run
	var hud = preload("res://client/hud.gd").new()
	ctx.root.add_child(hud)
	hud.auto_battle = true
	var menu = Menu.new()
	menu.session = session
	menu.hud = hud
	var went := [false]
	menu.go_summary = func() -> void: went[0] = true
	if phone:
		menu.size_override = Menu.size_factor(390.0 / 720.0)
	ctx.root.add_child(menu)
	await _frames(ctx, 2)
	var area: Vector2 = menu.get_viewport().get_visible_rect().size
	var g: Rect2 = menu.gear_rect()
	ctx.check("fight menu %s: the gear sits in the top-right corner, on screen" % label, g.end.x <= area.x + 0.5 and g.position.y >= 0.0 and g.position.x > area.x * 0.8)
	ctx.check("fight menu %s: the HUD keeps that corner free" % label, hud.menu_reserve > 0.0)
	var trip_rects: Array = hud.keep_out_rects()
	ctx.check("fight menu %s: the trip line no longer runs under the gear" % label, trip_rects.all(func(r: Rect2) -> bool: return not r.intersects(g)))
	menu.gear.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("fight menu %s: the gear opens the menu (and hides; the board's Close takes over)" % label, menu.is_open() and not menu.gear.visible)
	var sliders: Array = menu.panel.find_children("Slider_*", "HSlider", true, false)
	ctx.check("fight menu %s: three volume sliders (master / music / effects)" % label, sliders.size() == 3)
	var music: HSlider = menu.panel.find_child("Slider_music", true, false)
	music.value = 0.4
	ctx.check("fight menu %s: the music slider writes audio_options" % label, is_equal_approx(AudioOptions.value("music"), 0.4))
	menu.close()
	AudioOptions.reload_settings()
	ctx.check("fight menu %s: the gear is back after closing" % label, menu.gear.visible)
	ctx.check("fight menu %s: closing saves the volume" % label, is_equal_approx(AudioOptions.value("music"), 0.4))
	AudioOptions.set_value("music", 1.0)
	menu.open()
	await _frames(ctx, 2)
	var board: Control = menu.panel.find_child("Board", true, false)
	var b: Rect2 = board.get_global_rect()
	ctx.check("fight menu %s: the board fits on screen (%s in %s)" % [label, b, area], b.position.x >= -0.5 and b.position.y >= -0.5 and b.end.x <= area.x + 0.5 and b.end.y <= area.y + 0.5)
	var real: float = 390.0 / 720.0 if phone else 1.0
	var buttons: Array = menu.panel.find_children("*", "Button", true, false).filter(func(x) -> bool: return x.visible)
	var small: Array = buttons.filter(func(x) -> bool: return x.size.y * real < 26.0)
	ctx.check("fight menu %s: every button is >= 26 real px tall (%d small)" % [label, small.size()], small.is_empty())
	var retreat: Button = menu.panel.find_child("Retreat", true, false)
	var note: Label = menu.panel.find_child("RetreatNote", true, false)
	ctx.check("fight menu %s: between stages Retreat is offered with its cost" % label, retreat != null and not retreat.disabled and note.text == CardTokens.t("fm_cost_abandon"))
	retreat.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("fight menu %s: Retreat first asks (nothing sent yet)" % label, j.state == Journey.CHOOSING and menu.panel.find_child("ConfirmRetreat", true, false) != null)
	(menu.panel.find_child("CancelRetreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 2)
	ctx.check("fight menu %s: Keep fighting backs out" % label, menu.panel.find_child("ConfirmRetreat", true, false) == null and j.state == Journey.CHOOSING)
	(menu.panel.find_child("Retreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 2)
	(menu.panel.find_child("ConfirmRetreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 2)
	ctx.check("fight menu %s: confirm sends journey_abandon offline and goes to the summary" % label, j.state == Journey.ABANDONED and went[0] and not menu.is_open())
	j.state = Journey.IN_STAGE
	j.current = {"stage": 1, "kind": "combat", "map": ""}
	menu.open()
	await _frames(ctx, 2)
	retreat = menu.panel.find_child("Retreat", true, false)
	ctx.check("fight menu %s: mid-fight the button is disabled and says why" % label, retreat.disabled and (menu.panel.find_child("RetreatNote", true, false) as Label).text == CardTokens.t("fm_no_mid_fight"))
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	ctx.check("fight menu %s: Esc closes it" % label, not menu.is_open())
	menu.queue_free()
	hud.queue_free()
	await _frames(ctx, 1)


func _online_panel(ctx) -> void:
	var f := F.make(13)
	var j = f["journey"]
	j.completed = j.first_camp - 1
	j.choose(0)
	var room := FakeRoom.new()
	room.journey = j
	var menu = Menu.new()
	menu.session = room
	var went := [false]
	menu.go_summary = func() -> void: went[0] = true
	ctx.root.add_child(menu)
	await _frames(ctx, 1)
	menu.open()
	await _frames(ctx, 1)
	(menu.panel.find_child("Retreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 1)
	(menu.panel.find_child("ConfirmRetreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 1)
	ctx.check("fight menu online: confirm sends journey_retreat to the room (camp)", room.sent == [{"type": "journey_retreat"}])
	ctx.check("fight menu online: it waits for the server (no scene change yet)", not went[0])
	room.answer({"ok": false, "error": "not_available_here"})
	await _frames(ctx, 1)
	ctx.check("fight menu online: a refusal is shown and nothing changes", not went[0] and menu.is_open() and (menu._status.text as String).begins_with(CardTokens.t("fm_failed").get_slice("%", 0)))
	(menu.panel.find_child("Retreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 1)
	(menu.panel.find_child("ConfirmRetreat", true, false) as Button).pressed.emit()
	await _frames(ctx, 1)
	room.answer({"ok": true})
	await _frames(ctx, 1)
	ctx.check("fight menu online: an accepted retreat goes to the summary", went[0] and not menu.is_open())
	room.leader = false
	room.players = 2
	menu.open()
	await _frames(ctx, 1)
	ctx.check("fight menu online: a non-leader in a party sees it disabled", (menu.panel.find_child("Retreat", true, false) as Button).disabled)
	menu.close()
	menu.queue_free()
	await _frames(ctx, 1)
