extends Node
## Autoload: remembers what the player picked at the campfire and switches between scenes.
## This is app/client state (menus and navigation), not game rules.
## It also holds the player's profile (stash, worn gear, camp level) for this session. Until the
## server saves players, a new profile is made when the game starts and is lost when it closes.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


enum Mode { PVE, PVP }

const CampDataLoader := preload("res://logic/camp_data_loader.gd")
const ItemRulesLoader := preload("res://logic/item_rules_loader.gd")
const LootDataLoader := preload("res://logic/loot_data_loader.gd")
const LocalSession := preload("res://client/session/local_session.gd")
var session
## Auto-battler (Boss 2026-11-10): in a fight the squad fights by itself; no manual move/attack input.
var auto_battle := true
## How each squad member looks and fights (Boss 2026-11-10: the classes of test05/studio): class file
## (data/classes), hair file letter and Silver Silk. Fighter 1 first. Env ZORX_SQUAD overrides the classes
## (comma list, e.g. "greatsword,longbow,magic").
## The squad of the next fight, from the player's class cards (logic/card_deck.gd): one look per fighter.
func squad_looks() -> Array:
	var deck: Dictionary = profile.card_deck if profile != null else preload("res://logic/card_deck.gd").initial()
	return preload("res://logic/card_deck.gd").squad_looks(deck)
var squad_size := 3  ## fighters per round in the auto-battler (Boss 2026-11-10): the player plus guests 2..N
var remote_session
var party_invite := ""
var account_session
var online_error := ""
var _solo_connecting := false
var _solo_generation := 0
var _solo_started_at := 0
var solo_phase := ""
var last_room_open_failure:Dictionary={}
var _refreshing_account := false
# Read-only compatibility for already compiled camp UI; cannot activate retired modes.
var local_perf_test: bool:
	get: return false
var real_room_probe: bool:
	get: return false
var replay_probe: bool:
	get: return false
var _exiting_diagnostic := false
const CombatDataLoader := preload("res://logic/combat_data_loader.gd")
const Journey := preload("res://logic/journey.gd")
const JourneyData := preload("res://logic/journey_data.gd")
const MapLoader := preload("res://logic/map_loader.gd")

const CARD_DECK_SCENE := "res://scenes/card_deck_screen.tscn"
## The home screen since Boss 2026-12-15: the walkable Sky Island hub (client/hub_home.gd), which embeds the card deck
## screen as "My Cards" and opens its panels from the buildings. Every way home (boot, back from a fight) lands here.
const HOME_SCENE := "res://scenes/hub_home.tscn"
const STAGE_SCENE := "res://scenes/stage.tscn"
const JOURNEY_SCENE := "res://scenes/journey.tscn"
const DEFAULT_JOURNEY := "ink_road"
const WorldZones := preload("res://logic/world_zones.gd")
const WAVE_JOURNEY := "goblin_waves"  ## what the default journey becomes in the auto-battler: one fight, 12 waves
const DEFAULT_MAP := "goblin_base_gate"

var mode: Mode = Mode.PVE
var selected_map_id := DEFAULT_MAP
var selected_zone := ""  ## world-map pick (zone id) FIGHT starts; per session, empty = the furthest open zone

var item_rules  ## the equipment rules (data/items/rules.json)
var camp_data  ## the camp rules (data/camp/camp.json)
var loot_data  ## the monster drop tables (data/loot/loot.json)
var profile  ## the player's stash, worn gear and camp (null until ensure_profile())
var last_trip := {}  ## what the last trip brought back to camp (for the camp screen)
## What the current / last journey picked up, for the end-of-run summary (display only; the bag itself is the rule):
## {"items": [{"item_id", "tier", "slot"}], "gold": int, "materials": {id: count}, "wave": wave reached}.
var run_loot := {}
var journey  ## the PvE journey being played (logic/journey.gd), null when none
## Where the Summoner stood on the Sky Island hub when the player left it (client/hub_home.gd, Boss 2026-12-15):
## {"position": Vector3, "facing": Vector2}; {} = the dock spawn. Client session only (not saved, not sent).
var hub_spot := {}
## Shot tools set this so the once-per-session Banner Press note never covers a frame. Players leave it false.
var skip_banner_press := false


## The mode's name as written in map files ("pve" / "pvp").
func mode_key(of_mode: Mode = mode) -> String:
	return "pve" if of_mode == Mode.PVE else "pvp"


## Loads the rule data and makes the player's profile if there is none yet. Returns false (and
## leaves `profile` null) if the data is broken.
func ensure_profile() -> bool:
	if profile != null:
		return true
	item_rules = ItemRulesLoader.load_default()
	if not item_rules.is_valid():
		push_error("item rules are invalid: %s" % [item_rules.errors])
		return false
	camp_data = CampDataLoader.load_default(item_rules.tiers.size())
	loot_data = LootDataLoader.load_default(camp_data.materials.keys(), item_rules.tiers.size())
	if not camp_data.is_valid() or not loot_data.is_valid():
		push_error("camp or loot data are invalid: %s %s" % [camp_data.errors, loot_data.errors])
		return false
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	session = LocalSession.new(null, item_rules, camp_data, loot_data)
	session.create_profile(rng, TEST_KIT)
	profile = session.profile
	return true


func start_stage(new_mode: Mode, map_id: String) -> void:
	if account_session != null:
		if new_mode == Mode.PVE and not _solo_connecting:
			_solo_connecting = true
			_start_solo.call_deferred(map_id)
		else: online_error = "PvP ยังไม่เปิดให้บริการ"
		return
	mode = new_mode
	selected_map_id = map_id
	get_tree().change_scene_to_file(STAGE_SCENE)


## Home (Boss 2026-12-15: the Sky Island hub; before, the Class Card screen of 2026-11-11). The name stays for its callers.
func go_card_deck() -> void:
	if remote_session != null and remote_session.admission.get("diagnostic",false):
		if not _exiting_diagnostic: _exit_diagnostic.call_deferred()
		return
	if remote_session != null:
		if not remote_session.can_return_to_hub(): return
		stop_online_room()
	if session != null:
		session.enter_camp()
	get_tree().change_scene_to_file(HOME_SCENE)


## Starts a 12-stage journey (data/journeys/<id>.json) with a fresh run bag and opens the path screen.
## `seed` 0 = a random journey. Returns false if the data is broken.
## The journey FIGHT starts: the zone picked on the world map (an open one), else the furthest open zone, else goblin.
func fight_journey() -> String:
	var pick := selected_zone
	if pick.is_empty() and profile != null:
		pick = str(WorldZones.current_zone(profile).get("id", ""))
	var id := WorldZones.start_journey_for(profile, pick)
	return id if not id.is_empty() else WAVE_JOURNEY


func start_journey(journey_id: String = DEFAULT_JOURNEY, seed: int = 0) -> bool:
	if account_session != null:
		# squad rooms host any zone wave journey (server/rooms/manager.gd authorises it per profile); ink_road maps to the default
		if _solo_connecting: return false
		if journey_id == DEFAULT_JOURNEY: journey_id = WAVE_JOURNEY
		if journey_id != WAVE_JOURNEY and preload("res://logic/world_zones.gd").zone_of_journey(journey_id).is_empty(): return false
		if preload("res://logic/world_zones.gd").journey_problem(profile, journey_id) != "": return false  # the server re-checks
		_solo_connecting = true
		_start_solo.call_deferred("", journey_id)
		return true
	if not ensure_profile():
		return false
	if auto_battle and journey_id == DEFAULT_JOURNEY:
		journey_id = WAVE_JOURNEY
	if preload("res://logic/world_zones.gd").journey_problem(profile, journey_id) != "":
		return false  # offline authority: a locked zone's journey never starts
	var combat = CombatDataLoader.load_default()
	var data = JourneyData.load_by_id(journey_id, combat.enemies.keys())
	if not data.is_valid():
		push_error("journey data is invalid: %s" % [data.errors])
		return false
	if seed == 0:
		seed = randi()
	run_loot = {"items": [], "gold": 0, "materials": {}, "wave": 1}
	mode = Mode.PVE
	var guests := {}
	var squad_cards: Array = []
	if auto_battle:
		# The squad is the player's own class cards, each with its own gear and skill build (Boss 2026-11-11).
		squad_cards = squad_looks().slice(0, squad_size).map(func(slot): return str(slot.get("class", "")))
	elif OS.get_cmdline_user_args().has("--coop-debug=2"):
		var guest_rng := RandomNumberGenerator.new()
		guest_rng.seed = seed + 2
		guests[2] = preload("res://logic/profile.gd").new_player(item_rules, camp_data, guest_rng)
	var fight_session = get_session()
	if "squad_classes" in fight_session:  # only the local session runs the auto-battler
		fight_session.squad_classes = squad_cards
		fight_session.start_journey(data, combat.weapon_ids, seed, guests, squad_cards)
	else:
		fight_session.start_journey(data, combat.weapon_ids, seed, guests)
	journey = session.journey
	# Stage 1 is always one plain fight: go straight in (the route screen had a single button there).
	# Between stages the exit portals choose; the route screen stays for the end summary and as a fallback.
	var first: Array = journey.choices()
	if first.size() == 1 and ["combat", "challenge", "boss"].has(str(first[0]["kind"])):
		enter_journey_choice(0)
	else:
		go_journey()
	return true


func go_journey() -> void:
	get_tree().change_scene_to_file(JOURNEY_SCENE)


## Plays the journey's chosen fight on its map (or a camp on its rest map).
func play_journey_stage() -> void:
	start_stage(Mode.PVE, journey_map_id(journey.current))


## Takes upcoming choice `index` of the journey (an exit portal or the route screen) and goes there:
## a fight or a camp loads its map; a treasure opens where the player stands (the caller shows it).
## Returns the chosen node ({} if the pick was not allowed).
func enter_journey_choice(index: int) -> Dictionary:
	if remote_session != null:
		remote_session.command({"type": "journey_choose", "index": index})
		return {}
	if journey == null:
		return {}
	var node: Dictionary = get_session().command({"type": "journey_choose", "index": index}).get("result", {})
	if node.is_empty():
		return {}
	if journey.state == Journey.IN_STAGE or journey.is_at_camp():
		play_journey_stage()
	return node


## The map a journey node is played on. A missing or broken map falls back: a camp to the first fight
## map (the stage shows it without monsters), a fight to the first valid map of the journey's lists.
func journey_map_id(node: Dictionary) -> String:
	var wanted := str(node.get("map", ""))
	if not wanted.is_empty() and MapLoader.load_by_id(wanted).is_valid():
		return wanted
	var fallbacks: Array = []
	if journey != null:
		fallbacks.append_array(journey.data.combat_maps)
		fallbacks.append(journey.data.boss_map)
	for map_id in fallbacks:
		if MapLoader.load_by_id(str(map_id)).is_valid():
			return str(map_id)
	return wanted


## Adds a pick-up to run_loot (the summary's list): a "loot" event or a treasure / challenge reward. `items` are
## summaries ({"item_id", "tier", "slot"}) or Item objects.
func note_run_loot(gold: int, materials: Dictionary, items: Array, card: String = "") -> void:
	# (stage_view may have written only "wave" into an empty run_loot first: fill the missing keys)
	var blank := {"items": [], "gold": 0, "materials": {}, "wave": 1}
	for key in blank:
		if not run_loot.has(key): run_loot[key] = blank[key]
	# Display ledger only; the simulation already granted the card into the profile.
	if not card.is_empty() and preload("res://logic/boss_cards.gd").entries_all().has(card):
		if not run_loot.has("cards"): run_loot["cards"] = {}
		run_loot["cards"][card] = int(run_loot["cards"].get(card, 0)) + 1
	run_loot["gold"] = int(run_loot["gold"]) + gold
	for id in materials:
		run_loot["materials"][id] = int(run_loot["materials"].get(id, 0)) + int(materials[id])
	for item in items:
		if item is Dictionary:
			run_loot["items"].append({"item_id": str(item.get("item_id", "")), "tier": int(item.get("tier", 0)), "slot": str(item.get("slot", ""))})
		elif item != null:
			run_loot["items"].append({"item_id": str(item.item_id), "tier": int(item.tier), "slot": str(item.slot)})


## Ends the journey and goes back to the campfire. A won journey brings the bag home.
func end_journey() -> void:
	if remote_session != null:
		if not remote_session.can_return_to_hub(): return
		stop_online_room()
		go_card_deck()
		return
	if journey != null and journey.state == Journey.WON:
		last_trip = get_session().command({"type": "journey_finish"}).get("result", {})
	journey = null
	go_card_deck()


## Boss test kit (2026-10-06, every armor / clothing piece too since 2026-10-15): one of every
## catalog item (everything that has a model) waits in the camp stash, to try every outfit; the
## stash grows to fit it (client/test_kit.gd). The weapon swap key is gone; equip from the stash
## instead. TURN OFF BEFORE RELEASE.
const TEST_KIT := true


## Reuse the authority across hub, creator, camp and each stage of the Journey.
func get_session():
	if remote_session != null and remote_session.ready: return remote_session
	if account_session != null: return account_session
	if not ensure_profile():
		return null
	if session == null or session.profile != profile or session.rules != item_rules or session.camp != camp_data:
		session = LocalSession.new(profile, item_rules, camp_data, loot_data)
	session.journey = journey
	if journey != null:
		session.run = journey.run
	return session


func _physics_process(_delta: float) -> void:
	if remote_session!=null:
		remote_session.physics_begin()
		if remote_session.ready:
			profile=remote_session.profile;journey=remote_session.journey

func _process(delta: float) -> void:
	if remote_session!=null and not remote_session.ready and remote_session._terminal:
		online_error=preload("res://client/online/online_text.gd").message(remote_session.error)
		# The room worker refuses a zone the server profile has not unlocked by closing the socket (no reason travels on
		# the netfox transport); the rejoin then finds the room closed. Say what is likely wrong instead of "room closed".
		if remote_session.error == "room_expired" and not _solo_journey.is_empty() and _solo_journey != WAVE_JOURNEY:
			online_error=preload("res://client/card_tokens.gd").t("zone_zone_locked")
		cancel_pending_solo(false)
	if _solo_started_at>0 and Time.get_ticks_msec()-_solo_started_at>15000 and (_solo_connecting or (remote_session!=null and not remote_session.ready)):
		online_error="เปิดห้องไม่สำเร็จภายใน 15 วินาที กดออกเดินทางเพื่อลองใหม่"
		cancel_pending_solo(false)
	if remote_session != null:
		remote_session.poll(delta)
		if remote_session.ready:
			profile = remote_session.profile
			journey = remote_session.journey

func attach_online_room(service, ticket: Dictionary):
	if not ensure_profile(): return null
	if account_session == null: return null
	var session_script = load("res://client/session/netfox_session.gd")
	remote_session = session_script.new(null, item_rules, camp_data, loot_data)
	remote_session.card_source = account_session.profile  # the room snapshot carries no cards (online_session.card_source)
	remote_session.party_left.connect(_online_party_left)
	remote_session.state_ready.connect(_online_stage_ready)
	remote_session.stage_changed.connect(_online_stage_ready)
	if not remote_session.connect_room(service, ticket):
		remote_session = null; return null
	run_loot = {"items": [], "gold": 0, "materials": {}, "wave": 1}
	return remote_session

func _online_stage_ready() -> void:
	if remote_session == null: return
	profile = remote_session.profile; session = remote_session; journey = remote_session.journey
	selected_map_id = str(remote_session.server_state.meta.map); mode = Mode.PVE
	get_tree().call_deferred("change_scene_to_file", STAGE_SCENE)

func stop_online_room() -> void:
	if remote_session == null: return
	remote_session.enter_camp()
	remote_session = null; journey = null; party_invite = ""
	profile = account_session.profile if account_session != null else null
	session = account_session
	_refresh_account.call_deferred()

func _online_party_left() -> void:
	stop_online_room()
	get_tree().call_deferred("change_scene_to_file", HOME_SCENE)


## Title entry loads the sole account profile. No local inventory is uploaded.
func connect_account_profile() -> bool:
	var account = get_node("/root/Online")
	if account.status != account.Status.AUTHENTICATED:
		await account.connect_account()
	if account.status != account.Status.AUTHENTICATED:
		online_error = "ต้องเชื่อมต่ออินเทอร์เน็ตเพื่อเข้าเกม"
		return false
	item_rules = ItemRulesLoader.load_default()
	camp_data = CampDataLoader.load_default(item_rules.tiers.size())
	loot_data = LootDataLoader.load_default(camp_data.materials.keys(), item_rules.tiers.size())
	var candidate = preload("res://client/session/account_session.gd").new(null, item_rules, camp_data, loot_data)
	candidate.account = account
	var result: Dictionary = await candidate.refresh_account()
	if not result.get("ok", false):
		online_error = "โหลดตัวละครจากเซิร์ฟเวอร์ไม่ได้ กรุณาลองใหม่"
		return false
	account_session = candidate
	session = candidate; profile = candidate.profile; journey = null
	online_error = ""
	await ensure_online_name(account)
	return true


## Since boot goes straight to the hub (no title/creator), a new account has no character name, and the
## server refuses every fight with character_required. Give it a generated one ("Hero 1234"; Boss can add a
## rename later). An account that already has a name keeps it. Failure is not fatal: the fight retries it.
func ensure_online_name(account) -> bool:
	var names = preload("res://client/online/name_client.gd").new()
	var current: Dictionary = await names.get_name(account)
	if current.get("ok", false) and not str(current.get("name", "")).is_empty():
		return true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for attempt in 6:
		var result: Dictionary = await names.claim(account, "Hero %d" % rng.randi_range(1000, 999999))
		if result.get("ok", false):
			print("online account: name assigned")
			return true
		if str(result.get("error", "")) not in ["name_taken", "conflict"]:
			push_warning("online name claim failed: %s" % result.get("error", ""))
			return false
	return false

func _refresh_account() -> void:
	if account_session == null or _refreshing_account: return
	_refreshing_account = true
	var result: Dictionary = await account_session.refresh_account()
	_refreshing_account = false
	if result.get("ok", false):
		profile = account_session.profile
		# Staging 2026-11-15: back from an online fight the hub kept the old gold; redraw it from the fresh profile.
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("_sync_from_profile_if_wired"):
			scene._sync_from_profile_if_wired()
			# The hub's tutorial read the profile before this refresh: a fight that unlocked Magic (wave 12) must
			# start the unlock ceremony now, not on the next reload (staging 2026-11-15).
			var driver = scene.get("tutorial")
			if driver != null and is_instance_valid(driver) and driver.current() != driver.step:
				driver.refresh()
	else: online_error = "ยังโหลดข้อมูลล่าสุดไม่ได้ กรุณาเชื่อมต่อใหม่"

var _solo_journey := ""  ## the zone journey the pending solo room asked for ("" = default goblin)

func _start_solo(farm_map: String = "", journey_id: String = "") -> void:
	_solo_journey = journey_id
	_solo_generation+=1
	var request_generation:=_solo_generation
	_solo_started_at=Time.get_ticks_msec()
	solo_phase="ขอเปิดห้อง"
	_solo_connecting = true
	online_error = ""
	var account = get_node("/root/Online")
	var rooms = preload("res://client/online/room_client.gd").new()
	var result: Dictionary = await rooms.create(account, 1, false, farm_map, false, "", "", journey_id)
	if not _solo_current(request_generation,result,account):return
	if result.get("error")=="in_match":
		solo_phase="ปลดห้องทดลองเก่า"
		var released:Dictionary=await rooms.cancel_diagnostic(account)
		if request_generation!=_solo_generation:return
		if released.get("ok",false):
			solo_phase="ขอเปิดห้องใหม่"
			result=await rooms.create(account,1,false,farm_map,false,"","",journey_id)
			if not _solo_current(request_generation,result,account):return
	if not result.get("ok", false) and result.get("error") == "in_match":
		result = await rooms.resume(account)
		if not _solo_current(request_generation,result,account):return
	if not result.get("ok", false):
		var code := str(result.get("error", "unavailable"))
		online_error = preload("res://client/card_tokens.gd").t("zone_" + code) if code in ["zone_locked", "invalid_journey"] else "เริ่ม Journey ไม่ได้: " + code
	elif attach_online_room(account, result) == null:
		online_error = "เชื่อมต่อห้องไม่ได้ กรุณาลองกลับห้องเดิม"
	_solo_connecting = false
	solo_phase="รอสถานะเริ่มต้นจาก Room Worker" if remote_session!=null and not remote_session.ready else ""
	if remote_session==null:_solo_started_at=0


## Private stage preview uses authenticated server admission, never a local-only stage.
func can_preview_mummy() -> bool:
	var account = get_node_or_null("/root/Online")
	return account_session != null and account != null and account.session != null and account.session.user_id == "76f7165a-18c4-4300-9c0d-9996173c6ae9"

func start_mummy_preview() -> void:
	if not can_preview_mummy() or _solo_connecting: return
	_solo_connecting = true
	_start_solo.call_deferred("mummy_ascent")


func _exit_diagnostic() -> void:
	if remote_session==null or not remote_session.admission.get("diagnostic",false):return
	_exiting_diagnostic=true
	var rooms=preload("res://client/online/room_client.gd").new()
	var result:Dictionary=await rooms.cancel(get_node("/root/Online"),remote_session.admission.room)
	_exiting_diagnostic=false
	if not result.get("ok",false):
		online_error="ปิดห้องทดลองไม่สำเร็จ ลองกดออกอีกครั้ง"
		return
	stop_online_room()
	get_tree().change_scene_to_file(HOME_SCENE)


func _solo_current(generation: int,result: Dictionary,account) -> bool:
	if generation==_solo_generation:return true
	if result.get("ok",false) and result.has("room"):_cancel_stale_room.call_deferred(account,str(result.room))
	return false

func _cancel_stale_room(account,room: String) -> void:
	await preload("res://client/online/room_client.gd").new().cancel(account,room)

func cancel_pending_solo(show_message: bool = true) -> void:
	_solo_generation+=1;_solo_connecting=false;_solo_started_at=0;solo_phase=""
	if remote_session!=null and not remote_session.ready:
		var old=remote_session
		last_room_open_failure={"session":old.debug_metrics(),"close_history":old.close_history.duplicate(true)}
		remote_session=null;old.enter_camp()
		if old.admission.get("diagnostic",false):_cancel_stale_room.call_deferred(old.account,str(old.admission.room))
		session=account_session
	if show_message:online_error="ยกเลิกการเปิดห้องแล้ว กดออกเดินทางเพื่อลองใหม่"

