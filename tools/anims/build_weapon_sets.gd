extends SceneTree
## Player clip sets for the weapon families that had none (animator 2026-12-10, Boss: dual daggers and the spear borrowed
## the sword & shield / greatsword clips: the left dagger never struck, the spear slashed and was held upright).
## Authored on the ORIGINAL Studio 102-joint rig (the rig, rest and weights are only read, never changed): each clip is
## composed from the Studio's own source clips (art/characters/studio05/split/body_<class>.glb, the same rig) by
##   * segments of donor clips played back to back (speed per segment),
##   * MIRROR: a whole pose reflected left <-> right (model-space delta from rest reflected across the body's mid plane and
##     handed to the counterpart bone), so a right-hand cut becomes the same cut by the left hand,
##   * ARM OVERRIDES: one arm chain (shoulder, arm, forearm, hand, fingers) taken from another (optionally mirrored) clip,
##     with a delay (two blades striking one after the other),
##   * model-space LEAN layers and hips offsets (keyed degrees / rig units, eased),
##   * SPEAR: both hands placed by two-bone IK on a keyed spear line (grip point, yaw, pitch, the front hand sliding along
##     the shaft), the hands keeping the Studio greatsword two-hand grip,
## then baked at 30 fps, key-reduced and written as a skeleton-only .glb + .json of marks (tools/monsters/rig_common.gd).
##   godot --headless --path . --script res://tools/anims/build_weapon_sets.gd -- [dual_dagger] [spear] [--probe=<donor>:<clip>:<t>]
## Output: art/animations/player_clips_<set>.glb + .json. Then: godot --headless --path . --import
## The sets are wired in data/motions/<set>.json (moves/states -> clips); see that folder's README in the json _comment.

const Rig := preload("res://tools/monsters/rig_common.gd")
const OUT := "res://art/animations/"
const FPS := 30.0
const DONORS := {
	"ss": "res://art/characters/studio05/split/body_sword_shield.glb",
	"gs": "res://art/characters/studio05/split/body_greatsword.glb",
}
const SIDES := ["Left", "Right"]

## ---------------------------------------------------------------------------------------------------------------------
## Segment: [donor, clip, from_s, to_s, speed, mirror(bool, optional)].
## Clip keys: body (segments), loop, arm_L / arm_R (segments, optional "<arm>_delay" s), lean {bone: [[t, x, y, z deg]]},
## hips [[t, dx, dy, dz]], calm {bone: 0..1}, spear {frame: model|hips, keys [[t, px, py, pz, yaw, pitch, slide, roll]]},
## marks {begin, windup_end, strike_end, finish} (output seconds). Lean / spear / hips key times are output seconds.
## Lean axes (as tools/monsters/build_clip_library.gd): +x tips an upward bone forward / swings a hanging arm back,
## +y turns the bone to its left about the up axis, +z tips an upward bone to the character's right.
## ---------------------------------------------------------------------------------------------------------------------

## DUAL DAGGERS. Right-hand blows are the Studio sword & shield cuts; left-hand blows are the same cuts mirrored, so both
## blades strike with the source's own anticipation and follow-through. The off hand stays up in a guard taken from the
## (mirrored) sword arm of the source idle, never the shield brace.
const GUARD_L := [["ss", "idle", 0.0, 9.2, 1.0, true]]  ## left arm: the source idle's sword arm, mirrored
const GUARD_R := [["ss", "idle", 0.0, 9.2, 1.0]]
## Idle facing limits (see _face): [centre, half range] of model-space yaw in degrees per bone.
const FACE_CARD := {"mixamorig_Hips": [-45.0, 22.0], "mixamorig_Spine2": [-35.0, 25.0], "mixamorig_Head": [-10.0, 38.0]}
## The portrait idles' shared layers (Boss 2026-12-11: spear / hammer idles were breathing only and looked frozen on a card):
## a 6.05 s loop over three gs_idle cycles: breathing through the chest, a weight shift left then right (hips roll, spine
## counter-lean), a look to the side and back with the chest following, a small chin lift. Keys are output seconds.
const GS3 := [["gs", "gs_idle", 0.0, 2.0166, 1.0], ["gs", "gs_idle", 0.0, 2.0166, 1.0], ["gs", "gs_idle", 0.0, 2.0166, 1.0]]
const LIVE_LEAN := {
	"mixamorig_Hips": [[0.0, 0.0, 0.0, 0.0], [1.2, 0.0, -8.0, 5.0], [2.6, 0.0, -5.0, 3.0], [3.4, 0.0, 7.0, -4.5], [4.8, 0.0, 8.0, -5.0], [6.05, 0.0, 0.0, 0.0]],
	"mixamorig_Spine1": [[0.0, 0.0, 0.0, 0.0], [1.2, 0.0, 0.0, -4.5], [2.6, 0.0, 0.0, -2.5], [3.4, 0.0, 0.0, 4.0], [4.8, 0.0, 0.0, 4.5], [6.05, 0.0, 0.0, 0.0]],
	"mixamorig_Spine2": [[0.0, 0.0, 0.0, 0.0], [0.9, 6.0, 4.0, 0.0], [1.9, -2.0, -14.0, 0.0], [2.6, 3.0, -20.0, 0.0], [3.2, 0.0, -17.0, 0.0],
		[4.0, 5.0, 10.0, 0.0], [5.0, -1.0, 14.0, 0.0], [5.5, 2.0, 5.0, 0.0], [6.05, 0.0, 0.0, 0.0]],
	"mixamorig_Neck": [[0.0, 0.0, 0.0, 0.0], [0.9, -4.0, 0.0, 0.0], [2.0, 0.0, 0.0, 0.0], [6.05, 0.0, 0.0, 0.0]],
	"mixamorig_Head": [[0.0, 0.0, 0.0, 0.0], [0.8, 2.0, 0.0, 0.0], [1.5, 4.0, -22.0, -5.0], [2.5, 2.0, -24.0, -6.0], [3.1, -6.0, 4.0, 3.0],
		[3.8, -8.0, 10.0, 5.0], [4.7, -2.0, 8.0, 2.0], [5.4, 3.0, 0.0, 0.0], [6.05, 0.0, 0.0, 0.0]],
}

## GREATSWORD / HAMMER card idle (data/classes/greatsword.json "portrait_idle"): the Studio gs_idle (the battle idle, kept)
## barely moves, so the cards (hub, Equipment tab) play this one: the same stance with the live layers above and a hoist of
## the weapon (chest rocks back and settles, overshooting) at 4 s.
const GS_CARD := {
	"gs_card_idle": {"loop": true, "body": GS3, "lean": {
		"mixamorig_Hips": LIVE_LEAN["mixamorig_Hips"], "mixamorig_Spine1": LIVE_LEAN["mixamorig_Spine1"],
		"mixamorig_Spine2": [[0.0, 0.0, 0.0, 0.0], [0.9, 6.0, 4.0, 0.0], [1.9, -2.0, -14.0, 0.0], [2.6, 3.0, -20.0, 0.0], [3.2, 0.0, -17.0, 0.0],
			[3.7, 4.0, -6.0, 0.0], [4.1, -16.0, 8.0, -4.0], [4.45, 8.0, 12.0, 2.0], [4.8, -3.0, 10.0, 0.0], [5.3, 2.0, 4.0, 0.0], [6.05, 0.0, 0.0, 0.0]],
		"mixamorig_Neck": LIVE_LEAN["mixamorig_Neck"],
		"mixamorig_Head": [[0.0, 0.0, 0.0, 0.0], [0.8, 2.0, 0.0, 0.0], [1.5, 4.0, -22.0, -5.0], [2.5, 2.0, -24.0, -6.0], [3.1, -6.0, 4.0, 3.0],
			[3.7, -4.0, 6.0, 2.0], [4.1, 12.0, 0.0, 3.0], [4.45, -6.0, -4.0, 0.0], [5.0, 0.0, -2.0, 0.0], [6.05, 0.0, 0.0, 0.0]]}},
}
const DUAL := {
	## the Studio sword idle looks round over its shoulder (head ~120 deg away: a card showed the back of the head, Boss
	## 2026-12-11): FACE keeps the hips / chest / head within a three-quarter view of the camera
	"dd_idle": {"loop": true, "body": [["ss", "idle", 0.0, 9.2083, 1.0]], "arm_L": [["ss", "idle", 0.0, 9.2083, 1.0, true]], "face": FACE_CARD},
	## card idle variants (data/motions/dual_dagger.json idle_variants; a card shows one for 3-7 s): two parts of the Studio
	## sword idle_2 (a blade turn and look round; a weight shift with both blades raised), the shield arm replaced by the
	## mirrored sword arm a beat later. (idle_3 bows the head to the floor: the card showed the crown, not used.)
	"dd_idle_2": {"loop": true, "body": [["ss", "idle_2", 0.0, 7.0, 1.0]], "arm_L": [["ss", "idle_2", 0.0, 7.0, 1.0, true]], "arm_L_delay": 0.25, "face": FACE_CARD},
	"dd_idle_3": {"loop": true, "body": [["ss", "idle_2", 7.0, 14.0, 1.0]], "arm_L": [["ss", "idle_2", 7.0, 14.0, 1.0, true]], "arm_L_delay": 0.25, "face": FACE_CARD},
	"dd_run": {"loop": true, "body": [["ss", "run", 0.0, 1.7916, 1.0]], "arm_L": [["ss", "run", 0.0, 1.7916, 1.0, true]], "arm_L_delay": -0.8958},
	"dd_guard": {"loop": true, "body": [["ss", "block_idle", 0.0, 3.5, 1.0]]},
	"dd_stab_r": {"body": [["ss", "slash", 1.0, 2.3, 1.0]], "arm_L": GUARD_L,
		"marks": {"begin": 0.042, "windup_end": 0.442, "strike_end": 0.662, "finish": 1.262}},
	"dd_stab_l": {"body": [["ss", "slash", 1.0, 2.3, 1.0, true]], "arm_R": GUARD_R,
		"marks": {"begin": 0.042, "windup_end": 0.442, "strike_end": 0.662, "finish": 1.262}},
	"dd_lunge_r": {"body": [["ss", "slash_5", 0.9, 2.2, 1.0]], "arm_L": GUARD_L,
		"marks": {"begin": 0.058, "windup_end": 0.458, "strike_end": 0.678, "finish": 1.278}},
	"dd_cross": {"body": [["ss", "slash_3", 1.5, 2.9, 1.0]], "arm_L": [["ss", "slash_3", 1.5, 2.9, 1.0, true]], "arm_L_delay": 0.08,
		"marks": {"begin": 0.083, "windup_end": 0.483, "strike_end": 0.783, "finish": 1.303}},
	"dd_x_cut": {"body": [["ss", "slash", 1.0, 2.3, 1.0]], "arm_L": [["ss", "slash", 1.0, 2.3, 1.0, true]],
		"calm": {"mixamorig_Spine": 0.6, "mixamorig_Spine1": 0.6, "mixamorig_Spine2": 0.6, "mixamorig_Hips": 0.4},
		"marks": {"begin": 0.042, "windup_end": 0.442, "strike_end": 0.662, "finish": 1.262}},
	"dd_dash_stab": {"body": [["ss", "attack_4", 0.2, 1.5, 1.0]], "arm_L": GUARD_L,
		"marks": {"begin": 0.05, "windup_end": 0.45, "strike_end": 0.67, "finish": 1.27}},
	"dd_twin_thrust": {"body": [["ss", "attack_4", 0.2, 1.5, 1.0]], "arm_L": [["ss", "attack_4", 0.2, 1.5, 1.0, true]],
		"calm": {"mixamorig_Spine": 0.5, "mixamorig_Spine1": 0.5, "mixamorig_Spine2": 0.5},
		"marks": {"begin": 0.05, "windup_end": 0.45, "strike_end": 0.67, "finish": 1.27}},
	"dd_spin_slash": {"body": [["ss", "attack_2", 1.1, 2.4, 1.0]], "arm_L": [["ss", "attack_2", 1.1, 2.4, 1.0, true]], "arm_L_delay": 0.1,
		"marks": {"begin": 0.025, "windup_end": 0.425, "strike_end": 0.745, "finish": 1.3}},
	"dd_drop_stab": {"body": [["ss", "slash_4", 2.9, 4.3, 1.0]], "arm_L": [["ss", "slash_4", 2.9, 4.3, 1.0, true]],
		"marks": {"begin": 0.1, "windup_end": 0.5, "strike_end": 0.72, "finish": 1.32}},
	"dd_spin_thrust": {"body": [["ss", "attack_3", 1.4, 3.6, 1.0]], "arm_L": GUARD_L,
		"marks": {"begin": 0.017, "windup_end": 0.417, "strike_end": 0.637, "finish": 2.2}},
	"dd_kick": {"body": [["ss", "kick", 0.7, 2.1, 1.0]], "arm_L": GUARD_L,
		"marks": {"begin": 0.092, "windup_end": 0.492, "strike_end": 0.712, "finish": 1.312}},
	"dd_backstep": {"body": [["ss", "jump_2", 0.1, 1.0, 1.4]], "arm_L": GUARD_L, "arm_R": GUARD_R,
		"lean": {"mixamorig_Spine": [[0.0, 0, 0, 0], [0.18, -14, 0, 0], [0.4, -8, 0, 0], [0.64, 0, 0, 0]]},
		"marks": {"begin": 0.0, "windup_end": 0.12, "strike_end": 0.3, "finish": 0.64}},
	## the flurry: right, left, right, left, then both down (the ultimate); its strike window covers the four quick blows
	"dd_flurry": {"body": [["ss", "slash", 1.3, 1.9, 2.0], ["ss", "slash", 1.3, 1.9, 2.0, true], ["ss", "slash_5", 1.2, 1.75, 2.0],
		["ss", "slash_5", 1.2, 1.75, 2.0, true], ["ss", "slash_4", 3.2, 4.3, 1.0]],
		"marks": {"begin": 0.0, "windup_end": 0.12, "strike_end": 1.42, "finish": 2.13}},
	"dd_hurt": {"body": [["ss", "impact", 0.0, 1.9583, 1.0]]},
	"dd_launched": {"body": [["ss", "impact_2", 0.0, 2.4166, 1.0]]},
	"dd_jump": {"body": [["ss", "jump", 0.0, 2.125, 1.0]], "arm_L": [["ss", "jump", 0.0, 2.125, 1.0, true]]},
	"dd_dodge": {"body": [["ss", "crouching", 0.0, 1.25, 1.0]], "arm_L": GUARD_L},
}

## SPEAR. Bodies from the Studio greatsword / sword clips; the spear (on the right hand, as delivered) is placed by the
## keys: the right (rear) hand at (px, py, pz) rig units from the hips' ground point, the shaft along yaw / pitch degrees
## (yaw 0 = straight ahead, + = toward the character's left; pitch + = tip up), the left (front) hand on the shaft
## `slide` rig units ahead of its greatsword grip spot (it slides along the shaft as the rear hand drives the thrust).
## Levelled forward at rest; thrusts drive the rear hand forward through the front hand.
const READY := [0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]  ## (t replaced) the levelled ready grip
const SPEAR := {
	## idle (battle and card): the live layers, the spear riding the breath, turned toward the look (shaft rolled in the
	## hands), then a regrip: the front hand slides up the shaft and back (Boss 2026-12-11: was breathing only)
	"sp_idle": {"loop": true, "body": GS3, "lean": LIVE_LEAN, "spear": {"keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [1.0, -0.075, 0.36, 0.062, 4.0, -9.0, 0.085, 0.0],
		[2.0, -0.07, 0.37, 0.06, -6.0, -4.0, 0.085, -20.0], [2.7, -0.07, 0.372, 0.06, -10.0, -3.0, 0.085, -25.0],
		[3.4, -0.075, 0.368, 0.062, 10.0, -7.0, 0.085, 5.0], [4.1, -0.075, 0.37, 0.06, 12.0, -5.0, 0.14, 10.0],
		[4.6, -0.075, 0.365, 0.06, 9.0, -8.0, 0.07, 0.0], [5.1, -0.075, 0.37, 0.06, 7.0, -5.0, 0.09, 0.0], [6.05, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]}},
	## card variant: a show-off sweep: wind the tip across, sweep it wide to the right with the tip up, overshoot back, settle
	"sp_idle_2": {"loop": true, "body": [["gs", "gs_idle", 0.0, 2.0166, 1.0], ["gs", "gs_idle", 0.0, 2.0166, 1.0]], "lean": {
		"mixamorig_Hips": [[0.0, 0.0, 0.0, 0.0], [0.6, 0.0, -6.0, 1.0], [1.4, 0.0, 14.0, -2.0], [2.2, 0.0, 16.0, -2.0], [2.9, 0.0, -3.0, 0.0], [4.03, 0.0, 0.0, 0.0]],
		"mixamorig_Spine2": [[0.0, 0.0, 0.0, 0.0], [0.6, 3.0, -10.0, 0.0], [1.4, -4.0, 18.0, 0.0], [2.2, -3.0, 20.0, 0.0], [2.9, 3.0, -5.0, 0.0], [3.4, 0.0, 2.0, 0.0], [4.03, 0.0, 0.0, 0.0]],
		"mixamorig_Head": [[0.0, 0.0, 0.0, 0.0], [0.6, 2.0, -12.0, 0.0], [1.4, -3.0, 22.0, 0.0], [2.2, -4.0, 26.0, 2.0], [2.9, 2.0, -6.0, 0.0], [4.03, 0.0, 0.0, 0.0]]},
		"spear": {"keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.6, -0.07, 0.38, 0.05, -18.0, -2.0, 0.07, 0.0], [1.4, -0.08, 0.4, 0.06, 48.0, 14.0, 0.1, 40.0],
		[2.2, -0.08, 0.4, 0.06, 56.0, 16.0, 0.1, 60.0], [2.9, -0.075, 0.37, 0.06, -4.0, -9.0, 0.085, 10.0], [3.4, -0.075, 0.37, 0.06, 9.0, -5.0, 0.085, 0.0],
		[4.03, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]}},
	## card variant: rests the spear tip on the ground and leans on it a moment (weight onto the shaft), then lifts it back
	## to the levelled ready grip with a small overshoot
	"sp_idle_3": {"loop": true, "body": [["gs", "gs_idle", 0.0, 2.0166, 1.0], ["gs", "gs_idle", 0.0, 2.0166, 1.0], ["gs", "gs_idle", 0.0, 1.0, 1.0]], "lean": {
		"mixamorig_Spine1": [[0.0, 0.0, 0.0, 0.0], [0.8, 5.0, 0.0, 0.0], [3.2, 6.0, 0.0, 0.0], [3.9, -2.0, 0.0, 0.0], [5.03, 0.0, 0.0, 0.0]],
		"mixamorig_Spine2": [[0.0, 0.0, 0.0, 0.0], [0.8, 3.0, 4.0, 0.0], [2.0, 5.0, 8.0, 0.0], [3.2, 4.0, 4.0, 0.0], [3.9, -3.0, 0.0, 0.0], [5.03, 0.0, 0.0, 0.0]],
		"mixamorig_Head": [[0.0, 0.0, 0.0, 0.0], [0.8, 12.0, 0.0, 0.0], [1.6, 6.0, -18.0, 0.0], [2.6, 2.0, 16.0, 0.0], [3.3, 0.0, 0.0, 0.0], [3.9, -4.0, 0.0, 0.0], [5.03, 0.0, 0.0, 0.0]]},
		"spear": {"keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.8, -0.07, 0.35, 0.04, 14.0, -22.0, 0.12, 0.0], [3.2, -0.07, 0.346, 0.04, 16.0, -23.0, 0.12, 0.0],
		[3.9, -0.075, 0.375, 0.065, 4.0, 1.0, 0.085, 0.0], [4.4, -0.075, 0.368, 0.06, 7.0, -8.0, 0.085, 0.0], [5.03, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]}},
	"sp_run": {"loop": true, "body": [["gs", "gs_run", 0.0, 0.7333, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.08, 0.37, 0.05, 4.0, -4.0, 0.085, 0.0], [0.3666, -0.08, 0.385, 0.05, 4.0, -8.0, 0.085, 0.0], [0.7333, -0.08, 0.37, 0.05, 4.0, -4.0, 0.085, 0.0]]}},
	"sp_guard": {"loop": true, "body": [["gs", "gs_blocking_2", 0.0, 0.9666, 1.0]], "spear": {"keys": [
		[0.0, -0.1, 0.42, 0.1, 75.0, 8.0, 0.16, 0.0], [0.9666, -0.1, 0.42, 0.1, 75.0, 8.0, 0.16, 0.0]]}},
	## light 1: straight thrust (rear hand pulled to the hip, driven through the front hand), quick settle
	"sp_thrust": {"body": [["gs", "gs_attack", 0.15, 1.2, 1.0]], "spear": {"keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.2, -0.1, 0.36, -0.03, 4.0, -4.0, 0.14, 0.0],
		[0.3, -0.06, 0.38, 0.12, 2.0, -5.0, 0.05, 0.0], [0.36, -0.05, 0.385, 0.15, 1.0, -6.0, 0.03, 0.0],
		[0.5, -0.055, 0.38, 0.13, 2.0, -6.0, 0.045, 0.0], [1.05, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.0, "windup_end": 0.233, "strike_end": 0.453, "finish": 1.05}},
	## light 2: step-in thrust (a lunge step, the thrust a little lower)
	"sp_step_thrust": {"body": [["ss", "slash_5", 0.95, 2.2, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.3, -0.1, 0.34, -0.02, 6.0, -2.0, 0.14, 0.0],
		[0.42, -0.06, 0.32, 0.13, 2.0, -10.0, 0.05, 0.0], [0.5, -0.05, 0.315, 0.16, 0.0, -11.0, 0.03, 0.0],
		[0.7, -0.055, 0.32, 0.14, 2.0, -9.0, 0.045, 0.0], [1.25, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.008, "windup_end": 0.408, "strike_end": 0.628, "finish": 1.228}},
	## light 3: rising thrust (from low, the tip driven up)
	"sp_rise_thrust": {"body": [["gs", "gs_slash_3", 0.25, 1.45, 1.0]], "spear": {"keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.3, -0.1, 0.3, 0.0, 8.0, -22.0, 0.13, 0.0],
		[0.42, -0.07, 0.36, 0.1, 4.0, 14.0, 0.06, 0.0], [0.5, -0.06, 0.4, 0.12, 2.0, 30.0, 0.04, 0.0],
		[0.7, -0.065, 0.4, 0.11, 3.0, 24.0, 0.05, 0.0], [1.2, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.0, "windup_end": 0.383, "strike_end": 0.603, "finish": 1.2}},
	## light 4 / special: the shaft swept around (a full turn), the tip leading
	"sp_sweep": {"body": [["ss", "attack_2", 1.1, 2.4, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.3, -0.06, 0.4, 0.02, 60.0, -2.0, 0.12, 0.0],
		[0.43, -0.06, 0.4, 0.06, 20.0, -4.0, 0.11, 0.0], [0.6, -0.06, 0.39, 0.06, -40.0, -4.0, 0.11, 0.0],
		[0.8, -0.07, 0.38, 0.06, -25.0, -6.0, 0.1, 0.0], [1.3, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.025, "windup_end": 0.425, "strike_end": 0.645, "finish": 1.3}},
	## heavy: big lunge thrust (wind-up turn, rear hand far back, a deep drive)
	"sp_lunge": {"body": [["ss", "attack_3", 1.4, 3.6, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.3, -0.11, 0.36, -0.05, 10.0, -2.0, 0.16, 0.0],
		[0.4, -0.06, 0.37, 0.14, 0.0, -6.0, 0.04, 0.0], [0.5, -0.045, 0.37, 0.17, -2.0, -7.0, 0.02, 0.0],
		[0.9, -0.05, 0.37, 0.15, 0.0, -7.0, 0.035, 0.0], [2.2, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.017, "windup_end": 0.417, "strike_end": 0.637, "finish": 2.2}},
	## long_thrust skill: the deepest lunge (low, the whole body behind the tip)
	"sp_long_thrust": {"body": [["ss", "slash_5", 0.95, 2.2, 0.9]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.33, -0.12, 0.33, -0.05, 8.0, -2.0, 0.16, 0.0],
		[0.48, -0.05, 0.31, 0.16, 0.0, -9.0, 0.03, 0.0], [0.58, -0.04, 0.3, 0.18, -1.0, -10.0, 0.015, 0.0],
		[0.85, -0.05, 0.31, 0.16, 0.0, -9.0, 0.03, 0.0], [1.38, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.009, "windup_end": 0.453, "strike_end": 0.698, "finish": 1.364}},
	## run light: charging thrust off the run (the run's lean kept into the drive)
	"sp_charge": {"body": [["gs", "gs_run", 0.0, 0.3666, 1.0], ["gs", "gs_attack", 0.4, 1.2, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.08, 0.37, 0.05, 4.0, -4.0, 0.085, 0.0], [0.3, -0.1, 0.36, -0.03, 4.0, -3.0, 0.14, 0.0],
		[0.42, -0.055, 0.38, 0.14, 0.0, -6.0, 0.035, 0.0], [0.5, -0.045, 0.385, 0.17, -1.0, -6.0, 0.02, 0.0],
		[0.7, -0.05, 0.38, 0.15, 1.0, -6.0, 0.035, 0.0], [1.16, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.0, "windup_end": 0.367, "strike_end": 0.587, "finish": 1.16}},
	## air / run heavy: overhead plunge (raised high, driven down into the ground ahead)
	"sp_plunge": {"body": [["gs", "gs_jump_attack", 0.3, 2.0, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.4, -0.06, 0.6, 0.0, 4.0, 20.0, 0.1, 0.0],
		[0.68, -0.05, 0.66, -0.01, 2.0, 10.0, 0.1, 0.0], [0.82, -0.04, 0.5, 0.1, 0.0, -50.0, 0.06, 0.0],
		[0.95, -0.04, 0.4, 0.13, 0.0, -62.0, 0.05, 0.0], [1.3, -0.05, 0.38, 0.12, 2.0, -55.0, 0.06, 0.0],
		[1.7, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.0, "windup_end": 0.7, "strike_end": 0.95, "finish": 1.7}},
	## vaulting_spear skill: the butt planted, the body pushed back off it
	"sp_vault": {"body": [["gs", "gs_jump_2", 0.0, 0.9166, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.12, -0.06, 0.42, 0.08, 4.0, -45.0, 0.11, 0.0],
		[0.3, -0.04, 0.5, 0.1, 2.0, -60.0, 0.12, 0.0], [0.55, -0.06, 0.42, 0.07, 4.0, -25.0, 0.1, 0.0],
		[0.9166, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"lean": {"mixamorig_Spine": [[0.0, 0, 0, 0], [0.2, -12, 0, 0], [0.45, -6, 0, 0], [0.9166, 0, 0, 0]]},
		"hips": [[0.0, 0, 0, 0], [0.3, 0, 0.02, -0.06], [0.6, 0, 0, -0.12], [0.9166, 0, 0, -0.12]],
		"marks": {"begin": 0.0, "windup_end": 0.12, "strike_end": 0.3, "finish": 0.9166}},
	## ultimate: whirl the spear overhead (a turn and a half), then the drive
	"sp_whirl": {"body": [["gs", "gs_high_spin_attack", 0.0, 1.15, 1.0], ["gs", "gs_attack", 0.3, 1.2, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.2, -0.05, 0.6, 0.02, 90.0, 6.0, 0.12, 0.0],
		[0.4, -0.04, 0.62, 0.02, 200.0, 6.0, 0.12, 0.0], [0.6, -0.04, 0.62, 0.02, 320.0, 6.0, 0.12, 0.0],
		[0.8, -0.05, 0.55, 0.02, 420.0, 0.0, 0.12, 0.0], [1.15, -0.1, 0.36, -0.04, 366.0, -3.0, 0.15, 0.0],
		[1.32, -0.05, 0.38, 0.16, 360.0, -6.0, 0.025, 0.0], [1.42, -0.045, 0.385, 0.18, 359.0, -6.0, 0.015, 0.0],
		[1.65, -0.05, 0.38, 0.15, 360.0, -6.0, 0.035, 0.0], [2.05, -0.075, 0.37, 0.06, 366.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.0, "windup_end": 0.2, "strike_end": 1.42, "finish": 2.05}},
	"sp_kick": {"body": [["gs", "gs_kick", 0.1, 1.45, 1.0]], "spear": {"keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.5, -0.09, 0.4, 0.0, 20.0, 10.0, 0.1, 0.0],
		[0.8, -0.09, 0.4, 0.0, 22.0, 12.0, 0.1, 0.0], [1.35, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0]]},
		"marks": {"begin": 0.067, "windup_end": 0.467, "strike_end": 0.687, "finish": 1.287}},
	"sp_hurt": {"body": [["gs", "gs_impact", 0.0, 0.8666, 1.0]]},
	"sp_launched": {"body": [["gs", "gs_impact_2", 0.0, 1.2, 1.0]]},
	"sp_jump": {"body": [["gs", "gs_jump", 0.0, 0.65, 1.0]], "spear": {"frame": "hips", "keys": [
		[0.0, -0.075, 0.37, 0.06, 6.0, -6.0, 0.085, 0.0], [0.65, -0.075, 0.4, 0.06, 6.0, 4.0, 0.085, 0.0]]}},
	"sp_dodge": {"body": [["gs", "gs_crouching", 0.0, 0.6833, 1.0]]},
}

const SETS := {"dual_dagger": DUAL, "spear": SPEAR, "greatsword_card": GS_CARD}

var _players := {}  ## donor key -> AnimationPlayer
var _donor_roots := []
var _sk: Skeleton3D  ## the rest skeleton (sword & shield body), for names, parents and rest
var _order: Array[int] = []
var _rest_rot := {}
var _rest_pos := {}
var _rest_grot := {}  ## bone -> model-space rest rotation
var _parent := {}
var _counter := {}  ## bone -> its mirror counterpart
var _tracks := {}  ## "donor|clip" -> {bone: {rot, pos}}
var _grip := {}  ## spear: the greatsword idle two-hand grip (right-hand frame)


func _init() -> void:
	var wanted: Array = []
	var probe := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe="):
			probe = arg.substr(8)
		else:
			wanted.append(arg)
	for key in DONORS:
		var root: Node = (load(DONORS[key]) as PackedScene).instantiate()
		_donor_roots.append(root)
		_players[key] = Rig.donor_player(root)
		if _sk == null:
			_sk = Rig.donor_skeleton(root)
	Rig.rot_tol = deg_to_rad(0.6)  # 0.35 (monster default) gave 2.26 MB for both sets; 0.6 is not visible at game zoom
	_check_same_rig()
	_prepare_rig()
	_prepare_grip()
	if not probe.is_empty():
		_probe(probe)
	else:
		if wanted.is_empty():
			wanted = SETS.keys()
		for set_id in wanted:
			_build_set(str(set_id), SETS[set_id])
	for root in _donor_roots:
		root.free()
	quit()


## Both donor bodies must carry the same rig (names, parents, rest) as the sword & shield body.
func _check_same_rig() -> void:
	var other := Rig.donor_skeleton(_donor_roots[1])
	var same := other.get_bone_count() == _sk.get_bone_count()
	for i in mini(other.get_bone_count(), _sk.get_bone_count()):
		same = same and other.get_bone_name(i) == _sk.get_bone_name(i) and other.get_bone_parent(i) == _sk.get_bone_parent(i) \
			and other.get_bone_rest(i).is_equal_approx(_sk.get_bone_rest(i))
	print("donor rigs identical: ", same, " (", _sk.get_bone_count(), " joints)")
	assert(same)


func _prepare_rig() -> void:
	var done := {}
	while _order.size() < _sk.get_bone_count():
		for i in _sk.get_bone_count():
			var p := _sk.get_bone_parent(i)
			if not done.has(i) and (p < 0 or done.has(p)):
				done[i] = true
				_order.append(i)
	for i in _order:
		var b := _sk.get_bone_name(i)
		var p := _sk.get_bone_parent(i)
		_parent[b] = _sk.get_bone_name(p) if p >= 0 else ""
		_rest_rot[b] = _sk.get_bone_rest(i).basis.get_rotation_quaternion()
		_rest_pos[b] = _sk.get_bone_rest(i).origin
		_rest_grot[b] = (_rest_grot[_parent[b]] if p >= 0 else Quaternion.IDENTITY) * _rest_rot[b]
	for i in _sk.get_bone_count():
		var b := _sk.get_bone_name(i)
		var c := b
		if b.contains("Left"):
			c = b.replace("Left", "Right")
		elif b.contains("Right"):
			c = b.replace("Right", "Left")
		elif b.begins_with("hair_L"):
			c = "hair_R" + b.substr(6)
		elif b.begins_with("hair_R"):
			c = "hair_L" + b.substr(6)
		_counter[b] = c if _sk.find_bone(c) >= 0 else b


## ---------------------------------------------------------------- sampling
func _clip_tracks(donor: String, clip: String) -> Dictionary:
	var key := donor + "|" + clip
	if not _tracks.has(key):
		var anim: Animation = _players[donor].get_animation(clip)
		assert(anim != null, "missing donor clip %s" % key)
		_tracks[key] = Rig.clip_tracks(anim)
	return _tracks[key]


## A donor pose: {bone: local rotation} + "_hips" position (bones without a track keep their rest).
func _sample(donor: String, clip: String, time: float, mirror: bool) -> Dictionary:
	var anim: Animation = _players[donor].get_animation(clip)
	var tracks := _clip_tracks(donor, clip)
	time = clampf(time, 0.0, anim.length)
	var pose := {}
	for b in _rest_rot:
		var tr: Dictionary = tracks.get(b, {})
		pose[b] = anim.rotation_track_interpolate(tr["rot"], time) if not tr.is_empty() and tr["rot"] >= 0 else _rest_rot[b]
	var hips: Dictionary = tracks.get("mixamorig_Hips", {})
	pose["_hips"] = anim.position_track_interpolate(hips["pos"], time) if not hips.is_empty() and hips["pos"] >= 0 else _rest_pos["mixamorig_Hips"]
	return _mirrored(pose) if mirror else pose


## Model-space rotations of a pose (rotation-only forward kinematics).
func _global_rots(pose: Dictionary) -> Dictionary:
	var g := {}
	for i in _order:
		var b := _sk.get_bone_name(i)
		var p: String = _parent[b]
		g[b] = (g[p] * pose[b]) if p != "" else pose[b]
	return g


## Model-space positions (and rotations) of a pose.
func _globals(pose: Dictionary) -> Array:
	var g := {}
	var at := {}
	for i in _order:
		var b := _sk.get_bone_name(i)
		var p: String = _parent[b]
		var local_pos: Vector3 = pose["_hips"] if b == "mixamorig_Hips" else _rest_pos[b]
		if p == "":
			g[b] = pose[b]
			at[b] = local_pos
		else:
			g[b] = g[p] * pose[b]
			at[b] = at[p] + g[p] * local_pos
	return [g, at]


## The pose reflected across the body's mid plane (x -> -x): each bone's model-space turn away from its rest is reflected
## and handed to its counterpart; the hips slide to -x.
func _mirrored(pose: Dictionary) -> Dictionary:
	var g := _global_rots(pose)
	var mg := {}
	for b in g:
		var c: String = _counter[b]
		var d: Quaternion = g[b] * (_rest_grot[b] as Quaternion).inverse()
		mg[c] = Quaternion(d.x, -d.y, -d.z, d.w) * _rest_grot[c]
	var out := {}
	for b in mg:
		var p: String = _parent[b]
		out[b] = ((mg[p] as Quaternion).inverse() * mg[b]).normalized() if p != "" else mg[b]
	var h: Vector3 = pose["_hips"]
	out["_hips"] = Vector3(-h.x, h.y, h.z)
	return out


## The pose of a segment list at output time t (looping wraps).
func _segs_pose(segs: Array, t: float, loop: bool) -> Dictionary:
	var total := 0.0
	for s in segs:
		total += (float(s[3]) - float(s[2])) / float(s[4])
	if loop:
		t = fposmod(t, total)
	t = clampf(t, 0.0, total)
	var at := 0.0
	for i in segs.size():
		var s: Array = segs[i]
		var span := (float(s[3]) - float(s[2])) / float(s[4])
		if t <= at + span + 0.00001 or i == segs.size() - 1:
			return _sample(str(s[0]), str(s[1]), float(s[2]) + (t - at) * float(s[4]), s.size() > 5 and bool(s[5]))
		at += span
	return {}


static func _segs_length(segs: Array) -> float:
	var total := 0.0
	for s in segs:
		total += (float(s[3]) - float(s[2])) / float(s[4])
	return total


func _arm_bones(side: String) -> Array:
	var out := []
	for b in _rest_rot:
		if str(b).begins_with("mixamorig_" + side + "Shoulder") or str(b).begins_with("mixamorig_" + side + "Arm") \
				or str(b).begins_with("mixamorig_" + side + "ForeArm") or str(b).begins_with("mixamorig_" + side + "Hand"):
			out.append(b)
	return out


## ---------------------------------------------------------------- layers
static func _ease_keys(keys: Array, t: float, column: int) -> float:
	if t <= float(keys[0][0]):
		return float(keys[0][column])
	for i in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var a: float = keys[i - 1][0]
			var b: float = keys[i][0]
			var w := smoothstep(0.0, 1.0, (t - a) / maxf(b - a, 0.0001))
			return lerpf(float(keys[i - 1][column]), float(keys[i][column]), w)
	return float(keys[-1][column])


func _lean(pose: Dictionary, bone: String, keys: Array, t: float) -> void:
	var e := Vector3(deg_to_rad(_ease_keys(keys, t, 1)), deg_to_rad(_ease_keys(keys, t, 2)), deg_to_rad(_ease_keys(keys, t, 3)))
	var pr: Quaternion = _rest_grot[_parent[bone]] if _parent[bone] != "" else Quaternion.IDENTITY
	pose[bone] = (pr.inverse() * Quaternion.from_euler(e) * pr * pose[bone]).normalized()


## ---------------------------------------------------------------- spear IK
func _spear_dir(yaw: float, pitch: float) -> Vector3:
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	return Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)).normalized()


## The spear's own axis in the right-hand frame (art/weapons/race_human/spear.glb, tools/anims/weapon_axis_probe.gd).
const REACH_SCALE := 1.4
const THRUST_GAIN := 2.3  ## the first pass thrust only moved the tip ~0.3 m on screen: wind-up further back, drive further out
const REACH_ADD := 0.02
const SLIDE_SCALE := 1.6
const SLIDE_ADD := 0.02
const SPEAR_AXIS := Vector3(0.627254, -0.240914, 0.740617)


## The Studio greatsword idle's two-hand grip, measured once: the left hand's position and turn in the right hand's frame.
func _prepare_grip() -> void:
	var pose := _sample("gs", "gs_idle", 0.0, false)
	var gl := _globals(pose)
	var g: Dictionary = gl[0]
	var at: Dictionary = gl[1]
	var gr: Quaternion = g["mixamorig_RightHand"]
	var offset: Vector3 = gr.inverse() * (at["mixamorig_LeftHand"] - at["mixamorig_RightHand"])
	offset -= SPEAR_AXIS * offset.dot(SPEAR_AXIS)  # only the side step around the shaft: the spacing along it is keyed (slide)
	_grip = {"ref": gr, "axis": gr * SPEAR_AXIS, "offset": offset,
		"turn": gr.inverse() * g["mixamorig_LeftHand"]}


## Two-bone IK of one arm toward `target` (model space), the hand then turned to `hand_rot` (model space).
func _reach(pose: Dictionary, side: String, target: Vector3, hand_rot: Quaternion) -> void:
	var arm := "mixamorig_%sArm" % side
	var fore := "mixamorig_%sForeArm" % side
	var hand := "mixamorig_%sHand" % side
	var gl := _globals(pose)
	var g: Dictionary = gl[0]
	var at: Dictionary = gl[1]
	var s: Vector3 = at[arm]
	var e: Vector3 = at[fore]
	var w: Vector3 = at[hand]
	var l1 := s.distance_to(e)
	var l2 := e.distance_to(w)
	var to := target - s
	var d := clampf(to.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.0005)
	var dir := to.normalized()
	var bend := (e - s) - dir * (e - s).dot(dir)
	if bend.length() < 0.0001:
		bend = Vector3(0, -1, -0.3) - dir * Vector3(0, -1, -0.3).dot(dir)
	bend = bend.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var e2 := s + dir * a + bend * h
	var turn_arm := Quaternion((e - s).normalized(), (e2 - s).normalized())
	var g_arm: Quaternion = turn_arm * g[arm]
	var g_fore_tmp: Quaternion = turn_arm * g[fore]
	var w_tmp := e2 + turn_arm * (w - e)
	var w_goal := s + dir * d
	var turn_fore := Quaternion((w_tmp - e2).normalized(), (w_goal - e2).normalized())
	var g_fore: Quaternion = turn_fore * g_fore_tmp
	var g_parent: Quaternion = g[_parent[arm]]
	pose[arm] = (g_parent.inverse() * g_arm).normalized()
	pose[fore] = (g_arm.inverse() * g_fore).normalized()
	pose[hand] = (g_fore.inverse() * hand_rot).normalized()


## The spear keys at t: the rear (right) hand to its grip point, turned so the shaft runs along yaw/pitch; the front (left)
## hand to its greatsword grip spot carried along, slid `slide` along the shaft.
func _spear(pose: Dictionary, spec: Dictionary, t: float) -> void:
	var keys: Array = spec["keys"]
	var k := []
	for c in 8:
		k.append(_ease_keys(keys, t, c))
	# keys are authored at the first pass's reach; the probe (greatsword idle: hands 0.11-0.15 ahead of the hips, arm 0.22
	# long) showed the spear needs to sit further out and the front hand further up the shaft
	k[3] = (0.06 * REACH_SCALE + REACH_ADD) + (float(k[3]) - 0.06) * THRUST_GAIN  # the ready grip stays, thrusts travel further
	k[6] = float(k[6]) * SLIDE_SCALE + SLIDE_ADD
	var gl := _globals(pose)
	var g: Dictionary = gl[0]
	var at: Dictionary = gl[1]
	var hips: Vector3 = at["mixamorig_Hips"]
	var yaw_turn := Quaternion.IDENTITY
	if str(spec.get("frame", "model")) == "hips":
		var fwd: Vector3 = g["mixamorig_Hips"] * Vector3.FORWARD * -1.0
		fwd.y = 0.0
		if fwd.length() > 0.001:
			yaw_turn = Quaternion(Vector3.UP, atan2(fwd.x, fwd.z))
	var grip := Vector3(hips.x, 0.0, hips.z) + yaw_turn * Vector3(k[1], k[2], k[3])
	grip.y = k[2]
	var dir: Vector3 = yaw_turn * _spear_dir(k[4], k[5])
	var gr: Quaternion = Quaternion(_grip["axis"], dir) * _grip["ref"]
	if absf(k[7]) > 0.001:
		gr = Quaternion(dir, deg_to_rad(k[7])) * gr
	_reach(pose, "Right", grip, gr)
	var left := grip + gr * (_grip["offset"] as Vector3) + dir * float(k[6])
	_reach(pose, "Left", left, gr * (_grip["turn"] as Quaternion))


## ---------------------------------------------------------------- a clip
func _pose_at(spec: Dictionary, t: float, total: float) -> Dictionary:
	var loop := bool(spec.get("loop", false))
	var pose := _segs_pose(spec["body"], t, loop)
	for side in ["L", "R"]:
		var key: String = "arm_" + str(side)
		if not spec.has(key):
			continue
		var src_t := t - float(spec.get(key + "_delay", 0.0))
		var src := _segs_pose(spec[key], maxf(src_t, 0.0) if not loop else src_t, loop)
		for b in _arm_bones("Left" if side == "L" else "Right"):
			pose[b] = src[b]
	for b in spec.get("calm", {}):
		pose[b] = (_rest_rot[b] as Quaternion).slerp(pose[b], 1.0 - float(spec["calm"][b]))
	for b in spec.get("lean", {}):
		_lean(pose, b, spec["lean"][b], t)
	if spec.has("hips"):
		var keys: Array = spec["hips"]
		pose["_hips"] = (pose["_hips"] as Vector3) + Vector3(_ease_keys(keys, t, 1), _ease_keys(keys, t, 2), _ease_keys(keys, t, 3))
	if spec.has("face"):
		_face(pose, spec["face"])
	if spec.has("spear"):
		_spear(pose, spec["spear"], t)
	return pose


## FACE: keeps the hips / chest / head turned toward the camera (card portraits look straight at the hero's front: the
## Studio sword idle turns the head ~120 degrees away, so a card showed the back of the head). Per bone [centre, half
## range] in degrees of model-space yaw (0 = facing the camera, + = to the character's left): the yaw is softly squeezed
## into centre +- half range (tanh: unchanged near the centre, never past the edge), the children carried along.
func _face(pose: Dictionary, limits: Dictionary) -> void:
	for b in ["mixamorig_Hips", "mixamorig_Spine2", "mixamorig_Head"]:
		if not limits.has(b):
			continue
		var g := _global_rots(pose)
		var d: Quaternion = g[b] * (_rest_grot[b] as Quaternion).inverse()
		var across: Vector3 = d * Vector3.RIGHT
		var yaw := rad_to_deg(atan2(-across.z, across.x))
		var c := float(limits[b][0])
		var r := float(limits[b][1])
		var want := c + r * tanh((yaw - c) / r)
		var turn := Quaternion(Vector3.UP, deg_to_rad(want - yaw))
		var p: String = _parent[b]
		var pg: Quaternion = g[p] if p != "" else Quaternion.IDENTITY
		pose[b] = (pg.inverse() * turn * g[b]).normalized()


func _compose(clip: String, spec: Dictionary) -> Dictionary:
	var total := _segs_length(spec["body"])
	var frames := int(round(total * FPS))
	var times := []
	for f in frames + 1:
		times.append(minf(f / FPS, total))
	if absf(float(times[-1]) - total) > 0.0001:
		times.append(total)
	var rots := {}
	var hips := []
	for b in _rest_rot:
		rots[b] = []
	var last := {}
	for t in times:
		var pose := _pose_at(spec, t, total)
		for b in _rest_rot:
			var q: Quaternion = pose[b]
			if last.has(b) and (last[b] as Quaternion).dot(q) < 0.0:
				q = -q  # keep the hemisphere (smooth slerp between keys)
			last[b] = q
			rots[b].append(q)
		hips.append(pose["_hips"])
	var out := Animation.new()
	out.length = total
	out.loop_mode = Animation.LOOP_LINEAR if spec.get("loop", false) else Animation.LOOP_NONE
	var keys := 0
	for b in _rest_rot:
		var reduced := Rig.reduce_keys(times, rots[b], true)
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("rig/Skeleton3D:" + b))
		for i in reduced[0].size():
			out.rotation_track_insert_key(tr, reduced[0][i], reduced[1][i])
		keys += reduced[0].size()
	var hr := Rig.reduce_keys(times, hips, false)
	var pt := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pt, NodePath("rig/Skeleton3D:mixamorig_Hips"))
	for i in hr[0].size():
		out.position_track_insert_key(pt, hr[0][i], hr[1][i])
	var meta := {"length": snappedf(total, 0.0001), "loop": bool(spec.get("loop", false))}
	for m in spec.get("marks", {}):
		meta[m] = snappedf(float(spec["marks"][m]), 0.001)
	# forward hips travel over the strike-to-finish part (the game keeps the hips in place: report it for the advance numbers)
	if spec.has("marks"):
		var a := _hips_at(hr, float(spec["marks"]["windup_end"]))
		var z := _hips_at(hr, float(spec["marks"]["finish"]))
		meta["travel"] = snappedf(z.z - a.z, 0.001)
	print("  clip ", clip, " length=", snappedf(total, 0.001), " keys=", keys + hr[0].size(), " marks=", spec.get("marks", {}))
	return {"animation": out, "marks": meta}


static func _hips_at(reduced: Array, t: float) -> Vector3:
	var ts: Array = reduced[0]
	var vs: Array = reduced[1]
	for i in range(1, ts.size()):
		if t <= float(ts[i]):
			var w := (t - float(ts[i - 1])) / maxf(float(ts[i]) - float(ts[i - 1]), 0.0001)
			return (vs[i - 1] as Vector3).lerp(vs[i], w)
	return vs[-1]


func _build_set(set_id: String, clips: Dictionary) -> void:
	print("SET ", set_id)
	var root := Node3D.new()
	root.name = "player_clips"
	var rig := Node3D.new()
	rig.name = "rig"
	root.add_child(rig)
	var skeleton := Rig.copy_skeleton(_sk)
	rig.add_child(skeleton)
	# a skeleton with no skin imports as plain nodes: one tiny skinned triangle bound to every joint (as the monster libraries)
	var skin := Skin.new()
	for i in skeleton.get_bone_count():
		skin.add_named_bind(skeleton.get_bone_name(i), skeleton.get_bone_global_rest(i).affine_inverse())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(0.001, 0, 0), Vector3(0, 0.001, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var anchor := MeshInstance3D.new()
	anchor.name = "skin_anchor"
	anchor.mesh = mesh
	anchor.skin = skin
	skeleton.add_child(anchor)
	anchor.skeleton = NodePath("..")
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	var library := AnimationLibrary.new()
	var marks := {}
	for clip in clips:
		var built := _compose(clip, clips[clip])
		library.add_animation(clip, built["animation"])
		marks[clip] = built["marks"]
	player.add_animation_library("", library)
	for node in [rig, skeleton, anchor, player]:
		node.owner = root
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	var path := OUT + "player_clips_" + set_id + ".glb"
	var err := document.append_from_scene(root, state)
	if err == OK:
		err = document.write_to_filesystem(state, ProjectSettings.globalize_path(path))
	if err == OK:
		Rig.minify_glb(path)
	var file := FileAccess.open(OUT + "player_clips_" + set_id + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(marks, " ", true) + "\n")
	file.close()
	print(set_id, ": ", path, " err=", err, " bytes=", FileAccess.get_file_as_bytes(path).size())
	root.free()


## --probe=<donor>:<clip>:<t>: hand / hips positions and the spear direction of a donor pose (to place spear keys).
func _probe(arg: String) -> void:
	var parts := arg.split(":")
	var pose := _sample(parts[0], parts[1], float(parts[2]), parts.size() > 3)
	var gl := _globals(pose)
	var g: Dictionary = gl[0]
	var at: Dictionary = gl[1]
	var hips: Vector3 = at["mixamorig_Hips"]
	for b in ["mixamorig_Hips", "mixamorig_Spine2", "mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_LeftHand", "mixamorig_RightHand", "mixamorig_Head"]:
		var p: Vector3 = at[b]
		print(b, " at ", (p * 1000).round() / 1000, " rel hips ground ", (Vector3(p.x - hips.x, p.y, p.z - hips.z) * 1000).round() / 1000)
	var d: Vector3 = (g["mixamorig_RightHand"] as Quaternion) * SPEAR_AXIS
	print("spear dir ", d, " yaw ", rad_to_deg(atan2(d.x, d.z)), " pitch ", rad_to_deg(asin(d.y)))
	print("grip offset (right frame) ", _grip["offset"], " len ", (_grip["offset"] as Vector3).length())
	var fwd: Vector3 = g["mixamorig_Hips"] * Vector3(0, 0, 1)
	print("hips forward ", fwd, " yaw ", rad_to_deg(atan2(fwd.x, fwd.z)))
