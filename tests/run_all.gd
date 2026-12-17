extends SceneTree
## Runs every test file and exits non-zero if any check fails.
##   godot --headless --path <project folder> --script res://tests/run_all.gd
## EXTENDING: write tests/test_<name>.gd with `func run(ctx)`, call ctx.check("what", condition),
## then add the file to TEST_FILES.

const TEST_FILES := [
	"res://tests/test_hub_sky.gd",
	"res://tests/test_hub_home.gd",
	"res://tests/test_hub_gacha.gd",
	"res://tests/test_hub_card_orbit.gd",
	"res://tests/test_hub_camera.gd",
	"res://tests/test_summon_intro.gd",
	"res://tests/test_hub_presence.gd",
	"res://tests/test_hub_town_self.gd",
	"res://tests/test_hub_remote_lod.gd",
	"res://tests/test_boss_cards.gd",
	"res://tests/test_beta_cleanup.gd",
	"res://tests/test_diamond_reset.gd",
	"res://tests/test_gacha.gd",
	"res://tests/test_summoner_look.gd",
	"res://tests/test_asset_size.gd",
	"res://tests/test_snapshot_cache.gd",
	"res://tests/test_battle_card_looks.gd",
	"res://tests/test_feedback_panel.gd",
	"res://tests/test_fight_menu.gd",
	"res://tests/test_party_online.gd",
	"res://tests/test_netcode.gd",
	"res://tests/test_skill_net.gd",
	"res://tests/test_profile_diff.gd",
	"res://tests/test_profile_patch.gd",
	"res://tests/test_entity_prune.gd",
	"res://tests/test_room_worker.gd",
	"res://tests/test_online_profiles.gd",
	"res://tests/test_online_names.gd",
	"res://tests/test_online_login.gd",
	"res://tests/test_coop.gd",
	"res://tests/test_auto_pilot.gd",
	"res://tests/test_autopilot_survival.gd",
	"res://tests/test_card_pin.gd",
	"res://tests/test_corpse_clear.gd",
	"res://tests/test_card_deck.gd",
	"res://tests/test_card_build.gd",
	"res://tests/test_build_ui.gd",
	"res://tests/test_card_stats.gd",
	"res://tests/test_old_save_migration.gd",
	"res://tests/test_old_systems_removed.gd",
	"res://tests/test_tutorial_unlocks.gd",
	"res://tests/test_tutorial_ui.gd",
	"res://tests/test_event_stream.gd",
	"res://tests/test_world_zones.gd",
	"res://tests/test_zone_quests.gd",
	"res://tests/test_main_daily_quests.gd",
	"res://tests/test_worldmap_start.gd",
	"res://tests/test_hub_quest_tracker.gd",
	"res://tests/test_hub_card_level.gd",
	"res://tests/test_hub_quests_panel.gd",
	"res://tests/test_mummy_pyramid.gd",
	"res://tests/test_orc_camp.gd",
	"res://tests/test_elder_grove.gd",
	"res://tests/test_orc_zone.gd",
	"res://tests/test_elder_zone.gd",
	"res://tests/test_orc_dusk.gd",
	"res://tests/test_boss_loot.gd",
	"res://tests/test_boss_weapons.gd",
	"res://tests/test_boss_procs.gd",
	"res://tests/test_squad_zone_rooms.gd",
	"res://tests/test_tier_up.gd",
	"res://tests/test_gear_purge.gd",
	"res://tests/test_loot_settle.gd",
	"res://tests/test_loot_coverage.gd",
	"res://tests/test_localstack_fixtures.gd",
	"res://tests/test_card_progress.gd",
	"res://tests/test_class_skills.gd",
	"res://tests/test_build_damage.gd",
	"res://tests/test_build_skills.gd",
	"res://tests/test_build_data.gd",
	"res://tests/test_build_balance.gd",
	"res://tests/test_item_slots.gd",
	"res://tests/test_build_tree.gd",
	"res://tests/test_build_sim.gd",
	"res://tests/test_build_plan.gd",
	"res://tests/test_build_fight.gd",
	"res://tests/test_build_skill_anims.gd",
	"res://tests/test_weapon_motion_sets.gd",
	"res://tests/test_portrait_idle.gd",
	"res://tests/test_portrait_weapon_size.gd",
	"res://tests/test_popup_style.gd",
	"res://tests/test_fight_text.gd",
	"res://tests/test_damage_numbers.gd",
	"res://tests/test_fight_hud_layout.gd",
	"res://tests/test_card_pin_ui.gd",
	"res://tests/test_card_pin_online.gd",
	"res://tests/test_language_setting.gd",
	"res://tests/test_skill_point_choice.gd",
	"res://tests/test_material_counter.gd",
	"res://tests/test_card_gear.gd",
	"res://tests/test_starter_kit.gd",
	"res://tests/test_gear_levels.gd",
	"res://tests/test_race_gear_v2.gd",
	"res://tests/test_race_gear_lv15_look.gd",
	"res://tests/test_race_weapons_lv15.gd",
	"res://tests/test_item_look_by_race.gd",
	"res://tests/test_race_weapon_swap.gd",
	"res://tests/test_legacy_items.gd",
	"res://tests/test_squad_gear.gd",
	"res://tests/test_loot_by_squad.gd",
	"res://tests/test_relics_removed.gd",
	"res://tests/test_offhand_slot.gd",
	"res://tests/test_local_session.gd",
	"res://tests/test_session_architecture.gd",
	"res://tests/test_serialization.gd",
	"res://tests/test_commands.gd",
	"res://tests/test_repair.gd",
	"res://tests/test_wear_run_cap.gd",
	"res://tests/test_sim_restore.gd",
	"res://tests/test_determinism.gd",
	"res://tests/test_input_codec.gd",
	"res://tests/test_architecture.gd",
	"res://tests/test_movement.gd",
	"res://tests/test_map_data.gd",
	"res://tests/test_goblin_stages.gd",
	"res://tests/test_goblin_base_render_budget.gd",
	"res://tests/test_draw_style.gd",
	"res://tests/test_phone_graphics.gd",
	"res://tests/test_frame_cap.gd",
	"res://tests/test_screen_sharpness.gd",
	"res://tests/test_auto_quality.gd",
	"res://tests/test_monster_mesh_merge.gd",
	"res://tests/test_echo_timing.gd",
	"res://tests/test_lv15_metal_glint.gd",
	"res://tests/test_settings_panel.gd",
	"res://tests/test_items.gd",
	"res://tests/test_item_catalog.gd",
	"res://tests/test_combat.gd",
	"res://tests/test_effects.gd",
	"res://tests/test_status_resist_groups.gd",
	"res://tests/test_monster_rig.gd",
	"res://tests/test_monsters.gd",
	"res://tests/test_projectiles.gd",
	"res://tests/test_vfx.gd",
	"res://tests/test_ink_vfx.gd",
	"res://tests/test_ink_swing.gd",
	"res://tests/test_perf_budget.gd",
	"res://tests/test_vfx_violence.gd",
	"res://tests/test_vfx_tiers.gd",
	"res://tests/test_vfx_orc_boss.gd",
	"res://tests/test_screen_flash_ramp.gd",
	"res://tests/test_fight_vfx_anchor.gd",
	"res://tests/test_high_wizard.gd",
	"res://tests/test_boss_tempo.gd",
	"res://tests/test_status_vfx.gd",
	"res://tests/test_camera.gd",
	"res://tests/test_character_model.gd",
	"res://tests/test_animation.gd",
	"res://tests/test_ink_style.gd",
	"res://tests/test_cosmetics.gd",
	"res://tests/test_hud.gd",
	"res://tests/test_squad_stamina.gd",
	"res://tests/test_enemy_bars.gd",
	"res://tests/test_title.gd",
	"res://tests/test_audio.gd",
	"res://tests/test_audio_web_unlock.gd",
	"res://tests/test_journey.gd",
	"res://tests/test_exit_portals.gd",
	"res://tests/test_pack_loader.gd",
	"res://tests/test_ui_import_budget.gd",
	"res://tests/test_ui_tokens.gd",
	"res://tests/test_ui_fixes_1117.gd",
	"res://tests/test_equip_sell_fixes_1117.gd",
	"res://tests/test_bulk_sell_1122.gd",
	"res://tests/test_fonts.gd",
	"res://tests/test_title_backdrop.gd",
]

var passed := 0
var failed := 0


func check(name: String, condition: bool) -> void:
	if condition:
		passed += 1
		print("  PASS  " + name)
	else:
		failed += 1
		print("  FAIL  " + name)


## The device-local settings files (graphics, slow-device verdict, language) live in TEST_DIR during the run, so the
## suite never reads or writes this machine's own user:// files (QA 2026-12-12: 3 failures came from a saved
## graphics.cfg / device_speed.cfg) and every run starts from the defaults. The folder is emptied before and after.
const TEST_DIR := "user://test_tmp"
const Options := preload("res://client/graphics_options.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")
const Language := preload("res://client/language_options.gd")


static func use_test_files() -> void:
	_clear_test_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	Options.PATH = TEST_DIR + "/graphics.cfg"
	DrawStyle.DEVICE_PATH = TEST_DIR + "/device_speed.cfg"
	Language.PATH = TEST_DIR + "/language.cfg"
	Options.reload_settings()
	Options.set_slow(false)
	Language.reload_settings()
	DrawStyle._decided = false
	DrawStyle.slow_device = false


static func _clear_test_dir() -> void:
	var dir := DirAccess.open(TEST_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))


func _initialize() -> void:
	await process_frame  # let the autoloads and the tree finish starting
	use_test_files()
	for path in TEST_FILES:
		print("--- ", path.get_file())
		var script = load(path)
		if script == null or not script.can_instantiate():
			check("%s loads (it has a script error; see the messages above)" % path.get_file(), false)
			continue
		var test = script.new()
		await test.run(self)
	print("passed=%d failed=%d" % [passed, failed])
	_clear_test_dir()
	var audio := root.get_node_or_null("Audio")
	if audio != null:
		audio.release_all()  # (as closing the window does: no sounds left held at exit)
		await create_timer(0.3).timeout  # (the audio thread lets go of stopped playbacks a moment later)
	quit(1 if failed > 0 else 0)
