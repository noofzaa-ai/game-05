# Audio credits and sources

Every sound in `audio/` is either synthesized by our own scripts or rendered from CC0 samples.
No audio from any other game (including the reference games) is used.

| Folder / files | How it was made | Source | Licence |
|---|---|---|---|
| `audio/sfx/*.ogg` (all) | Synthesized from scratch (numpy/scipy) by `tools/audio/make_sfx.py` + `tools/audio/dsp.py` | zorx team | Our own work |
| `audio/ambience/*.ogg` (ink garden, shrine, campfire) | Synthesized from scratch by `tools/audio/make_ambience.py` | zorx team | Our own work |
| `audio/music/*.ogg` (hub waltz, stage march, stingers) | Original compositions (note lists in `tools/audio/make_music.py`) rendered with `tools/audio/sampler.py` | Instrument samples: VSCO 2 Community Edition by Versilian Studios, https://github.com/sgossner/VSCO-2-CE | Samples: CC0 1.0 (copy in `audio_source/vsco2/LICENSE.txt`). Compositions: our own work |

The raw VSCO 2 samples are NOT shipped: `tools/audio/fetch_vsco2.py` downloads the subset we use
to `audio_source/vsco2/` (which has a `.gdignore`); only the rendered `.ogg` files ship.

Music direction (Boss, GDD "เสียงและดนตรี"): bright fantasy orchestra in the spirit of classic MMO
towns and fields, but entirely our own. No melody, chord loop, hook or arrangement was taken from
any reference game.

Regenerate everything:

    python tools/audio/make_sfx.py
    python tools/audio/fetch_vsco2.py   # once
    python tools/audio/make_music.py
    python tools/audio/make_ambience.py

## Orc zone boss fight + combo sting (2026-11-28)

| File | How it was made | Source | Licence | Author |
|---|---|---|---|---|
| `audio/sfx/orc_axe_hit_1..3.ogg` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_orc_boss.py`; synthesized originals kept in `tools/audio/make_boss.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/boss_slam.ogg`, `boss_windup.ogg`, `boss_shield.ogg`, `warlock_roar.ogg` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_orc_boss.py`; synthesized originals kept in `tools/audio/make_boss.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/combo_sting.ogg` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_orc_boss.py`; synthesized originals kept in `tools/audio/make_boss.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/hit_light_1..3`, `hit_heavy_1..3`, `hit_crit_1..2`, `hit_slice`, `hit_pierce`, `hit_crush` (.ogg, generic hits; now used for monster hits on players, magic, crits) | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_hero_hits.py`; synthesized originals in `tools/audio/make_sfx.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/hit_{blade,pierce,blunt}_{light,heavy}_*`, `swing_{blade,greatsword,dagger,spear,hammer,fists,bow,magic}_light_1..3` + `_heavy_1..2`, `arrow_whoosh_1..2` (.ogg, layered hero hits: clamped steel contact + flesh/leather body + low weight; per-weapon air swings) | ElevenLabs sound generation via team proxy 11router, 2026-11-30, layers mixed offline (`tools/audio/elevenlabs_melee_layers.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/music/boss_war_drums.ogg` (27 s loop, D minor, 140 bpm war drums + saw brass) | Synthesized, `tools/audio/make_boss.py` (no samples) | synthesized | Our own work | zorx team |

Apart from the ElevenLabs-generated sounds listed in this file, no external or downloaded files were added.

## All remaining SFX, ambience and stingers via ElevenLabs (2026-11-28)

| File | How it was made | Source | Licence | Author |
|---|---|---|---|---|
| `audio/sfx/skill_cast_*`, `skill_impact_*` ({blade,dagger,fists,hammer,spear}), `ultimate_{blade,dagger,fists,hammer,spear,boom,cast}` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_all.py`; synthesized originals in `tools/audio/make_sfx.py` / `make_ambience.py` / `make_music.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/bite_monster`, `swing_monster`, `monster_roar`, `enemy_hurt_1..3`, `enemy_death_1..2`, `enemy_windup`, `body_fall` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_all.py`; synthesized originals in `tools/audio/make_sfx.py` / `make_ambience.py` / `make_music.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/guard_block`, `guard_block_2`, `guard_break`, `dodge`, `resist`, `buff_up`, `debuff`, `dot_tick`, `stamina_empty`, `launch`, `land`, `jump`, `get_up`, `player_down`, `rest` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_all.py`; synthesized originals in `tools/audio/make_sfx.py` / `make_ambience.py` / `make_music.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/ui_*` (12), `gold_1..2`, `item_drop`, `item_pickup`, `material_pickup`, `footstep_1..4`, `footstep_run_1..4` | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_all.py`; synthesized originals in `tools/audio/make_sfx.py` / `make_ambience.py` / `make_music.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/ambience/ambience_campfire`, `ambience_ink_garden`, `ambience_shrine` (loops, tail crossfaded) | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_all.py`; synthesized originals in `tools/audio/make_sfx.py` / `make_ambience.py` / `make_music.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/music/stinger_stage_clear`, `stinger_defeat` (sound-generation endpoint; music API is paid-plan only) | ElevenLabs sound generation via team proxy 11router, 2026-11-28 (`tools/audio/elevenlabs_all.py`; synthesized originals in `tools/audio/make_sfx.py` / `make_ambience.py` / `make_music.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |

Still NOT ElevenLabs: `audio/music/stage_ink_trail.ogg`, `hub_ember_waltz.ogg` (VSCO 2 CC0 render, `make_music.py`) and `boss_war_drums.ogg` (synthesized, `make_boss.py`): the proxy's `/v1/music` returns 402 paid_plan_required.

## Sky Island placeholders (2026-12-15)

These are quiet noise stand-ins so the game and the audio tests have a file to load. They are not the finished sounds. Replace each ogg with the ElevenLabs render of the same name (jobs in `C:\Users\wanwi\tmp\hub_audio_jobs.txt`). Hub music is the existing waltz `audio/music/hub_ember_waltz.ogg` (no new music file).

| File | How it was made | Source | Licence | Author |
|---|---|---|---|---|
| `audio/ambience/hub_wind_birds.ogg` (stereo), `audio/ambience/hub_waterfall.ogg` (mono, 3D point) (20.2 s loops, 2026-12-16) | ElevenLabs sound generations (22 s takes from the team ElevenLabs bot), rebuilt as seamless crossfade loops (1.8 s equal-power, zero-crossing cut), -26 LUFS, Vorbis q2/q3 (`tools/audio/hub_elevenlabs_import.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
| `audio/sfx/gacha_stamp.ogg`, `gacha_slide.ogg`, `gacha_rare.ogg`, `gacha_legendary.ogg` (2026-12-16) | ElevenLabs sound generations; lead-in trimmed, mp3 noise-floor tail cut + faded, loudness-matched to the UI cues (-23..-17.6 LUFS), peak <= -1.5 dBFS, Vorbis q5 (`tools/audio/hub_elevenlabs_import.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |

## Cinematic melee round 2 (2026-11-30)

| File | How it was made | Source | Licence | Author |
|---|---|---|---|---|
| `audio/sfx/hit_blade_light_1..3`, `hit_blade_heavy_1..2`, `hit_crit_1..2`, `hit_pierce_light_1..2`, `hit_pierce_heavy`, `hit_blunt_light_1..2`, `hit_blunt_heavy_1..2`, `swing_blade_*`, `swing_greatsword_*`, `swing_fists_*` | Whole-event ElevenLabs sound generations via team proxy 11router (prompt_influence 0.35), measured and tonal takes rejected, then low-body reinforcement + baked small-room reverb, Ogg q0.6 (`tools/audio/elevenlabs_melee_cinematic.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |

## Earth / explosion family (2026-11-30)

| File | How it was made | Source | Licence | Author |
|---|---|---|---|---|
| `audio/sfx/ground_crack_1..3`, `earth_slam_1..2`, `earth_boom_1..2`, `meteor_fall`, `meteor_fall_short`, `meteor_impact_1..2`, `magic_nova_1..2`, `debris_1..3` (.ogg) | Whole-event ElevenLabs sound generations via team proxy 11router (prompt_influence 0.35, 5-7 takes each), measured (sub share, decay, tonal peak) and picked, then sub-body reinforcement, a rubble tail from an unused debris take, baked outdoor room, Ogg q0.6 (`tools/audio/elevenlabs_earth.py`). Replace `boss_slam`, `ultimate_boom`, `skill_impact_hammer`, `ultimate_hammer` | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |

## Critical-hit sting (2026-12-09)

| File | How it was made | Source | Licence | Author |
|---|---|---|---|---|
| `audio/sfx/crit_sting_1..3` (.ogg, ~5.5 KB each, 0.28 s mono; round 2 2026-12-10: deep punchy "puk" replaces the steel shing) | ElevenLabs sound generation via team proxy 11router (14 candidates, 3 punch/thump prompts), measured (80-300 Hz weight, attack, decay) and ranked, one take per prompt, then low-pass 2.2 kHz + 140 Hz lift + a synthesized punch layer (pitch-dropping sine thump 170->70 Hz + 3 ms click), sub cut 55 Hz, tight tail, Ogg q0.5 (`tools/audio/elevenlabs_crit_sting.py`) | generated | ElevenLabs generated (plan/commercial terms per team proxy owner — unverified) | zorx team |
