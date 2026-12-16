extends RefCounted
## Design tokens of the Class Card screen (docs/ui/class_card_ui_handoff.md §5, §7, §8, §11, §12).
## Every colour, size, string and art path of client/card_deck_screen.gd and client/card_portrait.gd lives
## here (tests/test_ui_tokens.gd checks that the screens hold none of their own).
## Sizes are at the 1920x1080 reference; the screen multiplies them by its scale.
## FINAL ART: drop the PNGs of §12 into ART_DIR with the names of the table; every skin() / tex() call below
## uses the file when it exists and falls back to the flat placeholder when it does not.

const InkUi := preload("res://client/ink_ui.gd")

const ART_DIR := "res://art/ui/class_cards/"  ## the one path the real art is read from
## Hub look (Boss 2026-11-11): Taviraj for titles / plates, Sarabun for body text (both in art/fonts/).
const FONT_DISPLAY_PATH := "res://art/fonts/Taviraj-SemiBold.woff2"
const FONT_MEDIUM_PATH := "res://art/fonts/Sarabun-SemiBold.woff2"

# ------------------------------------------------------------------ palette (§5.2)
const INK := Color("1B1530")
const SKY_TOP := Color("7FC8FF")
const SKY_BOTTOM := Color("FFE1B8")
const CLOUD := Color("FFFFFF")
const CLOUD_SHADOW := Color("CFE4FF")
const PAPER := Color("FFF6E6")
const PAPER_SHADOW := Color("F0D9B5")
const NIGHT := Color("3B3266")
const FRAME := Color("FFD35C")
const FRAME_SHADOW := Color("E8A93A")
const FRAME_LIGHT := Color("FFF2B0")
const ACTION := Color("FF7A2F")
const ACTION_SHADOW := Color("D9531A")
const ACTION_LIGHT := Color("FFC08A")
const DISABLED := Color("B9B3C9")
const DISABLED_SHADOW := Color("8F88A6")
const ERROR := Color("FF5A6E")
const TEXT_DARK := Color("1B1530")
const TEXT_LIGHT := Color("FFFFFF")
const ADD_GREEN := Color("6CCF5A")
const FOCUS := Color("FFFFFF")
const STICKER_SHADOW := Color(0.106, 0.082, 0.188, 0.35)  ## ink at 35%
const FLASH := Color("FFFFFF")
const SLATE := Color("6E7892")
const BORDER_OUTER := Color("D5D9E0")  ## card border, light grey: outer line
const BORDER_INNER := Color("B8BEC9")  ## inner line
const SLATE_PLATE := Color("2B3347")  ## name plate and badge base
const NAVY := Color("141A2E")  ## card backdrop base
const BACKDROP_MIX_TOP := 0.30  ## how much of the class accent tints the flat backdrop (top, bottom)
const BACKDROP_MIX_BOTTOM := 0.08
const BACKDROP_ART_PREFIX := "card_backdrop_"  ## ART_DIR + prefix + class id + ".png" replaces the flat backdrop when it exists

## Class accents (Boss 2026-11-11 plain card look). "base" is the accent; "emblem" is the placeholder glyph until
## card_emblem_<class>.png exists.
const CLASSES := {
	"sword_shield": {"base": Color("3F7FA6"), "shadow": Color("2B5C7A"), "light": Color("8DB8D2"), "emblem": "SS"},
	"greatsword": {"base": Color("A8473F"), "shadow": Color("7C302A"), "light": Color("D89A94"), "emblem": "GS"},
	"longbow": {"base": Color("5E8F57"), "shadow": Color("416A3C"), "light": Color("A3C79E"), "emblem": "LB"},
	"magic": {"base": Color("7B65B0"), "shadow": Color("574780"), "light": Color("B7A8D8"), "emblem": "MG"},
}
const CLASS_FALLBACK := {"base": Color("B9B3C9"), "shadow": Color("8F88A6"), "light": Color("E6E2F0"), "emblem": "?"}

# ------------------------------------------------------------------ type scale (§5.4, at 1080p)
const FONT_SCREEN_TITLE := 40
const FONT_CARD_NAME := 22
const FONT_EDITOR_NAME := 34
const FONT_FIGHT := 36
const FONT_TAB := 22
const FONT_OPTION := 18
const FONT_HINT := 18
const FONT_STICKER := 22
const FONT_MIN := 16  ## text never shrinks below this on screen

# ------------------------------------------------------------------ outlines (§5.1)
const OUTLINE_FRAME := 7
const OUTLINE_BUTTON := 4
const OUTLINE_PRIMARY := 5
const OUTLINE_ICON := 3
const OUTLINE_TEXT := 4
const OUTLINE_TEXT_SMALL := 3
const SHADOW_DROP := 6
const FOCUS_WIDTH := 4

# ------------------------------------------------------------------ layout (§6, §7) at 1920x1080
const REF_SIZE := Vector2(1920.0, 1080.0)
const SAFE := Vector2(48.0, 32.0)
const CARD_SIZE := Vector2(220.0, 308.0)
const CARD_GAP := 48.0
const CARD_MIN_WIDTH := 170.0  ## §15: with 5-6 cards the row shrinks to this, then scrolls
const CARD_FAN_ROTATION: Array[float] = [-6.0, -2.0, 2.0, 6.0]
const CARD_FAN_DROP: Array[float] = [12.0, 0.0, 0.0, 12.0]
const CARD_TOP := 180.0
# Card frame (client/card_frame.gd), sizes at the 220 px wide card
const CARD_RADIUS := 22.0  ## corner radius
const CARD_LINE_OUTER := 5.0
const CARD_LINE_INNER := 2.5
const CARD_LINE_GAP := 4.0
const CARD_NOTCH_HALF := 12.0  ## notch at top centre of the border lines
const CARD_NOTCH_DEPTH := 5.0
const CARD_WINDOW_INSET := 12.0  ## portrait window distance from the card edge
const CARD_PLATE_H := 40.0  ## name plate height
const CARD_PLATE_LINE := 2.0  ## class accent line on top of the plate
const CARD_BADGE := Vector2(50.0, 58.0)  ## shield hexagon, top left
const CARD_BADGE_MARGIN := 13.0
const CARD_BADGE_LINE := 2.5
const CARD_ARC_STEPS := 8  ## segments per rounded corner
const CARD_BADGE_SHOULDER := 0.14  ## hexagon shoulder drop and lower point, as fractions of the badge height
const CARD_BADGE_WAIST := 0.62
const CARD_NUMBER := 30.0  ## numeric badge slot, top right
const CARD_NUMBER_RADIUS := 0.3  ## corner radius as a fraction of the slot
const CARD_NUMBER_FILL_ALPHA := 0.6
const CARD_EMBLEM_TEXT_MIN_UNIT := 0.5  ## below this card scale the emblem letters are left out
const CARD_RING_PAD := 6.0
const CARD_RING_WIDTH := 4.0
const EDITOR_CARD := Vector2(420.0, 588.0)
const EDITOR_CARD_POS := Vector2(120.0, 140.0)
const EDITOR_SHEET_POS := Vector2(620.0, 140.0)
const EDITOR_SHEET_SIZE := Vector2(1180.0, 760.0)
const STRIP_CARD := Vector2(88.0, 124.0)
const STRIP_GAP := 16.0
const SQUAD_BAR := Vector2(900.0, 180.0)
const SQUAD_BAR_POS := Vector2(48.0, 820.0)
const SQUAD_SLOT := Vector2(140.0, 150.0)
const SQUAD_SLOT_GAP := 24.0
const FIGHT_SIZE := Vector2(400.0, 120.0)
const TOP_BAR_H := 72.0
const ICON_BUTTON := 64.0
const ICON_GAP := 16.0
const PILL_H := 64.0
const BUBBLE := 96.0
const BUBBLE_GAP := 24.0
const BLOB := 56.0
const STICKER_BUTTON := 48.0
const SLOT_REMOVE := 40.0
const OUTFIT_TILE := Vector2(220.0, 280.0)
const SKILL_SOCKET := 140.0
const PICKER_SIZE := Vector2(480.0, 420.0)
const TOAST_H := 56.0
const TOAST_SECONDS := 2.5
const PHONE_ASPECT := 2.0  ## width/height from here on counts as a phone landscape (§7.3)
const PHONE_CARD := Vector2(190.0, 266.0)
const PHONE_CARD_GAP := 32.0
const PHONE_FIGHT := Vector2(340.0, 110.0)
const PHONE_SQUAD_W := 760.0
const PHONE_EDITOR_CARD := Vector2(340.0, 476.0)
const PHONE_BUBBLE := 84.0
const MIN_TOUCH := 56.0
const SCALE_MIN := 0.45
const SCALE_MAX := 1.5

# ------------------------------------------------------------------ motion (§9, §10)
const BOB_PIXELS := 4.0
const BOB_SECONDS := 2.5
const BOB_OFFSET := 0.4
const SQUASH := 0.03
const SHINE_EVERY := 5.0
const HOVER_LIFT := 10.0
const HOVER_SECONDS := 0.18
const TILT_MAX := 8.0
# Holo card (the card the pointer or focus is on): foil sheen, tilt parallax and sparkles. See client/card_holo.gd.
const HOLO_SMOOTH := 10.0  ## how fast the tilt follows the pointer (per second)
const HOLO_SWAY := Vector2(0.35, 0.2)  ## idle sway (-1..1 tilt) while focused without a pointer
const HOLO_SWAY_SPEED := Vector2(0.8, 0.6)
# Card depth layers (Boss 2026-11-11 "living inside the card"): base, backdrop art, holo, lines, the 3D character
# (clipped by the outer card shape only, so it can cross the inner lines), then badge / number / name plate.
const BACKDROP_PARALLAX := 0.022  ## backdrop shift AGAINST the tilt, as a fraction of the card (UV)
const BACKDROP_ART_ZOOM := 1.06  ## the art is drawn this much bigger than the window so the shift never shows an edge
const FIGURE_PARALLAX := 0.05  ## character shift WITH the tilt, as a fraction of the card size (more than the backdrop)
const FIGURE_SHADOW_FOLLOW := 0.45  ## the character's shadow sits on the backdrop: it follows the character this much
const FIGURE_SHADOW_DROP := Vector2(4.0, 6.0)  ## shadow offset at the 220 px card
const FIGURE_SHADOW_BLUR := 2.5  ## texture pixels
const FIGURE_SHADOW_COLOR := Color(0.02, 0.03, 0.07, 0.62)
const FIGURE_HALO_COLOR := Color(0.02, 0.03, 0.07, 0.42)  ## soft dark halo behind the body
const FIGURE_HALO_CLEAR := Color(0.02, 0.03, 0.07, 0.0)
const FIGURE_HALO_CENTER := Vector2(0.5, 0.5)  ## fractions of the card
const FIGURE_HALO_SIZE := Vector2(1.0, 0.78)
const VIGNETTE_COLOR := Color(0.03, 0.04, 0.09, 0.7)  ## backdrop edge darkening
const VIGNETTE_CLEAR := Color(0.03, 0.04, 0.09, 0.0)
const VIGNETTE_INNER := 0.45  ## the vignette starts at this fraction of the radius
const HOLO_SHEEN := 0.10
const HOLO_RAINBOW := 0.16
const HOLO_STREAK := 0.30
const HOLO_EDGE := 0.40
## Editor card (always-on foil): weaker so the backdrop art reads, still a visible subtle foil.
const HOLO_EDITOR_SCALE := 0.45
const HOLO_FADE_SECONDS := 0.2
const HOLO_SPARKLES := 8
const HOLO_SPARKLE_SECONDS := 1.6
const HOLO_SPARKLE_SIZE := 26.0
const HOLO_SPARKLE_COLOR := Color(1.0, 0.97, 0.8, 0.9)
const HOLO_DOT_COLOR := Color(1.0, 1.0, 1.0, 1.0)  ## sparkle dot texture: opaque centre
const HOLO_DOT_CLEAR := Color(1.0, 1.0, 1.0, 0.0)
const SELECT_SCALE := 1.15
const SELECT_SETTLE := 1.1
const SELECT_SECONDS := 0.22
const EDITOR_SHEET_SECONDS := 0.25
const WIGGLE_DEGREES := 3.0
const WIGGLE_SECONDS := 0.2
const SHAKE_PIXELS := 8.0
const SHAKE_SECONDS := 0.25
const FADE_SECONDS := 0.15  ## reduced motion: transitions become this fade
const CLOUD_SPEED := 8.0
const CLOUD_Y: Array[float] = [0.10, 0.36, 0.60, 0.22]  ## fractions of the screen height
const CLOUD_WIDTH: Array[float] = [420.0, 320.0, 520.0, 360.0]
const CLOUD_HEIGHT := 120.0
const CLOUD_FADE := 0.9
const INTRO_SECONDS := 0.3  ## coming back from a fight: the cards bob in
const INTRO_RISE := 24.0
const SQUAD_BAR_LABEL_W := 90.0
# FIGHT loading overlay (client/fight_loading.gd, Boss 2026-11-14: replaces the card summon). Sizes at 1080; the bar
# colours are the web loading page's bar (tools/web/play_template.html, #gate progress).
const FIGHT_LOAD_BOARD := Vector2(900.0, 210.0)  ## the carved wood board
const FIGHT_LOAD_BOARD_K := 0.5  ## board rim art px -> reference px
const FIGHT_LOAD_RIBBON := Vector2(640.0, 181.0)  ## the parchment title ribbon (the web page's ZORX ribbon size)
const FIGHT_LOAD_RIBBON_OVER := 0.62  ## how much of the ribbon height sits above the board top
const FIGHT_LOAD_BAR_H := 52.0
const FIGHT_LOAD_BAR_PAD := 70.0  ## bar inset from the board sides
const FIGHT_LOAD_BAR_Y := 0.5  ## bar centre, of the board height
const FIGHT_LOAD_FILL_INSET := Vector2(0.42, 0.27)  ## the fill inside the pill groove, of the bar height (x, y)
const FIGHT_LOAD_CAPTION_GAP := 6.0
const FIGHT_LOAD_FONT_TITLE := 44
const FIGHT_LOAD_FONT_CAPTION := 22
const FIGHT_LOAD_GOLD_TOP := Color("FBE7AE")
const FIGHT_LOAD_GOLD_MID := Color("E3B75E")
const FIGHT_LOAD_GOLD_LOW := Color("A8742F")
const FIGHT_LOAD_GOLD_EDGE := Color("7A4F1D")
const FIGHT_LOAD_GOLD_SHINE := Color("FFF4CF")
const FIGHT_LOAD_STRIPE := Color(1.0, 1.0, 1.0, 0.55)  ## connecting: the moving gold stripes (tint over the gold wash)
const FIGHT_LOAD_STRIPE_SPEED := 0.8  ## stripe cycles per second (still with reduced motion)
const FIGHT_LOAD_BUILD_CREEP := 0.01  ## bar creep per frame while the stage builds its first frames
const FIGHT_LOAD_BUILD_FRAMES := 240  ## the overlay leaves after this many stage frames even without a "presented" mark
const FIGHT_LOAD_CONNECT_SECONDS := 20.0  ## online: give up waiting for the room after this long

# ------------------------------------------------------------------ hub (docs/ui/hub_layout_spec.md, Boss 2026-11-11)
## Leather / parchment palette of the approved v10 art.
const HUB_INK := Color("3A2414")  ## dark brown text on parchment
const HUB_SILHOUETTE := Color("24180F")  ## an unowned gacha portrait, crushed to a dark shape
const HUB_CREAM := Color("F0E2C4")  ## light text over the night scene
const HUB_MUTED := Color("D9C8A6")  ## secondary light text
const HUB_SLOT_TEXT := Color("8C7458")  ## empty slot names on dark leather
const HUB_TAB_IDLE := Color("6A5038")  ## inactive tab label
const HUB_UNDERLINE := Color("7A2E1C")  ## active tab underline
const HUB_OUTLINE := Color("120C08")  ## dark outline of light text
const HUB_BADGE := Color("C8372D")  ## notification disc
const HUB_BADGE_RING := Color("2A140C")
const HUB_BADGE_TEXT := Color("FFFFFF")
const HUB_GOLD_EDGE := Color("B98A4E")
const HUB_PILL := Color(0.149, 0.086, 0.047, 0.9)  ## gold counter back
const HUB_GLOW := Color(1.0, 0.75, 0.42, 0.75)  ## hover glow / squad card glow
const HUB_SCENE_DIM := Color(0.031, 0.039, 0.078, 0.0)  ## over the background (the carved backdrop is already dark)
const HUB_FIGHT_GLOW := Color(1.0, 0.59, 0.27, 0.8)
const HUB_HOVER := Color(1.12, 1.06, 0.96)  ## menu plate brightened on hover / focus
const HUB_PRESSED := Color(0.92, 0.92, 0.92)  ## pressed: 8% darker
const HUB_LOCKED := Color(0.6, 0.58, 0.56)  ## locked: darkened (plus the grey shader)
const HUB_GHOST := Color(1.0, 1.0, 1.0, 0.45)  ## the off-hand mirror of a two-handed weapon (Boss 2026-12-10): faint, clearly not a worn piece
const HUB_DIM := Color(0.024, 0.016, 0.008, 0.62)  ## behind a panel over the hub
const HUB_CHAR_DIM := Color(0.024, 0.016, 0.008, 0.47)  ## over the background of the character screen
const HUB_PAPER := Color("F3E6C8")  ## details box parchment
const HUB_PAPER_EDGE := Color("B98A4E")
const HUB_LEATHER := Color("5A3420")
const HUB_LEATHER_EDGE := Color("2A140C")
const HUB_BAR_BACK := Color("4A2C1A")  ## durability bar
const HUB_BAR_FILL := Color("D4A866")
const HUB_BAR_LOW := Color("C8372D")
const HUB_STAT_STRIP := Color(0.07, 0.05, 0.04, 0.78)
const HUB_TIER: Array[Color] = [Color("E8E2D4"), Color("5A8FD8"), Color("A06AD8"), Color("E0A83A")]  ## pips 1..4
const HUB_BOSS_GOLD := Color("FFB21E")  ## boss-drop piece: its cell frame + corner marks on dark leather (Boss 2026-11-21)
const HUB_BOSS_TEXT := Color("8A5A00")  ## boss-drop piece: its name and boss option on parchment (dark gold, >= 4.5:1 on HUB_PAPER)
const HUB_SUBTEXT := Color("3E6CB8")  ## slot · tier line
const HUB_REFINE := Color("FFE7A8")  ## "+N" on slots
const HUB_GOOD := Color("2E7D32")
const HUB_BAD := Color("B3261E")
const HUB_WINDOW_BOTTOM := Color(0.094, 0.07, 0.055)  ## card window gradient bottom (top = class accent)
const HUB_WINDOW_LOCKED := Color(0.16, 0.16, 0.16)
const HUB_CLEAR := Color(0.0, 0.0, 0.0, 0.0)
const HUB_WHITE := Color(1.0, 1.0, 1.0, 1.0)

## Art (ART_DIR + name + ".png"); imported from art_source/ui/class_cards/v10 (Boss accepted 2026-11-11).
const HUB_BG := "hub_bg_ruins"
const HUB_CARD_FRAME_PREFIX := "card_frame_"  ## + class id
const HUB_MENU_PLATE := "hub_menu_plate"
const HUB_ICON_PREFIX := "hub_icon_"  ## + service icon id
const HUB_TRAY := "hub_squad_tray"
const HUB_FIGHT := "hub_fight_button"
const HUB_PANEL := "hub_panel_tabs"
const HUB_SLOT := "equip_slot_normal"
const HUB_SLOT_SELECTED := "equip_slot_selected"
const HUB_SYS_PREFIX := "hub_sys_"  ## settings | back | gold | account

## Carved-wood hub (Boss target art_source/boss_refs/hub_inkwash_2026-11-14/hub_TARGET_carved.png, 2026-11-14).
## Codex art cut to RGBA in art/ui/hub_carved/ (sources: art_source/codex_review/hub_target_build_2026-11-14/).
const CARVED_DIR := "res://art/ui/hub_carved/"
const CARVED_BG := "backdrop"
const CARVED_FRAME_PREFIX := "frame_"  ## + class id
const CARVED_WINDOW_PREFIX := "window_"  ## + class id: the inked watercolour class scene behind the live character
const CARVED_ICON_PREFIX := "icon_"  ## + service icon id, class id, "gear" or "profile"
const CARVED_PLAQUE := "menu_plaque"
const CARVED_MEDALLION := "medallion"
const CARVED_TITLE := "title_ribbon"
const CARVED_PILL := "pill"
const CARVED_ROUND := "round_button"
const CARVED_COIN := "coin"
const CARVED_FIGHT := "fight_plaque"
const CARVED_FIGHT_RIBBON := "fight_ribbon"
const CARVED_STAGE := "stage_pill"
const CARVED_HINT := "hint_ribbon"
## Horizontal 3-slice end caps of the strips (client/carved_strip.gd), in art px.
const CARVED_PILL_CAP := 110.0
const CARVED_STAGE_CAP := 60.0
const CARVED_RIBBON_CAP := 40.0
const CARVED_PLAQUE_CAP := Vector2(60.0, 120.0)  ## menu plaque: left, right (the arrow tip)
const CARVED_FIGHT_RIBBON_CAP := 180.0
## Left menu entry: the round medallion over the left end of the arrow plaque, fractions of the entry width / height.
const CARVED_MENU_MEDAL := 0.29  ## medallion diameter, of the entry width
const CARVED_MENU_MEDAL_X := 0.145  ## medallion centre x
const CARVED_MENU_PLAQUE_X := 0.16  ## plaque left edge
const CARVED_MENU_PLAQUE_H := 0.6  ## plaque height, of the entry height
const CARVED_MENU_ICON := 0.6  ## icon box, of the medallion
const CARVED_MENU_LABEL := Vector2(0.32, 0.9)  ## label from / to
const CARVED_ROUND_ICON := 0.54  ## gear / profile icon, of the round button
const CARVED_TITLE_SIZE := Vector2(448.0, 125.0)  ## the MY CARDS ribbon at 1080
const CARVED_TITLE_X := 43.0  ## from the screen edge (plus a device notch inset)
const CARVED_TITLE_Y := 21.0
const CARVED_TITLE_TEXT := Rect2(0.13, 0.08, 0.74, 0.58)  ## title text box on the ribbon
const CARVED_TOP_PILL_H := 59.0  ## Online / Play online / gold pills at 1080
const CARVED_SYS_SIZE := 99.0  ## round gear / profile buttons
const CARVED_SYS_X := 55.0  ## the last round button from the side edge
const CARVED_SYS_GAP := 30.0
const CARVED_SYS_Y := 15.0
const CARVED_GOLD_SIZE := Vector2(244.0, 58.0)
const CARVED_GOLD_GAP := 53.0  ## gold pill to the first round button
const CARVED_ONLINE_W := 224.0  ## the Play online pill
const CARVED_ONLINE_GAP := 56.0  ## Play online pill to the gold pill
const CARVED_STATUS_RIGHT := 1100.0  ## Online status pill: its centre, from the right screen edge
const CARVED_COIN_SIZE := 61.0
const CARVED_HINT_H := 52.0
const CARVED_HINT_W := 1150.0
const CARVED_HINT_X := 680.0  ## from the screen edge (plus a device notch inset)
const CARVED_HINT_PAD := 60.0  ## text clear of the folded ends
const CARVED_STAGE_H := 56.0
const CARVED_STAGE_W := 373.0
const CARVED_STAGE_DROP := 0.0  ## stage pill centre below the plaque art top, of the plaque height
const CARVED_FIGHT_RIBBON_SIZE := Vector2(389.0, 76.0)
const CARVED_FIGHT_RIBBON_Y := 0.83  ## ribbon centre, fraction of the plaque height
const CARVED_FIGHT_BOTTOM := 43.0  ## plaque art bottom above the screen bottom
const CARVED_FIGHT_X := 70.0  ## plaque right edge from the side edge
## Carved hub type sizes (at 1080; the target's lettering is bigger than the leather hub's)
const CARVED_FONT_CARD_NAME := 30
const CARVED_FONT_CARD_PLATE := 25
const CARVED_FONT_MENU := 40
const CARVED_FONT_HINT := 24
const CARVED_FONT_STAGE := 25
const CARVED_FONT_LOADING := 25
const CARVED_FONT_ONLINE := 26
const CARVED_BADGE_CARD := 0.16  ## card corner medallion (the locked padlock) edge, of the card width
const CARVED_BADGE_CARD_AT := Vector2(0.105, 0.17)
const HUB_DECK_PHONE_SAFE_X := 0.0  ## the hub's own extra phone inset (the target uses the full width); the device safe area still applies
## Hub quest tracker (Boss 2026-11-18): a parchment inset under the side menu, left of the squad tray (sizes at
## 1080, like the rest of the hub)
const HUB_QUEST_GAP := 14.0  ## clear of the menu and the tray
const HUB_QUEST_MIN := Vector2(300.0, 96.0)  ## less room than this: the tracker hides (it never overlaps)
const HUB_QUEST_MAX_W := 760.0
const HUB_QUEST_PAD := 22.0
const HUB_QUEST_CHEVRON := 44.0
const HUB_QUEST_SCREEN_MIN := 12.0  ## tracker text never under this many window px (a phone shrinks the hub to ~0.54)
const FONT_HUB_QUEST_LINE := 23
const FONT_HUB_QUEST_ROW_TITLE := 30  ## a quest's name on the Quests panel row
## Hub card level (Boss 2026-11-19): which of the three looks shows each card's level on the My Cards hub.
## 0 = off, 1 = the bottom plate split ("SQUAD 1" left, "Lv 10" right, ink on the parchment), 2 = a dark carved tab
## hanging under the bottom plate (the squad tray's number tab), 3 = a small carved medallion seal on the bottom
## plate's right end. A dev switch: env ZORX_HUB_LEVEL_STYLE=0..3 overrides it.
const HUB_LEVEL_STYLE_DEFAULT := 2  # Boss 2026-11-19 picked option 2 (hanging carved tab)
static var hub_level_style := HUB_LEVEL_STYLE_DEFAULT if OS.get_environment("ZORX_HUB_LEVEL_STYLE").is_empty() else clampi(int(OS.get_environment("ZORX_HUB_LEVEL_STYLE")), 0, 3)
const HUB_LEVEL_SCREEN_MIN := 12.0  ## the level never under this many window px (same rule as the quest tracker)
## 1: plate split. The plate's flat face (x from / to, of the card width): the level takes what its text needs on the
## right, a dot, and the squad text gets the rest on the left.
const HUB_LEVEL_PLATE_FACE := Vector2(0.25, 0.79)
const HUB_LEVEL_PLATE_GAP := 0.6  ## dot box width, of the text px
## 2: hanging tab (art/ui/hub_carved/stage_pill.png 3-sliced), centred under the bottom plate, cream "Lv N".
const HUB_LEVEL_TAB_H := 0.068  ## of the card height (grows on phones so the text stays >= 12 window px)
const HUB_LEVEL_TAB_RISE := 0.35  ## share of the tab over the card's bottom rail (the rest hangs below the card)
const HUB_LEVEL_TAB_PAD := 0.75  ## side padding, of the tab height
const CARVED_FONT_LEVEL_TAB := 24
## 3: medallion seal (art/ui/hub_carved/medallion.png, the side menu's) on the right end of the bottom plate.
const HUB_LEVEL_MEDAL := 0.155  ## diameter, of the card width
const HUB_LEVEL_MEDAL_AT := Vector2(0.84, 0.925)  ## centre, of the card size (its top stays on the frame, under the window)
const HUB_LEVEL_MEDAL_TEXT := 0.62  ## the number box, of the diameter
const CARVED_FONT_LEVEL_MEDAL := 30
const HUB_STAGE_CHEVRON := 0.5  ## the "tap me" chevron on the stage strip over FIGHT, of the strip height
const HUB_STAGE_HOVER := Color(1.12, 1.08, 0.98)  ## the stage strip under the pointer (it is a button to the map)


static func carved(art_name: String) -> Texture2D:
	var path := CARVED_DIR + art_name + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A carved art picture scaled to its rect (keep_aspect: centred, uniform), never takes clicks.
static func carved_rect(art_name: String, keep_aspect: bool = false) -> TextureRect:
	var r := TextureRect.new()
	r.texture = carved(art_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if keep_aspect else TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Height / width of a carved art file (fallback when missing).
static func carved_aspect(art_name: String, fallback: float) -> float:
	var art := carved(art_name)
	return float(art.get_height()) / float(art.get_width()) if art != null else fallback

## Side menu, most used first (spec §2). icon = HUB_ICON_PREFIX + icon.
const HUB_SERVICES: Array[Dictionary] = [
	{"id": "blacksmith", "icon": "blacksmith"}, {"id": "shop", "icon": "shop"}, {"id": "tailor", "icon": "tailor"},
	{"id": "storage", "icon": "storage"}, {"id": "quests", "icon": "quest"},
]
const HUB_STAGE_FILE := "res://data/journeys/goblin_waves.json"  ## the stage name over FIGHT (its "name")

# Fonts (at the 1080 reference)
const FONT_HUB_TITLE := 52
const FONT_HUB_MENU := 34
const FONT_HUB_MENU_SUB := 18
const FONT_HUB_CARD_NAME := 24
const FONT_HUB_SQUAD := 18
const FONT_HUB_LOCKED := 36
const FONT_HUB_HINT := 22
const FONT_HUB_FIGHT := 64
const FONT_HUB_STAGE := 22
const FONT_HUB_GOLD := 28
const FONT_HUB_BADGE := 20
const FONT_HUB_TRAY_NUM := 23
const FONT_HUB_TRAY_ADD := 18
const FONT_HUB_PANEL_TITLE := 44
const FONT_HUB_BODY := 26
const FONT_CHAR_TITLE := 52
const FONT_CHAR_SWITCH := 20
const FONT_CHAR_TAB := 30
const FONT_CHAR_ITEM := 34
const FONT_CHAR_LINE := 22
const FONT_CHAR_SLOT := 16
const FONT_CHAR_STAT := 18
const FONT_CHAR_BUTTON := 26
## Phone panels (Boss 2026-12-15). At 844x390 the canvas is about 1558x720, so scale_for is 2/3, and the
## window draws that canvas at 390/720. A design size of 34 lands near 12 real px; 44 lands near 16.
## Desktop tokens above stay as they are. panel_font() picks these only when the screen is a phone.
const FONT_PANEL_BODY_PHONE := 34
const FONT_PANEL_TITLE_PHONE := 44
const PHONE_TEXT_FLOOR := 23  ## logical px; about 12 real px once the phone stretch is applied
const OUTLINE_HUB := 3

# Layout at the 1920x1080 reference
const HUB_SAFE := Vector2(40.0, 24.0)
const HUB_PHONE_SAFE_X := 132.0  ## extra side inset on phones (notch / rounded corners)
const HUB_TITLE_Y := 64.0  ## title line centre
const HUB_SYS_SIZE := 80.0
const HUB_SYS_PHONE := 96.0  ## phones: bigger system buttons (spec §1)
const HUB_SYS_Y := 26.0
const HUB_SYS_GAP := 16.0
const HUB_GOLD_SIZE := Vector2(184.0, 54.0)
const HUB_GOLD_GAP := 70.0  ## between the gold counter and the system buttons
const HUB_MENU_X := 58.0  ## from the side edge (or the phone safe inset)
const HUB_MENU_Y := 154.0  ## carved target 2026-11-14: the menu fills 154..824 at 1080 (first plate top .. last plate bottom)
const HUB_MENU_ENTRY := Vector2(372.0, 110.0)  ## the plate (art aspect 1458x423 -> 300x87, centred in 100)
const HUB_MENU_STEP := 140.0  ## 5 entries (Relics removed, Boss 2026-11-14) spread evenly over the old 6-entry band: 112 x 5 / 4
const HUB_MENU_HOVER_SHIFT := 6.0
const HUB_MENU_PRESS_SHIFT := 2.0
const HUB_MENU_ICON_SCALE := 1.05  ## medallion height / plate height
const HUB_MENU_ICON_X := 0.135  ## medallion centre, fraction of the plate width
const HUB_MENU_LABEL := Vector2(0.27, 0.93)  ## parchment label from/to, fractions of the plate width
const HUB_MENU_PRESS_ICON := 0.96
const HUB_BADGE_R := 17.0
const HUB_BADGE_AT := Vector2(0.235, 0.12)  ## badge centre on the plate
const HUB_CARD_AREA_X := 569.0  ## the card row starts right of the menu (from the side edge)
const HUB_CARD_AREA_RIGHT := 205.0  ## the row ends this far in from the right side edge (the target leaves the towers open)
const HUB_CARD := Vector2(369.0, 505.0)  ## carved frame art 768x1052
const HUB_CARD_GAP := 30.0
const HUB_CARD_MIN_W := 240.0
const HUB_PHONE_CARD_GROW := 1.12  ## phones: cards a little bigger when the row has room (names stay readable)
const HUB_CARD_TOP := 122.0
const HUB_CARD_LIFT := 0.0  ## squad cards sit level with the rest (carved target: one even row)
const HUB_CARD_FOCUS_LIFT := 8.0
const HUB_GLOW_PAD := 16.0
const HUB_HINT_Y := 659.0
const HUB_TRAY_X := 576.0  ## from the side edge (or the phone safe inset)
const HUB_TRAY_W := 880.0
const HUB_TRAY_BOTTOM := 34.0
const HUB_FIGHT_W := 587.0
const HUB_FIGHT_MIN_W := 300.0
const HUB_FIGHT_RIGHT := 40.0
const HUB_FIGHT_TEXT := Vector2(0.537, 0.49)  ## label centre, fraction of the plaque art (its parchment face)
const HUB_FIGHT_TEXT_W := 0.62
## Card frame window (the hole in hub_carved/frame_<class>.png, 768x1052), as fractions of the card. The window art and
## the live character are drawn a little bigger (HUB_CARD_WINDOW_BLEED) so no gap shows under the carved inner edge.
const HUB_CARD_WINDOW := Rect2(0.0924, 0.1625, 0.8165, 0.7016)
const HUB_CARD_WINDOW_BLEED := 0.012  ## of the card width, each side
## Hub card character (carved target: framed tightly): the portrait view is this much taller than the window and
## starts HUB_FIGURE_RAISE (of the window height) above it, so the head fills the window and the feet run under the plate.
const HUB_FIGURE_GROW := 1.22
const HUB_FIGURE_RAISE := 0.06
const HUB_CARD_WINDOW_RADIUS := 0.07  ## of the card width
const HUB_CARD_NAME := Rect2(0.2, 0.06, 0.6, 0.085)  ## top ribbon text box
const HUB_CARD_SQUAD := Rect2(0.27, 0.888, 0.46, 0.072)  ## bottom carved plate text box
const HUB_CARD_LOCK_Y := 0.47
const HUB_CARD_PLATE_TAP := 0.16  ## squad tap area: the bottom fraction of the card
## Hub card depth on hover / focus / tap (Boss 2026-11-12 option A): the whole card turns in perspective toward the
## pointer (client/card_tilt.gdshader), the backdrop slides against the tilt, the character with it, the frame stays.
const HUB_TILT_ANGLE := Vector2(0.17, 0.12)  ## radians at full tilt: yaw (x), pitch (y); about 10 and 7 degrees
const HUB_TILT_FOCAL := 1.7  ## perspective distance, in card widths (smaller = stronger perspective)
const HUB_TILT_SMOOTH := 9.0  ## how fast the tilt follows the pointer and eases back (per second)
const HUB_TILT_TAP_SECONDS := 0.7  ## touch: a tap tilts the card toward the touch point this long
const HUB_TAP_OPEN_SECONDS := 0.3  ## touch: a press shorter than this that barely moved opens the card; longer = just look
const HUB_TAP_SLOP := 12.0  ## touch: px (unscaled) a finger may move and still count as a tap
const HUB_TILT_SWAY := Vector2(0.45, 0.25)  ## keyboard / gamepad focus without a pointer: slow sway (-1..1)
const HUB_TILT_SWAY_SPEED := Vector2(0.9, 0.7)
const HUB_BACK_PARALLAX := 0.05  ## backdrop shift AGAINST the tilt, fraction of the window size
const HUB_BACK_ZOOM := 1.12  ## the backdrop is drawn this much bigger than the window so the shift never shows an edge
const HUB_FIGURE_PARALLAX := 0.055  ## character shift WITH the tilt, fraction of the window size
const HUB_BACK_GLOW_SIZE := Vector2(1.1, 0.75)  ## soft class-tinted light behind the character, fraction of the window
const HUB_BACK_GLOW_AT := Vector2(0.5, 0.36)  ## its centre
const HUB_BACK_GLOW_ALPHA := 0.4
## Painted depth scene in the card window (Boss 2026-11-13, client/card_scene_layers.gd): far, mid, contact shadow,
## the character, near. Layers are 1000x1460; they sit centred on the 904x1320 frame window (WIN = 60,150-964,1470
## on the 1024x1536 frame) as in art_source/ui/class_cards/v11/card_scene/_preview_all_near_raised.png, the
## ~5% overscan per side hides the edges while they slide.
const SCENE_ART_DIR := "res://art/ui/class_cards/scene/"  ## + class id + "_far|_mid|_near.png"
const SCENE_LAYER := Vector2(1000.0, 1460.0)
const SCENE_WINDOW := Vector2(904.0, 1320.0)
const SCENE_FAR_PARALLAX := 0.03  ## far shift AGAINST the tilt, fraction of the window
const SCENE_MID_PARALLAX := 0.015  ## mid shift against the tilt
const SCENE_NEAR_PARALLAX := 0.02  ## near shift WITH the tilt
const SCENE_NEAR_RAISE := 110.0  ## near layer lifted this many layer px so the bottom nameplate does not hide it
const SCENE_NEAR_EXTEND := 0.12  ## the near ground's last row is stretched this much (of the layer) below it
const SCENE_SHADOW_SIZE := Vector2(0.46, 0.065)  ## contact shadow ellipse under the feet, fraction of the window
const SCENE_SHADOW_COLOR := Color(0.03, 0.02, 0.03, 0.62)
const SCENE_SHADOW_CLEAR := Color(0.03, 0.02, 0.03, 0.0)
const SCENE_SHADOW_INNER := 0.2
const HUB_SHEEN := 0.42  ## warm sheen band across the leather / parchment frame at full tilt
const HUB_SHEEN_EDGE := 0.6  ## rim highlight of the edge facing the pointer
const HUB_SHEEN_WIDTH := 0.17  ## band half-width, fraction of the card
const HUB_SHEEN_COLOR := Color(1.0, 0.86, 0.62)
const HUB_SHEEN_FADE_SECONDS := 0.2
## Squad picks (Boss 2026-11-14: emblem only, no tray board): three small carved medallions (hub_carved/medallion.png)
## about the size of the top-bar round buttons. Sizes at 1080.
const HUB_TRAY_MEDAL := 116.0  ## medallion diameter
const HUB_TRAY_MEDAL_GAP := 40.0
const HUB_TRAY_ICON := 0.56  ## class icon box, of the medallion
const HUB_TRAY_TAB := Vector2(64.0, 34.0)  ## the squad number tab (hub_carved/stage_pill.png)
const HUB_TRAY_TAB_RISE := 0.55  ## how much of the tab sits above the medallion top
const HUB_TRAY_EMPTY_TINT := Color(1.0, 1.0, 1.0, 0.6)  ## an empty medallion fades back
const HUB_PANEL_SIZE := Vector2(1000.0, 520.0)  ## the "coming soon" panel
const HUB_PANEL_MARGIN := 48.0
const HUB_BUTTON := Vector2(240.0, 80.0)
const HUB_RADIUS := 28.0
const HUB_LINE := 4.0
const HUB_TAP_MIN_PHONE := 96.0  ## every tap target on a phone (Boss 2026-11-11)

# Sky Island hub home (Boss 2026-12-15, client/hub_home.gd), at the 1920x1080 reference like the rest of the hub.
## Building on the island -> what it opens: a service of the card hub, "cards" (My Cards) or "fight" (FIGHT / world map).
const HUB_HOME_BUILDINGS := {
	"smith": "blacksmith", "shop": "shop", "tailor": "tailor", "vault": "storage", "quests": "quests",
	"gacha": "gacha", "cards": "cards", "gate": "fight",
}
## The bottom dock (every building reachable without walking), left to right; icon = CARVED_ICON_PREFIX + icon.
const HUB_HOME_DOCK: Array[Dictionary] = [
	{"id": "blacksmith", "icon": "blacksmith"}, {"id": "shop", "icon": "shop"}, {"id": "tailor", "icon": "tailor"},
	{"id": "storage", "icon": "storage"}, {"id": "quests", "icon": "quest"}, {"id": "gacha", "icon": "gacha"},
]
const HUB_GACHA_ICON := "relics"  ## the gacha-coin mark (the press itself is icon_gacha)
const HUB_HOME_DOCK_MEDAL := 112.0  ## dock medallion (desktop)
const HUB_HOME_DOCK_MEDAL_PHONE := 136.0  ## phones: about 48 real px at 844x390
const HUB_HOME_DOCK_STEP := 30.0  ## gap between dock buttons
const HUB_HOME_DOCK_LABEL := 34.0  ## the name pill under each medallion
const HUB_HOME_EDGE := Vector2(43.0, 30.0)  ## dock / FIGHT distance from the side and bottom edges
const HUB_HOME_CARDS_SCALE := 1.15  ## the floating My Cards medallion, of the dock medallion (Boss 2026-12-15: balance the dock)
const HUB_HOME_CARDS_BOB := 6.0  ## px of its idle float (0 with reduced motion)
const HUB_HOME_FIGHT_H := 1.0  ## FIGHT plaque height, of a dock button with its name pill (its width follows the art)
const HUB_HOME_STAGE_W := 1.12  ## the zone strip over FIGHT, of the plaque width (room for "Goblin Base · 9 Waves")
const HUB_HOME_STAGE_SCALE := 0.8  ## the zone strip height, of the card hub's strip
const FONT_HUB_HOME_STAGE := 19
const FONT_HUB_HOME_STAGE_PHONE := 36  ## phones: about 13 real px at 844x390 (26 drew near 9)
const HUB_HOME_PROMPT := Vector2(330.0, 84.0)  ## the "Enter <building>" plate over a building
const HUB_HOME_PROMPT_LIFT := 3.2  ## metres above the building's door marker
const HUB_HOME_NEAR := 3.2  ## metres from a door marker: the Enter prompt shows
const HUB_HOME_ARRIVE := 1.4  ## metres: a tapped building's walk ends at its door (its Enter plate shows; never opens itself)
const HUB_HOME_SPOT_SNAP := 0.3  ## metres: a saved Summoner spot must be this close to the walkable navmesh, else the dock spawn
const HUB_HOME_PULSE_SPEED := 3.2  ## new player: My Cards glow pulse (radians per second)
const HUB_HOME_PULSE_ALPHA := Vector2(0.35, 1.0)  ## glow alpha low / high
const HUB_HOME_PULSE_GROW := 0.18  ## glow grows up to this share of the medallion
const HUB_HOME_PULSE_SPREAD := 26.0
const HUB_HOME_HINT_W := 460.0  ## the "Tap My Cards to begin" ribbon
const HUB_HOME_TOAST_SECONDS := 2.4
const FONT_HUB_HOME_DOCK := 21
const FONT_HUB_HOME_DOCK_PHONE := 30  ## phones: about 11 real px at 844x390 (21 would draw at the 14 px floor, ~7 real px)
const FONT_HUB_HOME_PROMPT := 28
const FONT_HUB_HOME_PROMPT_PHONE := 40

# Character screen (spec §4)
const CHAR_PANEL_Y := 140.0
const CHAR_PANEL_ART := Vector2(1486.0, 971.0)
## Tab plates on the panel art: x from, x to, label y (art pixels).
const CHAR_TABS: Array[Vector3] = [Vector3(118.0, 408.0, 62.0), Vector3(438.0, 728.0, 62.0), Vector3(758.0, 1048.0, 62.0), Vector3(1078.0, 1368.0, 62.0)]  ## Equipment / Outfit / Build / Stats (Boss 2026-12-11)
const CHAR_TAB_H := 100.0  ## art pixels: the tab plates' height (tap area)
const CHAR_UNDERLINE := Vector2(0.62, 102.0)  ## underline: fraction of the tab width, y in art px
## Content area inside the panel art (art px): left, top, right, bottom.
const CHAR_INNER := Rect2(80.0, 160.0, 1326.0, 740.0)
const CHAR_SLOT := 104.0
const CHAR_SLOT_GAP := 12.0
const CHAR_DETAIL_H := 0.47  ## of the right column height
const CHAR_STORE_COLUMNS := 10
const CHAR_STORE_COLUMNS_PHONE := 7
const CHAR_ACTION_H := 72.0
const CHAR_ICON := 130.0
const CHAR_STAT_STRIP_H := 64.0
const CHAR_BAR_H := 22.0
const CHAR_PIP := 5.0
const CHAR_SWITCH_H := 40.0
const CHAR_GAP := 16.0
const CHAR_PAD := 20.0
## Character screen, Equipment tab (reference units, see _mock_character_1080.png)
const CHAR_PANEL_W := 1840.0
const CHAR_PANEL_H := 930.0
const CHAR_CONTENT := Rect2(90.0, 175.0, 90.0, 80.0)  ## inner margins of the panel: left, top, right, bottom
const CHAR_DOLL_OFFSET := Vector2(10.0, -6.0)  ## slot grid origin from the inner top-left
const CHAR_RIGHT_GAP := 40.0  ## slot grid to the right column
const CHAR_DIVIDER := 2.0
const CHAR_DETAIL_BOX_H := 345.0
const CHAR_DETAIL_ICON := 150.0
const CHAR_STORE_CELL := 92.0
const CHAR_STORE_GAP := 12.0
const CHAR_FILTER_H := 44.0
const CHAR_FILTER_W := 120.0
const CHAR_SWITCH_W := 230.0
const CHAR_SWITCH_Y := 118.0
const CHAR_HINT_Y := 1060.0
const CHAR_WINDOW_RADIUS := 28.0
const CHAR_WINDOW_LINE := 5.0
const CHAR_PIP_SPACING := 2.1
const CHAR_TOAST_BOTTOM := 70.0  ## character screen: the status line sits this far above the screen foot
## Hub service panels (client/hub_service_panel.gd and its Blacksmith / Storage panels), reference units.
const SVC_PANEL := Vector2(1600.0, 900.0)  ## the leather panel over the dimmed hub (spec: 1500x880, a little more for 4 card tabs)
const SVC_LEATHER := 22.0  ## leather rim around the parchment
const SVC_PAD := 28.0
const SVC_HEAD := 72.0  ## header row: medallion, title, gold, Close
const SVC_ROW_H := 56.0  ## source tabs / picker rows (96 on phones)
const SVC_SPLIT := 0.52  ## left column (grid) share of the panel width
const SVC_DETAIL_H := 0.5
const SHOP_DETAIL_H := 0.62  ## Shop: details box share of the content height (materials under it)
const SVC_GOLD_W := 0.14  ## header money line width, share of the panel (Tailor: wider, it adds diamonds)
## Settings panel (client/graphics_panel.gd): the service panel frame, two columns of sections, one row per setting
## (its name, then choice plates; the chosen plate gets the Tailor ring and a check mark).
const SET_LABEL_W := 230.0  ## a setting's name column (wraps inside it)
const SET_CHIP_W := 150.0  ## one choice plate (height: SVC_ROW_H, 96 on phones)
const SET_CHIP_GAP := 8.0
const SET_ROW_GAP := 10.0
const SET_COLUMN_GAP := 44.0
const SET_SECTION_GAP := 18.0  ## above every section header but the first of a column
const SET_HEADER_LINE := 2.0
const TAILOR_SPLIT := 0.36  ## the character window's share of the Tailor width
const TAILOR_TILE := Vector2(170.0, 200.0)  ## a picture tile (icon + name)
const TAILOR_CHIP := Vector2(250.0, 64.0)  ## a look choice (hair / colour / makeup)
const TAILOR_HAIR_PICKER := 300.0  ## the Hair colour wheel (Tailor) side, before scale
const TAILOR_SWATCH := 36.0  ## colour disc on eye / skin chips  ## details box share of the content height (Blacksmith)
## Slot "slot:index" -> [column, row] on the 5 x 6 paper-doll (client/gear_panel.gd SLOT_PLACES) plus the off-hand
## between Weapon and Back (Boss 2026-11-11: Sword & Shield only).
const CHAR_SLOT_PLACES := {
	"earring:0": [0, 0], "earring:1": [1, 0], "necklace:0": [2, 0], "ring:0": [3, 0], "ring:1": [4, 0],
	"shirt:0": [0, 1], "pants:0": [0, 2], "shoes:0": [0, 3],
	"armband:0": [4, 1], "bracelet:0": [4, 2], "bracelet:1": [4, 3],
	"weapon:0": [1, 5], "offhand:0": [2, 5], "back:0": [3, 5],
}
## Storage filters: id -> slots (empty = everything).
const CHAR_FILTERS: Array[Dictionary] = [
	{"id": "all", "slots": []},
	{"id": "weapon", "slots": ["weapon", "offhand"]},
	{"id": "armor", "slots": ["shirt", "pants", "shoes", "armband", "back"]},
	{"id": "trinket", "slots": ["necklace", "earring", "bracelet", "ring"]},
]
const CHAR_STATS: Array[String] = ["HP", "ATK", "DEF", "CRIRATE"]
## The parchment part of hub_menu_plate.png (art px) used as the action-button plate; 9-slice margins l, t, r, b.
const HUB_PLATE_REGION := Rect2(182.0, 29.0, 518.0, 149.0)
const HUB_PLATE_MARGINS: Array[float] = [24.0, 24.0, 56.0, 24.0]
const HUB_TAB_LIT := Color(1.0, 0.86, 0.6, 0.28)  ## over the active tab plate
const HUB_TAB_DIM := Color(0.16, 0.08, 0.03, 0.32)  ## over an idle tab plate
const HUB_FIT_MARK := Color(1.0, 0.8, 0.36, 0.95)  ## storage piece that fits the selected slot
const HUB_STAT_KEY := Color("CDB48C")
const HUB_DETAIL_BACK := Color(0.98, 0.93, 0.82, 0.55)
const HUB_DETAIL_EDGE := Color("8A5A34")
const HUB_DIVIDER := Color("B08A5C")
const HUB_WINDOW_EDGE := Color("6B3F22")

# ------------------------------------------------------------------ Build tab (client/build_tab.gd, build_tree_view.gd)
## The round tree, skills and runes of a card (build system step 3). Reference px at 1080, scaled like the rest.
const BUILD_TAP := 98.0  ## every build-tab tap target (44 px at the phone scale 0.45)
const BUILD_GAP := 14.0
const BUILD_SIDE_W := 560.0  ## the right column (switch, counters, details, actions)
const BUILD_SIDE_W_PHONE := 640.0
const BUILD_SKILL_CELL := 120.0  ## a skill / rune socket cell in the skill rows (at least BUILD_TAP)
const BUILD_PICK_CELL := 112.0  ## an icon in the skill / rune picker grid
const BUILD_PREVIEW := Vector2(960.0, 540.0)  ## the VFX preview window (16:9), fitted to the screen
const BUILD_INK_BAR_H := 18.0
const BUILD_ZOOM_MIN := 0.6  ## of the fit-all zoom
const BUILD_ZOOM_MAX := 4.0  ## screen px per tree unit
const BUILD_LABEL_KEYSTONE_ZOOM := 0.45  ## keystone / Confluence names appear from this zoom (screen px per tree unit)
const BUILD_LABEL_NOTABLE_ZOOM := 1.0
const BUILD_TAP_RADIUS := 26.0  ## a tap picks the nearest node within this many screen px (reference px)
const BUILD_DRAG_SLOP := 12.0  ## a press that moves less than this is a tap
## Node radius in tree units by kind (Game Studio tree_full.js RADIUS) and the smallest screen radius (reference px).
const BUILD_NODE_R := {"start": 15.0, "small": 6.0, "travel": 4.5, "notable": 11.0, "confluence": 13.0, "keystone": 14.0, "socket": 9.5}
const BUILD_NODE_MIN_PX := {"start": 9.0, "small": 2.6, "travel": 2.2, "notable": 5.0, "confluence": 6.0, "keystone": 6.5, "socket": 4.5}
const BUILD_AXIS := {"might": Color("B3261E"), "arcana": Color("4B3FA8"), "spirit": Color("2F7A3E"), "grace": Color("A8740A")}
const BUILD_NEUTRAL := Color("6B6257")  ## centre / unaligned node rim
const BUILD_TREE_BACK := Color(0.16, 0.11, 0.07, 0.94)  ## the tree window: dark ink wash (light nodes and gold paths read on it)
const BUILD_AXIS_WASH := 0.18  ## alpha of the soft axis tint behind each quarter
const BUILD_EDGE := Color(0.84, 0.74, 0.56, 0.38)  ## an edge not taken
const BUILD_EDGE_TAKEN := Color("F2C66D")  ## an edge between two allocated nodes
const BUILD_EDGE_PATH := Color(1.0, 0.98, 0.86, 0.95)  ## the path a tap would allocate
const BUILD_NODE_FILL := Color("3A2A1C")  ## an unallocated node
const BUILD_NODE_TAKEN := Color("F2C66D")  ## an allocated node (gold fill + dark ring: light and shape, not hue only)
const BUILD_NODE_OPEN := Color("FFF3D0")  ## ring of a node next to the allocation (can be taken now)
const BUILD_NODE_WALL := Color(0.45, 0.43, 0.41)  ## another card's start (a wall)
const BUILD_SELECT := Color("FFFFFF")
const BUILD_LABEL := Color("F0E2C4")
const BUILD_LABEL_OUTLINE := Color("120C08")
const BUILD_GOOD := Color("2E7D32")
const BUILD_BAD := Color("B3261E")
const BUILD_INK_FILL := Color("2A1A0E")
const BUILD_INK_OVER := Color("B3261E")
const BUILD_INK_BACK := Color(0.23, 0.14, 0.08, 0.25)
const BUILD_SHADE := Color(0.03, 0.02, 0.01, 0.62)  ## behind a picker / the preview
const BUILD_LOCKED := Color(0.55, 0.53, 0.5, 0.8)  ## a locked choice in a picker (greyed + a slash + the reason line)
const BUILD_PICKED := Color("8A4F12")  ## ring of the chosen picker entry
## Element picks (Boss 2026-12-09: choosable element-damage nodes). Each element has a colour AND a letter (never hue
## only): the node mark on the tree and the picker plates.
## neutral (Boss 2026-12-09 follow-up) = grey ink (the ink-VFX rule: neutral = grey ink).
const BUILD_ELEMENT := {"fire": Color("D9481F"), "frost": Color("3C8DD6"), "storm": Color("E6BE2A"), "blight": Color("5E9A2E"), "neutral": Color("7A7470")}
const BUILD_ELEMENT_LETTER := {"fire": "F", "frost": "I", "storm": "S", "blight": "B", "neutral": "N"}
const BUILD_ELEMENT_UNPICKED := Color("BFB3A0")  ## an element node with no pick yet (an open diamond)
const BUILD_ROMAN: Array[String] = ["", "I", "II", "III"]
const FONT_BUILD_NAME := 30  ## the selected node / skill / rune name
const FONT_BUILD_BODY := 22
const FONT_BUILD_SMALL := 18
const FONT_BUILD_LABEL := 18  ## names on the tree (drawn, never under FONT_MIN)
const FONT_BUILD_COUNT := 24  ## points / Ink counters
## Reading text of the Build tab (Boss 2026-12-11: skill / rune text was too small). The plain FONT_BUILD_ sizes landed
## on FONT_MIN at 1280x720 and on a phone, so these are larger AND have their own on-screen floor (px) for small screens.
## Long lines shrink (never under FONT_MIN) then wrap (client/hub_look.gd fit_text).
const FONT_BUILD_READ_TITLE := 36  ## the name over the details / picker info / preview
const FONT_BUILD_READ := 30  ## description lines: details body, picker info, preview summary, skill row names
const FONT_BUILD_READ_HEAD := 28  ## the kind / tags line, the cost / lock note, the skills hint
const FONT_BUILD_READ_TITLE_FLOOR := 21  ## screen px floors of the three above
const FONT_BUILD_READ_FLOOR := 18
const FONT_BUILD_READ_HEAD_FLOOR := 17
const FONT_BUILD_TOOLTIP := 26  ## hover tooltips on the Build tab (locked sockets, picker icons)
const FONT_BUILD_TOOLTIP_FLOOR := 18
const BUILD_PHONE_COMPACT_SKILLS := true  ## phone Skills view: shorter rows + actions under them, taller details (Boss 2026-12-11 option b)
const BUILD_DETAIL_NOTE_LINES := 3  ## the cost / lock note wraps to at most this many lines (then shrinks, then "…")
## Stats tab (client/stats_tab.gd, Boss 2026-12-11): the card's final fight stats as one plain list of rows.
const STATS_ROW_K := 0.82  ## desktop stat row height as a share of BUILD_TAP (phones keep the full tap size)
const STATS_TWO_COL_MIN := 520.0  ## reference px: the stat list goes two columns (desktop) when each column gets this

# ------------------------------------------------------------------ 3D portrait (card_portrait.gd)
const PORTRAIT_MAX_PIXELS := Vector2(440.0, 620.0)
const PORTRAIT_MIN_PIXELS := Vector2(64.0, 96.0)
const PORTRAIT_FOV := 24.0
## Ink-wash look of the live card characters (hub direction 2026-11-14, studio05_character_model.gd card_ink):
## off = the Studio parity toon look. Line width is a fraction of the portrait render height.
const PORTRAIT_INK := true
const PORTRAIT_INK_LINE := 0.0065  ## Boss 2026-11-16: 0.0105 was too thick and hid the outfit
const PORTRAIT_FRAME_PAD := 1.08  ## "full" / "bust" framing margin
## "card" framing (deck and editor cards): the portrait covers the whole card; the model's top lands at
## PORTRAIT_FRAME_TOP and its feet at PORTRAIT_FRAME_BOTTOM (fractions of the card height, >1 = below the card,
## hidden by the name plate). The top sits just over the inner border line, so the head breaks out of the window.
const PORTRAIT_FRAME_TOP := 0.012
const PORTRAIT_FRAME_BOTTOM := 1.045  ## about 0.9x of the first framing (1.16): the face clears the badge
## "card_deck" framing (deck cards only): smaller figure so a shield / weapon stays above the name plate.
const PORTRAIT_DECK_TOP := 0.012
const PORTRAIT_DECK_BOTTOM := 0.90
## "hub" framing (leather card window, full body): model top / feet as fractions of the portrait height.
const PORTRAIT_HUB_TOP := 0.10
const PORTRAIT_HUB_BOTTOM := 0.90
## "stage" framing (character screen window): room under the feet for the stat strip.
const PORTRAIT_STAGE_TOP := 0.07
const PORTRAIT_STAGE_BOTTOM := 0.84
## "bust" (squad tray heads): head and shoulders of the chibi body (the head alone is the top half, the shoulders
## are at about 0.42 of the height). Same rule as the card framings: the top of the hair at BUST_TOP and the feet
## at BUST_BOTTOM of the view (>1 = below it), so the view shows the top 1/(BOTTOM-TOP) of the body (~0.69: down
## to the upper chest).
const PORTRAIT_BUST_TOP := 0.03
const PORTRAIT_BUST_BOTTOM := 1.48
const PORTRAIT_KEY_ENERGY := 0.25
const PORTRAIT_RIM_ENERGY := 1.6  ## rim light from behind: lifts the character off the backdrop
const PORTRAIT_AMBIENT := Color(0.82, 0.8, 0.78)
const PORTRAIT_AMBIENT_ENERGY := 0.8
const PORTRAIT_LIGHT := Color(1.0, 0.96, 0.9)
const PORTRAIT_LIGHT_ENERGY := 1.1
const PORTRAIT_LIGHT_ANGLE := Vector3(-35.0, 30.0, 0.0)
const PORTRAIT_THROTTLE_SECONDS := 0.2  ## unselected cards redraw this often (web performance)
const PORTRAIT_HOVER_TURN := 0.35  ## radians the character turns toward the pointer
const PORTRAIT_PULSE_SCALE := 1.08
const PORTRAIT_PULSE_SECONDS := 0.25
## Idle variants on the live portraits (hub cards, character screen; Boss 2026-11-12): the class idle plays for
## a random GAP_MIN..GAP_MAX seconds, then one variant (data/classes/<id>.json "idle_variants") for its clip length
## clamped to SHOW_MIN..SHOW_MAX, cross-fading BLEND seconds each way. Off under reduced motion.
const PORTRAIT_IDLE_GAP_MIN := 6.0
const PORTRAIT_IDLE_GAP_MAX := 10.0
const PORTRAIT_IDLE_SHOW_MIN := 3.0
const PORTRAIT_IDLE_SHOW_MAX := 7.0
const PORTRAIT_IDLE_BLEND := 0.6

# ------------------------------------------------------------------ strings (§11): Thai first, English second
## The game has no localisation system yet; this table is the one place the screen's words live.
static var language := "en"  ## Boss 2026-11-11: hub and card text in English
const BOSS_GOLD := Color("e2b65d")
const BOSS_GOLD_LIGHT := Color("fff0ad")
const CARD_SILVER := Color("b9cbdc")
const CARD_SILVER_LIGHT := Color("e8f4ff")
const CARD_SILVER_DARK := Color("536475")
const CARD_SILVER_BURST := Color(0.65, 0.80, 0.95, 0.13)
const CARD_SILVER_RAY := Color(0.70, 0.85, 1.0, 0.12)
const BOSS_SILHOUETTE := Color("080b10")
const BOSS_LOCKED_GOLD := Color("827865")
const BOSS_MAP_DIM := Color("686562")
const BOSS_BURST := Color(0.83, 0.64, 0.30, 0.13)
const BOSS_RAY := Color(0.65, 0.47, 0.21, 0.12)
const BOSS_TITLE_FONT := 28
const BOSS_DETAIL_FONT := 30
const BOSS_PHONE_NAME_FONT := 22
const BOSS_CAPTION_FONT := 16
const BOSS_ALBUM_FOCAL := 4.5
const BOSS_ALBUM_ENVELOPE := 1.25
const BOSS_FONT := 18
const BOSS_NAME_FONT := 16
const BOSS_TILT_ANGLE := Vector2(1.45, 0.35)
const STRINGS := {
	"boss_handbook": ["สมุดคู่มือ", "Handbook"],
	"boss_collection": ["สมุดการ์ด", "Card Album"],
	"card_monster_tag": ["มอนสเตอร์", "MONSTER"],
	"card_miniboss_tag": ["♛ มินิ", "♛ MINI"],
	"card_previous": ["การ์ดก่อนหน้า", "Previous cards"],
	"card_next": ["การ์ดถัดไป", "Next cards"],
	"card_drop_kill": ["ดรอป %s%% ต่อตัว", "%s%% drop per kill"],
	"card_sockets_line": ["ช่องการ์ด: %s", "Card sockets: %s"],
	"boss_socket_state_n": ["ช่องการ์ด %d: %s", "Socket %d: %s"],
	"card_stat_attack_pct": ["ATK / MATK +%s%%", "ATK / MATK +%s%%"],
	"card_stat_pen": ["เจาะเกราะ +%s", "Penetration +%s"],
	"card_stat_crit_rate": ["โอกาสคริ +%s%%", "Crit rate +%s%%"],
	"card_stat_crit_damage": ["แรงคริ +%s%%", "Crit damage +%s%%"],
	"card_stat_max_hp": ["HP สูงสุด +%s%%", "Max HP +%s%%"],
	"card_stat_def": ["DEF +%s%%", "DEF +%s%%"],
	"card_stat_attack_speed": ["ความเร็วโจมตี +%s%%", "Attack speed +%s%%"],
	"card_stat_move_speed": ["ความเร็วเดิน +%s%%", "Move speed +%s%%"],
	"card_stat_status_chance": ["โอกาสติดสถานะ +%s%%", "Status chance +%s%%"],
	"boss_effect": ["ATK +%d กับอาวุธกายภาพ / MATK +%d กับอาวุธเวท", "ATK +%d with physical weapons / MATK +%d with magic weapons"],
	"boss_drop_where": ["%s · โอกาส 1%% เมื่อชนะ", "%s · 1%% per victory"],
	"boss_socket": ["ใส่การ์ด", "Socket card"],
	"boss_unsocket": ["ถอดการ์ด", "Remove card"],
	"boss_weapon": ["ช่องการ์ดอาวุธ", "WEAPON CARD SOCKET"],
	"boss_empty": ["ช่องว่าง · แตะการ์ดเพื่อใส่", "Empty socket · tap a card to socket"],
	"boss_drop": ["ได้รับการ์ด!", "CARD FOUND!"],
	"boss_close": ["ปิด", "Close"],
	"boss_take": ["เก็บ", "Take"],
	"boss_drop_short": ["ดรอป %s%%", "Drop %s%%"],
	"boss_drop_rate": ["ดรอป %s%% เมื่อชนะ", "%s%% drop per victory"],
	"boss_socket_state": ["ช่องการ์ด: %s", "Socket: %s"],
	"boss_socket_empty_short": ["ว่าง", "Empty"],
	"err_boss_card_socket_full": ["ช่องการ์ดอาวุธไม่ว่าง", "The weapon card socket is occupied."],
	"err_boss_card_socket_empty": ["ไม่มีการ์ดในช่องอาวุธ", "No card in the weapon socket."],
	"err_invalid_boss_card": ["ไม่พบการ์ดบอสนี้", "Unknown boss card."],
	"err_card_not_owned": ["ไม่มีการ์ดนี้ในกระเป๋า", "No copy of this card in your bag."],
	"err_weapon_only": ["ใส่การ์ดบอสได้เฉพาะอาวุธ", "Boss cards require a weapon."],
	"deck_title": ["การ์ดของฉัน", "My Cards"],
	"deck_hint": ["แตะการ์ดเพื่อแต่ง · แตะ + เพื่อลงทัพ", "Tap a card to customise · Tap + to add to squad"],
	"squad": ["ทัพ", "Squad"],
	"squad_full": ["ทัพเต็มแล้ว (%d)", "Squad full (%d)"],  ## %d = CardDeck.SQUAD_MAX
	"squad_need_one": ["ต้องมีอย่างน้อย 1 ใบ", "Need at least 1 card"],
	"squad_ready": ["ทัพครบ", "Full squad"],
	"fight": ["ออกรบ!", "FIGHT!"],
	"fight_loading": ["กำลังโหลดสนาม %d%%", "Loading battle %d%%"],
	"fight_loading_bar": ["กำลังโหลดสนามรบ… %d%%", "Loading battle… %d%%"],
	"fight_connecting": ["กำลังเชื่อมต่อ…", "Connecting…"],
	"fight_step_download": ["กำลังดาวน์โหลดข้อมูลสนาม", "Downloading the battle"],
	"fight_step_battle": ["กำลังเตรียมทัพและสนาม", "Preparing your squad and the field"],
	"fight_step_room": ["กำลังเปิดห้องออนไลน์", "Opening the online room"],
	"fight_load_failed": ["โหลดไม่สำเร็จ แตะเพื่อลองใหม่", "Load failed, tap to retry"],
	"bag": ["กระเป๋า", "Bag"],
	"settings": ["ตั้งค่า", "Settings"],
	"back": ["กลับ", "Back"],
	"reset_card": ["รีเซ็ตการ์ด", "Reset card"],
	"reset_confirm": ["คืนการ์ดใบนี้เป็นแบบเริ่มต้น?", "Reset this card to its starting look?"],
	"yes": ["ใช่", "Yes"],
	"no": ["ไม่", "No"],
	"tab_hair": ["ผม", "Hair"],
	"tab_eyes": ["ตา", "Eyes"],
	"tab_outfit": ["ชุด", "Outfit"],
	"tab_body": ["ตัว", "Body"],
	"coming_soon": ["เร็วๆ นี้", "Coming soon"],
	"eye_color": ["สีตา", "Eye colour"],
	"eye_makeup": ["แต่งตา", "Eye makeup"],
	"skin_tone": ["สีผิว", "Skin tone"],
	"custom": ["กำหนดเอง", "Custom"],
	"done": ["เสร็จ", "Done"],
	"cancel": ["ยกเลิก", "Cancel"],
	"change_failed": ["เปลี่ยนไม่สำเร็จ ลองใหม่อีกครั้ง", "Couldn't change that, try again"],
	# Boss 2026-12-08: cards are named by their power-axis build card (data/build/cards.json), not by the old class
	"class_sword_shield": ["วาวคีปเปอร์", "Vowkeeper"],
	"class_greatsword": ["เกรฟสโตรก", "Gravestroke"],
	"class_longbow": ["สวิฟต์ควิล", "Swiftquill"],
	"class_magic": ["อิงค์ไรต์", "Inkwright"],
	"outfit_none": ["ชุดพื้นฐาน", "Basic"],
	"outfit_silver": ["Silver Silk", "Silver Silk"],
	"makeup_anime_soft": ["Anime Soft", "Anime Soft"],  ## Studio: soft curved liner with outer-corner lashes
	"makeup_none": ["ธรรมชาติ · ไม่แต่งตา", "Natural · no eye makeup"],  ## the Studio's natural / no-makeup set (PO default 2026-11-12)
	"makeup_sharp_wing": ["Sharp Wing", "Sharp Wing"],
	"hair_prefix": ["ผม ", "Hair "],
	"remove_from_squad": ["เอาออกจากทัพ", "Remove from squad"],
	"add_to_squad": ["ลงทัพ", "Add to squad"],
	# hub (docs/ui/hub_layout_spec.md)
	"hub_title": ["การ์ดของฉัน", "MY CARDS"],
	"hub_hint": ["แตะการ์ดเพื่อเปิดตัวละคร · แตะป้ายล่างเพื่อลงทัพ", "Tap a card to open its character  ·  Tap its bottom plate to add or remove it from the squad"],
	"squad_n": ["ทัพ %d", "SQUAD %d"],
	"squad_add": ["+ ลงทัพ", "+ SQUAD"],
	"hub_level": ["Lv %d", "Lv %d"],  ## the card's level on the hub card (style 1 plate, style 2 tab)
	"hub_level_full": ["เลเวล %d", "Level %d"],  ## the card's tooltip line
	"locked": ["ล็อก", "LOCKED"],
	"locked_toast": ["ทำเควสต์ให้เสร็จเพื่อปลดล็อก %s", "Finish the quests to unlock %s"],
	"tray_add": ["เพิ่มการ์ด", "Add a card"],
	"fight_need": ["เลือกอย่างน้อย 1 ใบ", "Pick at least 1 card"],
	"svc_blacksmith": ["ช่างตีเหล็ก", "Blacksmith"],
	"svc_shop": ["ร้านค้า", "Shop"],
	"svc_tailor": ["ช่างตัดเสื้อ", "Tailor"],
	"svc_storage": ["คลัง", "Storage"],
	"svc_quests": ["เควสต์", "Quests"],
	"svc_map": ["แผนที่โลก", "World Map"],
	"map_go": ["ไปสู้ที่นี่", "Fight here"],
	"map_boss": ["บอส: %s", "Boss: %s"],
	"map_waves": ["9 เวฟ บอสอยู่เวฟสุดท้าย", "9 waves, the boss is the last"],
	"map_drop": ["ล้มบอสครั้งแรกเพื่อเปิดโซนถัดไป", "Beat the boss once to open the next zone"],
	"map_beaten": ["ล้มบอสแล้ว ฟาร์มของต่อได้", "Boss beaten: farm it for loot"],
	"map_locked": ["ล้ม%sก่อนเพื่อเปิดโซนนี้", "Beat the %s to open this zone"],
	"map_soon": ["เร็วๆ นี้", "Coming soon"],
	"map_open": ["แผนที่", "Map"],
	"map_pick_tip": ["แตะเพื่อเปิดแผนที่โลกและเลือกโซน", "Tap to open the world map and pick a zone"],
	# hub quest tracker (Boss 2026-11-18): the next zone's unlock quest, texts from data/world/zone_quests.json
	"quest_track_title": ["%s  ·  เปิด%s", "%s  ·  opens %s"],
	"quest_mark_done": ["[x] ", "[x] "],
	"quest_mark_todo": ["[ ] ", "[ ] "],
	"quest_track_tip": ["แตะเพื่อดูบนแผนที่โลก", "Tap to see it on the world map"],
	# Quests panel (Boss 2026-11-18): every zone unlock quest, from data/world/zone_quests.json
	"quest_state_pending": ["กำลังทำ", "In progress"],
	"quest_state_done": ["สำเร็จแล้ว", "Done"],
	"quest_opens": ["เปิดโซน: %s", "Opens: %s"],
	"quest_none": ["ยังไม่มีเควสต์ตอนนี้", "No quests right now"],
	"quest_list_hint": ["แตะเควสต์เพื่อดูโซนบนแผนที่โลก", "Tap a quest to see its zone on the world map"],
	# Quests panel pages (Boss 2026-11-21): MAIN (the zone quest chain) and DAILY
	"quest_tab_main": ["เควสต์หลัก", "Main"],
	"quest_tab_daily": ["ประจำวัน", "Daily"],
	"quest_state_locked": ["ล็อกอยู่", "Locked"],
	"quest_locked_after": ["ทำเควสต์ \"%s\" ให้เสร็จก่อน", "Finish \"%s\" first"],
	"quest_main_step": ["เควสต์หลัก %d", "Main quest %d"],
	"daily_reset_in": ["รีเซ็ตในอีก %d ชม. %d นาที", "Resets in %dh %dm"],
	"daily_reward": ["รางวัล: ทอง %d", "Reward: %d gold"],
	"daily_claim": ["รับรางวัล", "Claim"],
	"daily_claimed": ["รับแล้ว", "Claimed"],
	"daily_not_done": ["ยังไม่ครบ", "Not done"],
	"daily_got": ["ได้รับทอง %d", "Got %d gold"],
	"daily_ready_hint": ["ภารกิจประจำวัน: รับรางวัลได้ %d", "Daily: %d reward ready"],
	"daily_none": ["ยังไม่มีภารกิจประจำวัน", "No daily quests right now"],
	"err_already_claimed": ["รับรางวัลนี้ไปแล้ววันนี้", "Already claimed today"],
	"err_quest_not_done": ["ภารกิจยังไม่ครบ", "This quest is not done yet"],
	"err_unknown_quest": ["ไม่พบภารกิจนี้", "Unknown quest"],
	"err_clock_unavailable": ["เวลาเซิร์ฟเวอร์ไม่พร้อม", "Server clock unavailable"],
	"svc_locked_line": ["ทำเควสต์ 3 เพื่อปลดล็อก", "Quest 3 to unlock"],
	"soon_body": ["ส่วนนี้ยังไม่เปิด", "This service is not open yet."],
	"close": ["ปิด", "Close"],
	# Sky Island hub home (Boss 2026-12-15, client/hub_home.gd)
	"hub_island": ["กลับเกาะ", "Back to the island"],
	"hub_cards": ["การ์ดของฉัน", "My Cards"],
	"hub_enter": ["เข้า%s", "Enter %s"],
	"hub_board": ["ขึ้นเรือเหาะ", "Board the airship"],
	"hub_start_cards": ["แตะ การ์ดของฉัน เพื่อเริ่ม", "Tap My Cards to begin"],
	"svc_gacha": ["แท่นพิมพ์", "Banner Press"],
	"svc_cards": ["การ์ดของฉัน", "My Cards"],
	"gacha_coins": ["เหรียญกาชา", "Gacha coins"],
	"gacha_coins_soon": ["เหรียญกาชา (เร็วๆ นี้)", "Gacha coins (coming soon)"],
	"gacha_tab_summoner": ["ซัมมอนเนอร์", "Summoner"],
	"gacha_tab_card": ["การ์ด", "Card"],
	"gacha_pull_1": ["สุ่ม ×1", "Pull ×1"],
	"gacha_pull_10": ["สุ่ม ×10", "Pull ×10"],
	"gacha_rates": ["อัตรา", "Rates"],
	"gacha_pity": ["การการันตี %d / %d", "Pity %d / %d"],
	"gacha_pity_note": ["ครั้งที่ 60 ได้ตำนานแน่นอน", "A legendary is guaranteed by pull 60."],
	"gacha_rate_line": ["%s %d%%", "%s %d%%"],
	"gacha_shards": ["เศษ %d", "Shards %d"],
	"gacha_shard_open": ["แลก %d เศษ", "Exchange %d shards"],
	"gacha_have_outfit": ["มีชุดนี้แล้ว", "You already own this outfit."],
	"gacha_exchanged": ["แลกได้ %s", "Exchanged for %s"],
	"gacha_shard_ask": ["แลก %d เศษเป็น %s?", "Exchange %d shards for %s?"],
	"gacha_shard_yes": ["ยืนยันการแลก", "Confirm exchange"],
	"gacha_shard_back": ["กลับ", "Back"],
	"err_not_enough_shards": ["เศษไม่พอ", "Not enough shards"],
	"err_not_in_pool": ["ไม่มีในกล่องนี้", "That is not in this box"],
	"gacha_empty": ["แท่นนี้ยังไม่มีแผ่นให้พิมพ์", "This press has no sheets yet."],
	"gacha_new": ["ใหม่", "NEW"],
	"gacha_dup": ["+%d เศษ", "+%d shards"],
	"gacha_summary": ["สรุป %d ครั้ง", "Summary of %d pulls"],
	"gacha_owned": ["มีแล้ว", "Owned"],
	"rarity_common": ["ธรรมดา", "Common"],
	"rarity_rare": ["หายาก", "Rare"],
	"rarity_legendary": ["ตำนาน", "Legendary"],
	"banner_line": ["ชุดซัมมอนเนอร์ชุดใหม่อยู่ที่แท่นพิมพ์", "New Summoner outfits are on the press."],
	"banner_go": ["ไปที่แท่นพิมพ์", "Go to Banner Press"],
	"account": ["บัญชี", "Account"],
	# card character screen
	"tab_equipment": ["อุปกรณ์", "Equipment"],
	"card_of": ["การ์ด %d จาก %d", "Card %d of %d"],
	"prev_card": ["< %s", "< %s"],
	"next_card": ["%s >", "%s >"],
	"slot_earring": ["ต่างหู", "Earring"], "slot_necklace": ["สร้อยคอ", "Necklace"], "slot_ring": ["แหวน", "Ring"],
	"slot_hat": ["หมวก", "Hat"], "slot_shirt": ["เสื้อ", "Shirt"], "slot_pants": ["กางเกง", "Pants"], "slot_shoes": ["รองเท้า", "Shoes"],
	"slot_armband": ["ปลอกแขน", "Armband"], "slot_bracelet": ["กำไล", "Bracelet"], "slot_weapon": ["อาวุธ", "Weapon"], "slot_back": ["หลัง", "Back"],
	"storage_title": ["คลัง (ใช้ร่วมทุกการ์ด)", "Storage  (shared by all cards)"],
	"filter_all": ["ทั้งหมด", "All"], "filter_weapon": ["อาวุธ", "Weapons"], "filter_armor": ["ชุดเกราะ", "Armor"], "filter_trinket": ["เครื่องประดับ", "Trinkets"],
	"equip": ["สวม", "Equip"],
	"unequip": ["ถอด", "Unequip"],
	"refine": ["ตีบวก", "Refine"],
	"repair": ["ซ่อม", "Repair"],
	"durability": ["ความทนทาน", "Durability"],
	"pick_piece": ["แตะชิ้นอุปกรณ์เพื่อดูรายละเอียด", "Tap a piece to see its details"],
	"empty_slot_line": ["ยังไม่ได้สวม: แตะของในคลังที่ใส่ช่องนี้ได้", "Nothing worn. Tap a piece in Storage that fits this slot."],
	"char_hint": ["แตะ = รายละเอียด · แตะสองครั้ง = สวม / ถอด · Esc / B = กลับ", "Tap a piece = details  ·  Double-tap = wear / take off  ·  Esc / B = back"],
	"outfit_body": ["ผม ตา ชุด และสีผิวของการ์ดนี้แต่งได้ที่ตัวแต่งหน้าตา", "Hair, eyes, outfit and skin of this card are set in the look editor."],
	"open_editor": ["เปิดตัวแต่งหน้าตา", "Open the look editor"],
	"worn_ok": ["สวมแล้ว", "Equipped"],
	"took_off_ok": ["ถอดไปไว้ในคลังแล้ว", "Moved to Storage"],
	"err_offhand_two_hand": ["อาวุธสองมือ ถือโล่ไม่ได้", "A two-handed weapon leaves no hand for a shield"],
	"err_level_too_low": ["เลเวลการ์ดไม่ถึง", "This card's level is too low"],
	"req_lv_short": ["เลเวล %d", "Lv %d"],
	"req_level_line": ["ต้องเลเวล %d", "Requires level %d"],
	"err_weapon_required": ["ต้องถืออาวุธไว้เสมอ", "A weapon must stay equipped"],
	"equip_need_level": ["สวมไม่ได้: ต้องเลเวลการ์ด %d (ตอนนี้ %d)", "Can't wear: needs card level %d (now %d)"],
	"unequip_weapon_note": ["ถอดไม่ได้: สวมอาวุธชิ้นอื่นเพื่อเปลี่ยนแทน", "Equip another weapon to replace it"],
	"shop_bulk_white": ["ขาวทั้งหมด", "White"],
	"shop_bulk_blue": ["น้ำเงินทั้งหมด", "Blue"],
	"shop_bulk_both": ["ขาว+น้ำเงิน", "White+Blue"],
	"shop_bulk_line": ["%s %d · %d ทอง", "%s %d · %dg"],
	"shop_bulk_sure": ["แตะอีก: ขาย %d ชิ้น %d ทอง", "Again: sell %d for %dg"],
	"shop_bulk_none": ["ว่าง", "none"],
	"shop_bulk_sold": ["ขาย %d ชิ้น ได้ %d ทอง", "Sold %d items for %d gold"],
	"shop_mark_full": ["เลือกได้ครั้งละ %d ชิ้น ขายชุดนี้ก่อน", "Up to %d marked per sale: sell these first"],
	"shop_bulk_hint": ["ไม่ขายของที่สวม ฝังเรลิก ชุดบอส ของเริ่มต้น", "Never sells worn, relic, boss or starter pieces"],
	"err_reskill_required": ["ต้องรีเซ็ตสกิลก่อนเปลี่ยนอาวุธ", "Reset the skills before changing weapon family"],
	"err_bag_full": ["คลังเต็ม", "Storage is full"],
	"err_invalid_slot": ["ใส่ช่องนี้ไม่ได้", "That doesn't fit there"],
	"err_not_available_here": ["ทำตอนนี้ไม่ได้", "Not available here"],
	"err_unknown": ["ทำไม่สำเร็จ", "That didn't work"],
	"waiting": ["รอเซิร์ฟเวอร์…", "Waiting for the server..."],
	"slot_offhand": ["มือรอง", "Off-hand"],
	"slot_locked": ["ล็อก", "Locked"],
	"slot_closed_line": ["ช่องนี้ใช้ได้เฉพาะ %s", "Only %s can use this slot."],
	"stat_HP": ["HP", "HP"], "stat_ATK": ["ATK", "ATK"], "stat_DEF": ["DEF", "DEF"], "stat_CRIRATE": ["คริ", "CRIT"],
	"refine_share": ["(+%s จากตีบวก)", "(+%s refine)"],
	"tier_normal": ["ธรรมดา", "Normal"], "tier_rare": ["หายาก", "Rare"], "tier_epic": ["มหากาพย์", "Epic"], "tier_legendary": ["ตำนาน", "Legendary"],
	"durability_of": ["%d / %d", "%d / %d"],
	"cost_gold": ["%d ทอง", "%d gold"],
	"cost_free": ["ฟรี", "free"],
	"refine_max": ["ตีบวกสูงสุดแล้ว", "Max refine"],
	"like_new": ["ไม่ต้องซ่อม", "Like new"],
	"vs_worn": ["เทียบกับที่สวม:", "vs worn:"],
	"vs_empty": ["ช่องนี้ยังว่าง", "slot is empty"],
	"two_hand_note": ["อาวุธสองมือ: ใช้ทั้งสองมือ ถือโล่ไม่ได้", "Two-handed: uses both hands, no shield"],
	"dual_note": ["มีดคู่: ใช้ทั้งสองมือ ถือโล่ไม่ได้", "Dual daggers: uses both hands, no shield"],
	"fits_count": ["ในคลังมี %d ชิ้นที่ใส่ช่องนี้ได้ (มีกรอบทอง)", "%d piece(s) in Storage fit this slot (gold frame)."],
	"fits_none": ["ในคลังยังไม่มีชิ้นที่ใส่ช่องนี้ได้", "Nothing in Storage fits this slot yet."],
	"storage_none_for_class": ["ในคลังไม่มีชิ้นที่คลาสนี้ใส่ได้", "No items in Storage for this class."],
	"storage_empty": ["คลังว่าง มอนสเตอร์ดรอปอุปกรณ์", "Storage is empty. Monsters drop gear."],
	"refined_ok": ["ตีบวกสำเร็จ: +%d", "Refined to +%d"],
	"refine_failed": ["ตีบวกไม่สำเร็จ: เหลือ +%d", "Refine failed: now +%d"],
	"repaired_ok": ["ซ่อมแล้ว", "Repaired"],
	"char_hint_touch": ["แตะ = รายละเอียด · แตะสองครั้ง = สวม / ถอด · Q / E = เปลี่ยนการ์ด · Esc / B = กลับ", "Tap a piece = details  ·  Double-tap = wear / take off  ·  Q / E = switch card  ·  Esc / B = back"],
	"err_slot_closed": ["การ์ดนี้ใช้ช่องนี้ไม่ได้", "This card can't use that slot"],
	"err_cannot_afford": ["เงินหรือวัสดุไม่พอ", "Not enough gold or materials"],
	"err_nothing_to_repair": ["ไม่ต้องซ่อม", "Nothing to repair"],
	"err_no_workbench": ["ยังไม่มีโต๊ะช่าง", "The workbench is not built"],
	"err_max_level": ["สูงสุดแล้ว", "Already at the maximum"],
	"err_not_configured": ["ยังไม่เปิดใช้", "Not available yet"],
	"err_item_destroyed": ["ชิ้นนี้พังแล้ว", "That piece is destroyed"],
	"err_nothing_worn": ["ไม่ได้สวมอะไรอยู่", "Nothing is worn there"],
	"err_conflict": ["ข้อมูลเปลี่ยน ลองใหม่", "Something changed, try again"],
	"err_invalid_item": ["ทำกับชิ้นนี้ไม่ได้", "That can't be done to this piece"],
	"err_item_not_owned": ["ไม่พบชิ้นนี้", "That piece is gone"],
	"err_no_session": ["ยังไม่เชื่อมต่อ", "Not connected"],
	"err_invalid_card": ["การ์ดไม่ถูกต้อง", "Unknown card"],
	"err_card_level_too_low": ["เลเวลการ์ดยังไม่ถึง", "This card's level is too low"],
	"err_not_eligible": ["ชิ้นนี้เลื่อนขั้นไม่ได้", "This piece can't be tiered up"],
	"err_no_card": ["เลือกการ์ดที่จะใช้ชิ้นนี้ก่อน", "Pick the card this piece is for"],
	"err_not_enough_gold": ["ทองไม่พอ", "Not enough gold"],
	"err_not_enough_coins": ["เหรียญไม่พอ", "Not enough coins"],
	"err_box_empty": ["กล่องนี้ยังว่าง", "This box is empty."],
	"err_unknown_box": ["ไม่พบกล่องนี้", "Unknown box"],
	"err_already_level": ["เลเวล 15 แล้ว", "Already level 15"],
	"err_deprecated": ["ฟีเจอร์นี้ถูกแทนที่แล้ว", "That feature was replaced"],
	# hub service panels (Blacksmith, Storage)
	"gold": ["ทอง", "Gold"],
	"upgrade_tier": ["เลื่อนขั้น", "Tier up"],  # the Blacksmith button (Boss 2026-11-16 replaced the substat Upgrade)
	"tier_up_line": ["เลื่อนขั้น: %s · %s", "Tier up: %s  ·  %s"],
	"main_mul": ["ค่าหลัก x%s", "main x%s"],
	"tier_up_req": ["ต้องเลเวลการ์ด %d (ตอนนี้ %d)", "Requires card level %d (now %d)"],
	"tiered_up": ["เลื่อนขั้นแล้ว: %s", "Tiered up: %s"],
	"repair_all": ["ซ่อมทั้งหมด", "Repair all"],
	"repair_all_hint": ["ซ่อมทุกชิ้นที่การ์ดนี้สวม", "Repairs everything this card wears"],
	"smith_pick": ["เลือกชิ้นอุปกรณ์", "Pick a piece"],
	"smith_none": ["คลังยังไม่มีอุปกรณ์", "No gear in Storage yet"],
	"smith_refine_line": ["ตีบวก -> +%d: %s · โอกาส %d%%", "Refine to +%d: %s  ·  %d%% chance"],
	"smith_refine_fail": ["(พลาด: เหลือ +%d)", "(fail: drops to +%d)"],
	"smith_repair_line": ["ซ่อม: %s · คืน %d แต้ม", "Repair: %s  ·  restores %d points"],
	"repaired_for": ["ซ่อมแล้ว (%s)", "Repaired (%s)"],
	"repaired_all": ["ซ่อม %d ชิ้น ใช้ %d ทอง · ข้าม %d", "Repaired %d piece(s) for %d gold  ·  skipped %d"],
	"store_tab_stash": ["คลัง", "Storage"],
	"store_tab_vault": ["ห้องนิรภัย", "Vault"],
	"wear_on": ["ใส่ให้การ์ด...", "Wear on card..."],
	"wear_on_title": ["ใส่ให้การ์ดใบไหน?", "Wear it on which card?"],
	"worn_on": ["%s สวมแล้ว", "Worn by %s"],
	"to_vault": ["ไปห้องนิรภัย", "To vault"],
	"to_stash": ["ไปคลัง", "To Storage"],
	"moved_to_vault": ["ย้ายไปห้องนิรภัยแล้ว", "Moved to the vault"],
	"moved_to_stash": ["ย้ายไปคลังแล้ว", "Moved to Storage"],
	"discard": ["ทิ้ง", "Discard"],
	"discard_confirm": ["ทิ้ง %s? ทิ้งแล้วเอาคืนไม่ได้", "Discard %s? It can't be undone."],
	"discarded": ["ทิ้งแล้ว", "Discarded"],
	"err_storage_full": ["ห้องนิรภัยเต็ม", "The vault is full"],
	"err_backpack_full": ["คลังเต็ม", "Storage is full"],
	"err_item_not_in_container": ["ชิ้นนี้ไม่ได้อยู่ในคลัง", "That piece isn't in Storage"],
	"err_invalid_container": ["ทำที่นี่ไม่ได้", "Not possible here"],
	# Tailor
	"diamonds": ["เพชร", "Diamonds"],
	"tailor_hair": ["ผม", "Hair"],
	"tailor_eyes": ["สีตา", "Eyes"],
	"tailor_part_iris_style": ["แบบม่านตา", "Iris style"],
	"tailor_part_eye_color": ["สีตา", "Eye colour"],
	"tailor_part_hair": ["ทรงผม", "Hair style"],
	"tailor_part_hair_color": ["สีผม", "Hair colour"],
	"tailor_hair_color_apply": ["ใช้สีนี้", "Apply colour"],
	"tailor_hair_color_default": ["ค่าเริ่มต้น", "Default"],
	"iris_style_0": ["Classic", "Classic"], "iris_style_1": ["Starry Violet", "Starry Violet"], "iris_style_3": ["03 · Solar Flame", "Solar Flame"],
	"iris_style_6": ["06 · Lavender Orbit", "Lavender Orbit"], "iris_style_7": ["07 · Sunburst", "Sunburst"], "iris_style_9": ["09 · Pastel Halo", "Pastel Halo"],
	"iris_style_10": ["10 · Astral Sigil", "Astral Sigil"],
	"tailor_skin": ["สีผิว", "Skin"],
	"tailor_summoner": ["ซัมมอนเนอร์", "Summoner"],
	"summoner_create_title": ["สร้างซัมมอนเนอร์", "Create your Summoner"],
	"summoner_confirm": ["ยืนยัน", "Confirm"],
	"summoner_hair": ["ผม", "Hair"],
	"summoner_eyes": ["ตา", "Eyes"],
	"summoner_skin": ["ผิว", "Skin"],
	"summoner_outfit": ["ชุด", "Outfit"],
	"iris_style_11": ["หมึกปากกา", "Quill Ink"],
	"iris_style_12": ["แสงเทียน", "Candle Glow"],
	"iris_style_13": ["แก้วทะเล", "Sea Glass"],
	"tailor_makeup": ["แต่งตา", "Makeup"],
	"tailor_base_outfit": ["ชุดพื้นฐาน", "Base outfit"],
	"tailor_look_line": ["ตอนนี้: %s · แตะเพื่อเปลี่ยน (ฟรี)", "Now: %s  ·  tap a choice to change it (free)"],
	"tailor_changed": ["เปลี่ยนเป็น %s แล้ว", "Changed to %s"],
	"eye_color_turquoise": ["ฟ้า", "Turquoise"], "eye_color_green": ["เขียว", "Green"], "eye_color_violet": ["ม่วง", "Violet"], "eye_color_brown": ["น้ำตาล", "Brown"],
	"skin_fair": ["ขาว", "Fair"], "skin_natural": ["ธรรมชาติ", "Natural"], "skin_tan": ["แทน", "Tan"], "skin_deep": ["เข้ม", "Deep"],
	"err_cosmetic_not_owned": ["ยังไม่มีชิ้นนี้ ซื้อก่อน", "You don't own this piece yet"],
	"err_not_enough_diamonds": ["เพชรไม่พอ", "Not enough diamonds"],
	"err_already_owned": ["มีครบทุกการ์ดแล้ว", "You already own one for every card"],
	"err_invalid_cosmetic": ["ใช้ชิ้นนี้ไม่ได้", "That piece isn't available"],
	# Shop
	"shop_tab_buy": ["ซื้อ", "Buy"],
	"shop_tab_sell": ["ขาย", "Sell"],
	"shop_empty_stock": ["ร้านยังไม่มีของขายตอนนี้", "The merchant has nothing for sale right now."],
	"shop_empty_stock_line": ["กลับมาใหม่ภายหลัง", "Come back later."],
	"shop_buy_for": ["ซื้อ (%d ทอง)", "Buy (%d gold)"],
	"shop_sell_for": ["ขาย (%d ทอง)", "Sell (%d gold)"],
	"shop_sell_marked": ["ขายที่เลือก %d ชิ้น (%d ทอง)", "Sell %d marked (%d gold)"],
	"shop_mark": ["เลือก", "Mark"],
	"shop_unmark": ["ไม่เลือก", "Unmark"],
	"shop_price_line": ["ราคาขาย: %d ทอง", "Sells for %d gold"],
	"shop_marked_line": ["เลือกไว้ %d ชิ้น รวม %d ทอง", "%d marked  ·  %d gold"],
	"shop_materials": ["วัสดุ", "Materials"],
	"shop_sell_material": ["ขาย %d %s (%d ทอง)", "Sell %d %s (%d gold)"],
	"shop_sold": ["ขายแล้ว ได้ %d ทอง", "Sold for %d gold"],
	"shop_bought": ["ซื้อ %s แล้ว", "Bought %s"],
	"shop_nothing_to_sell": ["คลังว่าง ไม่มีของจะขาย", "Storage is empty: nothing to sell"],
	"shop_not_sellable": ["ขายชิ้นนี้ไม่ได้", "This piece can't be sold"],
	# Boss loot (design/gdd/boss-loot.md): coin shop + relic sockets
	"shop_coins": ["เหรียญ %d", "Coins %d"],
	"shop_price_coins": ["%d เหรียญ", "%d coins"],
	"shop_buy_coins": ["ซื้อ (%d เหรียญ)", "Buy (%d coins)"],
	"shop_need_coins": ["ต้องใช้ %d เหรียญ (มี %d)", "Need %d coins (have %d)"],
	"shop_need_gold": ["ต้องใช้ %d ทอง (มี %d)", "Need %d gold (have %d)"],
	"shop_boss_piece": ["ชิ้นเซ็ตบอส · ช่องเรลิก 1 ช่อง", "Boss set piece  ·  1 Relic socket"],
	# Boss 2026-11-21: boss pieces always SHOW the top tier (gold); only their stats still roll at purchase
	"shop_tier_random": ["เกรดบอส (ทอง) · ค่าพลังสุ่ม", "Boss tier (gold)  ·  random stats"],  # the detail note (always shown for a boss piece, even when short of coins)
	"shop_tier_random_short": ["ค่าสุ่ม", "Random stats"],  # the same on a stock tile
	"relic_empty": ["ช่องเรลิก: ว่าง", "Relic socket: empty"],
	"relic_in": ["เรลิก: %s", "Relic: %s"],
	"relic_socket_btn": ["ใส่เรลิก", "Socket"],
	"relic_unsocket_btn": ["ถอดเรลิก", "Unsocket"],
	"relic_none_owned": ["ยังไม่มีเรลิก (ดรอปจากบอส)", "No Relic yet (bosses drop them)"],
	"relic_socketed": ["ใส่ %s แล้ว", "Socketed %s"],
	"relic_removed": ["ถอด %s คืนคลังแล้ว", "%s returned to storage"],
	"err_no_relic": ["ไม่มีเรลิก", "No Relic to socket"],
	"err_no_socket": ["ชิ้นนี้ไม่มีช่องเรลิก", "This piece has no Relic socket"],
	"err_socket_full": ["ช่องเรลิกไม่ว่าง", "The Relic socket is taken"],
	"err_socket_empty": ["ไม่มีเรลิกในช่อง", "No Relic in the socket"],
	"err_invalid_relic": ["เรลิกไม่ถูกต้อง", "Unknown Relic"],
	"summary_boss_coin": ["+%d %s", "+%d %s"],
	"summary_boss_relic": ["%s!", "%s!"],
	# Boss option (Boss 2026-11-21, data/items/boss_options.json): gold boss-drop pieces with a status-on-hit proc
	"boss_option": ["ออปชันบอส: โจมตีโดน %s%% ติด%s %s วิ (คูลดาวน์ %s วิ)", "Boss option: %s%% on hit: %s %ss (cooldown %ss)"],
	"boss_tag": ["บอส", "BOSS"],
	"err_not_sellable": ["ขายชิ้นนี้ไม่ได้", "That can't be sold"],
	"err_price_changed": ["ราคาเปลี่ยน ลองใหม่", "The price changed, try again"],
	"err_gold_limit": ["ทองเต็มแล้ว", "You can't hold more gold"],
	"err_stash_full": ["คลังเต็ม", "Storage is full"],
	"err_invalid_product": ["ไม่มีสินค้านี้", "That isn't for sale"],
	"err_invalid_count": ["จำนวนไม่ถูกต้อง", "Wrong amount"],
	"err_invalid_material": ["ไม่มีวัสดุนี้", "Unknown material"],
	# settings panel (client/graphics_panel.gd); "settings" and "close" are above
	"svc_settings": ["ตั้งค่า", "Settings"],
	"gfx_sec_quality": ["ความละเอียด", "Quality"],
	"gfx_sec_drawn": ["ลายเส้น", "Drawn look"],
	"gfx_sec_scene": ["ฉาก", "Scene"],
	"gfx_sec_effects": ["เอฟเฟกต์", "Effects"],
	"gfx_sharpness": ["ความคมชัดหน้าจอ", "Screen sharpness"],  ## graphics_options.gd screen_sharpness (web canvas DPR cap)
	"gfx_sharp_normal": ["ปกติ", "Normal"],
	"gfx_sharp_high": ["สูง", "High"],
	"gfx_sharp_max": ["สุด", "Max"],
	"gfx_sharp_hint": ["ความคมชัดหน้าจอ: ปกติลื่นที่สุด · สูง/สุด คมขึ้นบนจอความละเอียดสูงแต่หนักเครื่อง", "Screen sharpness: Normal runs smoothest; High / Max are crisper on high-res screens but heavier"],
	"gfx_render_scale": ["ความละเอียด 3D", "3D resolution"],
	"gfx_scale_normal": ["ปกติ 50%", "Normal 50%"],
	"gfx_scale_high": ["สูง 75%", "High 75%"],
	"gfx_scale_ultra": ["สุด 100%", "Ultra 100%"],
	"gfx_scale_hint": ["ลดความละเอียดเฉพาะฉาก 3D · UI เท่าเดิม · 60 เฟรมใช้แบตมากกว่า", "Only the 3D scene changes; menus stay sharp. 60 fps uses more battery"],
	"gfx_aa": ["ลบรอยหยัก", "Anti-aliasing"],
	"gfx_aa_2": ["2×", "2×"],
	"gfx_aa_4": ["4×", "4×"],
	"gfx_on": ["เปิด", "On"],
	"gfx_off": ["ปิด", "Off"],
	"gfx_auto_lowered": ["ลดกราฟิกอัตโนมัติ", "Graphics lowered automatically"],  ## client/graphics_runtime.gd toast (auto quality, once)
	"gfx_drawn_style": ["ลายเส้นวาดมือ", "Drawn style"],
	"gfx_frame_cap": ["อัตราเฟรม", "Frame rate"],
	"gfx_fps_30": ["30", "30"],
	"gfx_fps_60": ["60", "60"],
	"gfx_drawn_hint": ["เปิด: ฉากลายหมึกและเส้นขอบตัวละคร · เครื่องช้าและมือถือ (ค่าเริ่มต้น) ไม่มีเส้นขอบฮีโร่", "On: ink-painted stage and outlines; slow devices and phones (by default) skip hero outlines"],
	"gfx_outline": ["เส้นขอบโมเดล", "Model outline"],
	"gfx_shadows": ["เงาฉาก", "Shadows"],
	"gfx_lights": ["แสงตกแต่ง", "Decorative lights"],
	"gfx_fog": ["หมอก", "Fog"],
	"gfx_glow": ["แสงฟุ้ง", "Glow"],
	"gfx_metal": ["ประกายโลหะ", "Metal shine"],
	"gfx_combat_vfx": ["เอฟเฟกต์ต่อสู้ / ริ้วอาวุธ", "Combat effects / trails"],
	"lang_row": ["Language", "Language"],  ## a menu label: English in both (only descriptions change language)
	"lang_en": ["EN", "EN"],
	"lang_th": ["TH", "TH"],
	"lang_hint": ["Thai changes skill and item descriptions only; menus stay English.", "Thai changes skill and item descriptions only; menus stay English."],
	"gfx_note": ["จำค่าบนอุปกรณ์นี้ · เกมยังดำเนินต่อ", "Saved on this device · the game keeps running"],
	"zone_zone_locked": ["โซนนี้ยังไม่เปิด ทำเควสต์และโค่นบอสโซนก่อนหน้าก่อน", "This zone is still locked: finish its quest and beat the previous boss"],
	"zone_invalid_journey": ["ไม่พบด่านนี้บนเซิร์ฟเวอร์ ลองอัปเดตเกม", "The server doesn't know this stage, try updating the game"],
	# fight menu (client/fight_menu.gd): the gear in the fight HUD (beta feedback 2026-12-12)
	"fm_open": ["เมนู (เสียง / ถอนทัพ)", "Menu (sound / retreat)"],
	"fm_title": ["เมนู", "Menu"],
	"fm_sound": ["เสียง", "Sound"],
	"fm_master": ["ทั้งหมด", "Master"],
	"fm_music": ["ดนตรี", "Music"],
	"fm_effects": ["เอฟเฟกต์", "Effects"],
	"fm_off": ["ปิด", "Off"],
	"fm_graphics": ["กราฟิก…", "Graphics…"],
	"fm_leave": ["ออกจากการต่อสู้", "Leave the fight"],
	"fm_retreat": ["ยอมแพ้", "Retreat"],
	"fm_confirm_q": ["ยอมแพ้จริงไหม?", "Retreat now?"],
	"fm_confirm_yes": ["ยอมแพ้", "Yes, retreat"],
	"fm_confirm_no": ["สู้ต่อ", "Keep fighting"],
	"fm_cost_retreat": ["กลับบ้านตอนนี้: ของในเป้เข้าคลัง ได้ XP การ์ดตามเวฟที่ผ่าน รอบนี้จบ", "Go home now: your bag goes to storage and card XP is paid for the waves cleared. The run ends."],
	"fm_cost_abandon": ["ออกตอนนี้: ของในเป้หายหมด คลังและของที่สวมอยู่ไม่หาย ได้ XP การ์ดตามเวฟที่ผ่าน", "Leave now: the loot in your bag is lost; storage and worn gear are kept. Card XP is paid for the waves cleared."],
	"fm_bag": ["ในเป้: %d ชิ้น · %d ทอง", "In the bag: %d items · %d gold"],
	"fm_no_mid_fight": ["ยอมแพ้ระหว่างสู้ยังไม่ได้ ออกได้เฉพาะระหว่างด่านหรือที่แคมป์ ทีมสู้ต่อเอง", "You can't retreat during a fight yet: leaving is only allowed between stages or at a camp. Your squad fights on."],
	"fm_no_leader": ["หัวหน้าห้องเท่านั้นที่สั่งถอนทัพได้", "Only the room leader can retreat"],
	"fm_no_over": ["รอบนี้จบแล้ว", "This run is already over"],
	"fm_no_journey": ["ที่นี่ไม่มีอะไรให้ถอนทัพ", "Nothing to retreat from here"],
	"fm_keeps_running": ["การต่อสู้ยังดำเนินต่อขณะเปิดเมนู", "The fight keeps running while this is open"],
	"fm_sending": ["กำลังส่ง…", "Sending…"],
	"fm_failed": ["ถอนทัพไม่สำเร็จ: %s", "Could not retreat: %s"],
}


## A weapon card's effect line ({stat, value}, logic/boss_cards.gd stat words): "Crit rate +12%".
static func card_effect_text(effect: Dictionary) -> String:
	var v := float(effect.get("value", 0.0))
	var num := str(int(v)) if is_equal_approx(v, roundf(v)) else str(snappedf(v, 0.1))
	return t("card_stat_" + str(effect.get("stat", ""))) % num


static func t(key: String) -> String:
	var entry: Array = STRINGS.get(key, STRINGS_BUILD.get(key, STRINGS_RACE.get(key, [key, key])))
	return str(entry[0 if language == "th" else 1])


## The description language (client/language_options.gd, the Settings "Language" row): "en" or "th". Only
## descriptive text follows it; menus keep `language` (English).
static func desc_language() -> String:
	return preload("res://client/language_options.gd").value()


## A description field of a data entry: `field`_th when the description language is Thai and it is set, else `field`.
static func desc(entry: Dictionary, field: String = "text") -> String:
	if desc_language() == "th" and not str(entry.get(field + "_th", "")).is_empty():
		return str(entry[field + "_th"])
	return str(entry.get(field, ""))


## A word of STRINGS in the description language (description templates such as the boss option line).
static func dt(key: String) -> String:
	var entry: Array = STRINGS.get(key, STRINGS_BUILD.get(key, STRINGS_RACE.get(key, [key, key])))
	return str(entry[0 if desc_language() == "th" else 1])


## Item level (Boss 2026-11-16): the card level a piece needs. Starter pieces (id "starter-...") are level 1 whatever
## their catalog entry says (they are exempt from the requirement); no item / no req_level is level 1.
static func item_level(item, catalog) -> int:
	if item == null or catalog == null or str(item.id).begins_with("starter-"):
		return 1
	return catalog.req_level(str(item.item_id))


## Why Equip is off for a stash piece (pure): {"key": string key of t() or "" when wearable, "args": format args}.
## level_too_low carries (needed level, card level); every other wear problem uses its err_<problem> text.
static func equip_block(problem: String, need_level: int = 0, card_level: int = 0) -> Dictionary:
	if problem.is_empty():
		return {"key": "", "args": []}
	if problem == "level_too_low":
		return {"key": "equip_need_level", "args": [need_level, card_level]}
	return {"key": "err_" + problem, "args": []}


static func equip_block_text(problem: String, need_level: int = 0, card_level: int = 0) -> String:
	var block := equip_block(problem, need_level, card_level)
	if str(block["key"]).is_empty():
		return ""
	var args: Array = block["args"]
	return error_text(problem) if args.is_empty() else t(str(block["key"])) % args


## True when the Unequip button of a worn piece in `slot_id` is off (a card always holds a weapon: swap instead).
static func unequip_blocked(slot_id: String) -> bool:
	return not preload("res://logic/profile.gd").unequip_problem(slot_id).is_empty()


## "Lv 15" / "เลเวล 15" for any piece; "" for no piece.
static func item_level_label(item, catalog) -> String:
	if item == null:
		return ""
	return t("req_lv_short") % item_level(item, catalog)


## True when the viewed card (level `card_level`; -1 = unknown) is below the piece's level: the label is a warning.
static func item_level_low(item, catalog, card_level: int) -> bool:
	return item != null and card_level >= 0 and item_level(item, catalog) > card_level


static func class_name_of(class_id: String) -> String:
	var key := "class_" + class_id
	return t(key) if STRINGS.has(key) else class_id.replace("_", " ").capitalize()


static func hair_name(hair_id: String) -> String:
	return t("hair_prefix") + hair_id.to_upper()


## Name of an outfit / makeup choice (the ids are the ones of logic/card_deck.gd).
static func choice_name(part: String, choice: String) -> String:
	var key := "%s_%s" % [part, choice]
	return t(key) if STRINGS.has(key) else choice


# ------------------------------------------------------------------ palette and art lookups
static func palette(class_id: String) -> Dictionary:
	return CLASSES.get(class_id, CLASS_FALLBACK)


## Dark backdrop of a class card: the art file when it exists, else a flat vertical gradient (see card_frame.gd).
static func backdrop(class_id: String) -> Texture2D:
	return tex(BACKDROP_ART_PREFIX + class_id)


static func backdrop_top(class_id: String) -> Color:
	return NAVY.lerp(palette(class_id)["base"], BACKDROP_MIX_TOP)


static func backdrop_bottom(class_id: String) -> Color:
	return NAVY.lerp(palette(class_id)["base"], BACKDROP_MIX_BOTTOM)


static var _radials := {}


## A soft round gradient (centre colour to edge colour, starting at `inner`), cached per key.
static func radial(key: String, centre: Color, edge: Color, inner: float) -> GradientTexture2D:
	if _radials.has(key):
		return _radials[key]
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, inner, 1.0])
	gradient.colors = PackedColorArray([centre, centre, edge])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	_radials[key] = texture
	return texture


static func vignette() -> GradientTexture2D:
	return radial("vignette", VIGNETTE_CLEAR, VIGNETTE_COLOR, VIGNETTE_INNER)


## Soft contact shadow under a card character's feet (stretched to an ellipse by the caller).
static func scene_shadow() -> GradientTexture2D:
	return radial("scene_shadow", SCENE_SHADOW_COLOR, SCENE_SHADOW_CLEAR, SCENE_SHADOW_INNER)


static func figure_halo() -> GradientTexture2D:
	return radial("halo", FIGURE_HALO_COLOR, FIGURE_HALO_CLEAR, 0.0)


static func clear_style() -> StyleBox:
	return StyleBoxEmpty.new()


static func tex(art_name: String) -> Texture2D:
	var path := ART_DIR + art_name + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Layout scale of a screen size: the 1920x1080 reference fitted into it.
static func scale_for(screen: Vector2) -> float:
	return clampf(minf(screen.x / REF_SIZE.x, screen.y / REF_SIZE.y), SCALE_MIN, SCALE_MAX)


static func is_phone(screen: Vector2) -> bool:
	return screen.x / maxf(screen.y, 1.0) >= PHONE_ASPECT


## Design size for panel text. Desktop returns `token`. A phone raises body copy to FONT_PANEL_BODY_PHONE
## and titles (tokens at FONT_CHAR_TAB and up) to FONT_PANEL_TITLE_PHONE. A token that is already a phone
## size is left alone, so a caller can pass FONT_HUB_HOME_STAGE_PHONE through twice.
static func panel_font(token: int, on_phone: bool) -> int:
	if not on_phone:
		return token
	if token == FONT_PANEL_BODY_PHONE or token == FONT_PANEL_TITLE_PHONE or token == FONT_HUB_HOME_STAGE_PHONE or token == FONT_HUB_HOME_DOCK_PHONE or token == FONT_HUB_HOME_PROMPT_PHONE:
		return token
	if token >= FONT_CHAR_TAB:
		return maxi(token, FONT_PANEL_TITLE_PHONE)
	return maxi(token, FONT_PANEL_BODY_PHONE)


# ------------------------------------------------------------------ fonts and text
static func _font(path: String, fallback: Font) -> Font:
	if ResourceLoader.exists(path):
		var face: Font = load(path)
		if face != null:
			return face
	return fallback


static func display_font() -> Font:
	return _font(FONT_DISPLAY_PATH, InkUi.display_font())


static func medium_font() -> Font:
	return _font(FONT_MEDIUM_PATH, InkUi.display_font())


static func body_font() -> Font:
	return InkUi.font()


## Styles a Label / Button text. `role` is one of the FONT_ sizes (at 1080p), `s` the layout scale.
static func style_text(control: Control, size: int, color: Color, s: float, outline: int = 0, face: String = "display", outline_color: Color = INK) -> void:
	var px := maxi(int(round(size * s)), FONT_MIN)
	control.add_theme_font_size_override("font_size", px)
	control.add_theme_color_override("font_color", color)
	control.add_theme_color_override("font_outline_color", outline_color)
	control.add_theme_constant_override("outline_size", int(round(outline * s)) if outline > 0 else 0)
	var font: Font = display_font() if face == "display" else (medium_font() if face == "medium" else body_font())
	if font != null:
		control.add_theme_font_override("font", font)
	for state in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		if control is Button:
			control.add_theme_color_override(state, color)
	if control is Button:
		control.add_theme_color_override("font_disabled_color", Color(color, 0.6))


## A new Label (never takes clicks).
static func label(text: String, size: int, color: Color, s: float, outline: int = 0, face: String = "display", outline_color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	style_text(l, size, color, s, outline, face, outline_color)
	return l


# ------------------------------------------------------------------ hub helpers
## Hub text: dark ink on parchment (outline 0) or cream with a dark outline over the scene.
static func hub_text(control: Control, size: int, color: Color, s: float, outline: int = 0, face: String = "display", on_phone: bool = false) -> void:
	style_text(control, panel_font(size, on_phone), color, s, outline, face, HUB_OUTLINE)


static func hub_label(text: String, size: int, color: Color, s: float, outline: int = 0, face: String = "display") -> Label:
	var l := label(text, size, color, s, outline, face, HUB_OUTLINE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # the label may be set narrower than its text (hub_fit shrinks it first)
	return l


## Styles `control` at the largest size <= `size` whose `text` fits `width` screen px (never under FONT_MIN).
static func hub_fit(control: Control, text: String, size: int, width: float, color: Color, s: float, outline: int = 0, face: String = "display", on_phone: bool = false) -> void:
	var design := panel_font(size, on_phone)
	var floor := PHONE_TEXT_FLOOR if on_phone else FONT_MIN
	var font: Font = display_font() if face == "display" else (medium_font() if face == "medium" else body_font())
	var px := maxi(int(round(design * s)), floor)
	while px > floor and font != null and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	# Still too wide at the floor in the serif display face: use the narrower medium face instead of an ellipsis.
	if face == "display" and font != null and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		var narrow := medium_font()
		if narrow != null and narrow.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x < font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x:
			face = "medium"
			px = maxi(int(round(design * s)), floor)
			while px > floor and narrow.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
				px -= 1
	style_text(control, 1, color, 1.0, 0, face, HUB_OUTLINE)
	control.add_theme_font_size_override("font_size", px)
	control.add_theme_constant_override("outline_size", int(round(outline * s)) if outline > 0 else 0)


## Side inset in screen px: the reference edge, plus the notch inset on phones, and at least the device's safe area.
static func hub_safe_x(screen: Vector2, s: float, device_px: float = 0.0) -> float:
	var x := HUB_SAFE.x * s
	if is_phone(screen):
		x += HUB_PHONE_SAFE_X * s
	return maxf(x, device_px)


## A tap size (unscaled px): at least HUB_TAP_MIN_PHONE on a phone.
## An exact font size in canvas px (after a fitting loop chose it).
static func set_font_px(control: Control, px: int) -> void:
	control.add_theme_font_size_override("font_size", maxi(px, 1))


static func tap(size: float, phone: bool) -> float:
	return maxf(size, HUB_TAP_MIN_PHONE) if phone else size


static func hub_paper(s: float) -> StyleBox:
	return flat(HUB_PAPER, HUB_PAPER_EDGE, HUB_LINE * 0.5, HUB_RADIUS * 0.5, s)


static func hub_leather(s: float) -> StyleBox:
	return flat(HUB_LEATHER, HUB_LEATHER_EDGE, HUB_LINE, HUB_RADIUS, s, true)


static func hub_shade(color: Color) -> StyleBox:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	return box


static func hub_pill(s: float) -> StyleBox:
	return flat(HUB_PILL, HUB_GOLD_EDGE, 2.0, HUB_GOLD_SIZE.y * 0.5, s)


static func hub_strip(s: float) -> StyleBox:
	return flat(HUB_STAT_STRIP, HUB_STAT_STRIP, 0.0, 12.0, s)


static func hub_bar(fill: Color, s: float) -> StyleBox:
	return flat(fill, HUB_LEATHER_EDGE, 1.0, CHAR_BAR_H * 0.5, s)


static func hub_badge(s: float) -> StyleBox:
	return flat(HUB_BADGE, HUB_BADGE_RING, 3.0, HUB_BADGE_R + 3.0, s)


static func hub_line(color: Color) -> StyleBox:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	return box


## A vertical window gradient: the class accent on top, dark leather at the bottom.
## Soft class-tinted light behind the hub card character (the backdrop layer that slides against the tilt).
static func hub_window_glow(class_id: String) -> GradientTexture2D:
	var light: Color = palette(class_id)["light"]
	return radial("hub_glow_" + class_id, Color(light, HUB_BACK_GLOW_ALPHA), Color(light, 0.0), 0.0)


static func window_gradient(class_id: String, locked: bool = false) -> GradientTexture2D:
	var gradient := Gradient.new()
	var top: Color = HUB_WINDOW_LOCKED if locked else palette(class_id)["shadow"]
	gradient.colors = PackedColorArray([top, HUB_WINDOW_BOTTOM])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 4
	texture.height = 128
	return texture


## Parchment plate buttons (action buttons, the dialog); ghost = text only (the card switcher, filters).
static func hub_button(button: Button, s: float, ghost: bool = false) -> void:
	var states := {"normal": HUB_PAPER, "hover": FRAME_LIGHT, "pressed": PAPER_SHADOW, "disabled": DISABLED}
	for state in states:
		var box: StyleBox = StyleBoxEmpty.new() if ghost else flat(states[state], HUB_LEATHER_EDGE, HUB_LINE * 0.75, 14.0, s, state == "normal" or state == "hover")
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("hover_pressed", button.get_theme_stylebox("pressed"))
	button.add_theme_stylebox_override("focus", hub_focus(s, 16.0))


## Buttons that draw their own art (texture rects inside): no box, but keep the focus ring.
static func bare_button(button: BaseButton, s: float, radius: float = 16.0) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", hub_focus(s, radius))


## Focus ring of the hub (spec §6): 3 px cream outline.
static func hub_focus(s: float, radius: float) -> StyleBoxFlat:
	var focus := ring(HUB_CREAM, 3.0, radius, s)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		focus.set_expand_margin(side, 4.0 * s)
	return focus


static var _grey: ShaderMaterial


## The grey look of locked things (menu entry, card): a desaturating canvas shader.
static func grey_material() -> ShaderMaterial:
	if _grey == null:
		var shader := Shader.new()
		shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV) * COLOR;\n\tfloat g = dot(c.rgb, vec3(0.299, 0.587, 0.114));\n\tCOLOR = vec4(mix(c.rgb, vec3(g), 0.85), c.a);\n}\n"
		_grey = ShaderMaterial.new()
		_grey.shader = shader
	return _grey


## Locked gold set: flat, desaturated gold with no animated sheen.
static var _boss_locked_gold: ShaderMaterial
static var _card_locked_silver: ShaderMaterial
static func card_locked_material(silver: bool) -> ShaderMaterial:
	if not silver: return boss_locked_gold_material()
	if _card_locked_silver == null:
		_card_locked_silver = boss_locked_gold_material().duplicate()
		_card_locked_silver.set_shader_parameter("gold", CARD_SILVER_DARK)
	return _card_locked_silver

static func boss_locked_gold_material() -> ShaderMaterial:
	if _boss_locked_gold == null:
		var shader := Shader.new()
		shader.code = "shader_type canvas_item; uniform vec4 gold : source_color; void fragment() { vec4 c = texture(TEXTURE, UV) * COLOR; float l = dot(c.rgb, vec3(0.3, 0.59, 0.11)); COLOR = vec4(gold.rgb * l * 1.35, c.a); }"
		_boss_locked_gold = ShaderMaterial.new()
		_boss_locked_gold.shader = shader
		_boss_locked_gold.set_shader_parameter("gold", BOSS_LOCKED_GOLD)
	return _boss_locked_gold


## The leather/parchment plate of hub_menu_plate.png as a button skin (action buttons of the hub panels).
static func hub_plate_button(button: Button, s: float) -> void:
	var image := tex(HUB_MENU_PLATE)
	if image == null:
		hub_button(button, s)
		return
	var tints := {"normal": HUB_WHITE, "hover": HUB_HOVER, "pressed": HUB_PRESSED, "disabled": HUB_LOCKED}
	for state in tints:
		var box := StyleBoxTexture.new()
		box.texture = image
		box.region_rect = HUB_PLATE_REGION
		box.texture_margin_left = HUB_PLATE_MARGINS[0]
		box.texture_margin_top = HUB_PLATE_MARGINS[1]
		box.texture_margin_right = HUB_PLATE_MARGINS[2]
		box.texture_margin_bottom = HUB_PLATE_MARGINS[3]
		box.modulate_color = tints[state]
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("hover_pressed", button.get_theme_stylebox("pressed"))
	button.add_theme_stylebox_override("focus", hub_focus(s, 14.0))


## A plain coloured rounded box (tab tints, the detail box) built from tokens.
static func hub_box(fill: Color, edge: Color, line: float, radius: float, s: float) -> StyleBoxFlat:
	return flat(fill, edge, line, radius, s)


## The words of an error reason from logic/commands.gd ("err_<reason>"), or the generic line.
## A disabled button whose word must stay readable on the dark idle plate (Quests Daily "Not done" / "Claimed").
static func readable_disabled(button: Button, color: Color = HUB_INK) -> void:
	button.add_theme_color_override("font_disabled_color", color)


static func error_text(reason: String) -> String:
	return t("err_" + reason) if STRINGS.has("err_" + reason) or STRINGS_BUILD.has("err_" + reason) or STRINGS_RACE.has("err_" + reason) else t("err_unknown")


static func slot_name(slot_id: String) -> String:
	var key := "slot_" + slot_id
	return t(key) if STRINGS.has(key) else slot_id.capitalize()



# ------------------------------------------------------------------ style boxes (the only StyleBoxFlat of the screen)
static func flat(fill: Color, border: Color, border_width: float, radius: float, s: float, sticker: bool = false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(int(round(border_width * s)))
	box.set_corner_radius_all(int(round(radius * s)))
	box.anti_aliasing = true
	if sticker:
		box.shadow_color = STICKER_SHADOW
		box.shadow_offset = Vector2(0.0, SHADOW_DROP * s)
		box.shadow_size = 0
	return box


static func ring(color: Color, width: float, radius: float, s: float) -> StyleBoxFlat:
	var box := flat(Color(color, 0.0), color, width, radius, s)
	box.draw_center = false
	return box


## The real art when ART_DIR has `art_name`, else `fallback`. `margins` = left, top, right, bottom of the 9-slice.
static func skin(art_name: String, margins: Array, fallback: StyleBox) -> StyleBox:
	var image := tex(art_name)
	if image == null:
		return fallback
	var box := StyleBoxTexture.new()
	box.texture = image
	box.texture_margin_left = float(margins[0])
	box.texture_margin_top = float(margins[1])
	box.texture_margin_right = float(margins[2])
	box.texture_margin_bottom = float(margins[3])
	return box


static func panel_paper(s: float, radius: float = 28.0) -> StyleBox:
	return skin("panel_paper", [64, 64, 64, 64], flat(PAPER, INK, OUTLINE_BUTTON, radius, s, true))


## Pill buttons and tabs (§8). kind: "primary" | "secondary" | "icon" | "tab" | "tab_open" | "bubble" | "blob" | "sticker".
## `tint` is the class colour (tab_open), the paint colour (blob) or the sticker colour.
static func button_skin(button: Button, kind: String, s: float, tint: Color = ACTION) -> void:
	var fills := {"normal": PAPER, "hover": FRAME_LIGHT, "pressed": PAPER_SHADOW, "disabled": DISABLED}
	var border_color := INK
	var width := float(OUTLINE_BUTTON)
	var radius := 32.0
	match kind:
		"primary":
			fills = {"normal": ACTION, "hover": ACTION_LIGHT, "pressed": ACTION_SHADOW, "disabled": DISABLED}
			width = OUTLINE_PRIMARY
			radius = 60.0
		"icon":
			width = OUTLINE_ICON
			radius = 64.0
		"tab_open":
			fills = {"normal": tint, "hover": tint, "pressed": tint, "disabled": DISABLED}
		"bubble":
			radius = BUBBLE
		"blob", "sticker":
			fills = {"normal": tint, "hover": tint.lightened(0.15), "pressed": tint.darkened(0.15), "disabled": DISABLED}
			width = OUTLINE_ICON
			radius = BUBBLE
	for state in fills:
		var drop: float = SHADOW_DROP * 0.67 if kind != "primary" else SHADOW_DROP
		var box := flat(fills[state], border_color, width, radius, s, state != "pressed" and state != "disabled")
		if state == "pressed":
			box.content_margin_top = drop * s
		box.shadow_offset = Vector2(0.0, drop * s) if state != "pressed" else Vector2.ZERO
		var art := skin("btn_%s_%s" % [kind, state], [60, 0, 60, 0] if kind == "primary" else [32, 0, 32, 0], box) if kind in ["primary", "secondary"] else box
		button.add_theme_stylebox_override(state, art)
	var focus := ring(FOCUS, FOCUS_WIDTH, radius + 4.0, s)
	focus.expand_margin_left = 3.0 * s
	focus.expand_margin_right = 3.0 * s
	focus.expand_margin_top = 3.0 * s
	focus.expand_margin_bottom = 3.0 * s
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("hover_pressed", button.get_theme_stylebox("pressed"))


static func selected_ring(s: float, radius: float) -> StyleBoxFlat:
	return ring(ACTION, 6.0, radius, s)


static func sky_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([SKY_TOP, SKY_BOTTOM])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	return texture


## The screen sets styles and spacing only through these (no theme overrides in the screen file).
static func panel(control: Control, style: StyleBox) -> void:
	control.add_theme_stylebox_override("panel", style)


static func gap(container: Control, px: float, s: float) -> void:
	container.add_theme_constant_override("separation", int(round(px * s)))


## A theme that only sets the hover tooltip text (size in screen px, the medium face) for the controls under its owner.
static func tooltip_theme(px: int) -> Theme:
	var th := Theme.new()
	th.set_font_size("font_size", "TooltipLabel", maxi(px, FONT_MIN))
	var f := medium_font()
	if f != null:
		th.set_font("font", "TooltipLabel", f)
	return th


static func flow_gap(container: Control, px: float, s: float) -> void:
	container.add_theme_constant_override("h_separation", int(round(px * s)))
	container.add_theme_constant_override("v_separation", int(round(px * s)))


static func margin(container: MarginContainer, px: float, s: float) -> void:
	for side in ["left", "top", "right", "bottom"]:
		container.add_theme_constant_override("margin_" + side, int(round(px * s)))


## Makes a ColorPicker the small hue-wheel + preview of spec §7.2 (no sliders, hex, sampler or presets).
static func simple_picker(picker: ColorPicker) -> void:
	picker.edit_alpha = false
	picker.picker_shape = ColorPicker.SHAPE_HSV_WHEEL
	picker.sampler_visible = false
	picker.color_modes_visible = false
	picker.sliders_visible = false
	picker.hex_visible = false
	picker.presets_visible = false


## A soft glow around a rect (the box itself is clear; only its blurred shadow shows): squad cards, FIGHT, hover.
static func hub_glow(color: Color, spread: float, radius: float, s: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = HUB_CLEAR
	box.shadow_color = color
	box.shadow_size = int(round(spread * s))
	box.set_corner_radius_all(int(round(radius * s)))
	return box


## The display name of the stage FIGHT starts (data file), "" when missing.
static func stage_name(journey_id: String = "") -> String:
	var path := HUB_STAGE_FILE if journey_id.is_empty() else "res://data/journeys/%s.json" % journey_id
	if not FileAccess.file_exists(path):
		return ""
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return str(parsed.get("name", "")) if parsed is Dictionary else ""


## A full-size art picture (scaled to its rect, never takes clicks); empty when the file is missing.
static func art_rect(art_name: String) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(art_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Height / width of an art file (fallback when missing).
static func art_aspect(art_name: String, fallback: float) -> float:
	var image := tex(art_name)
	return float(image.get_height()) / float(image.get_width()) if image != null else fallback


# ------------------------------------------------------------------ hub look outside the hub (Boss 2026-11-12)
## End-of-run summary (client/journey_screen.gd _build_wave_summary), reference units at 1080p.
const SUMMARY_PANEL_W := 1100.0
const SUMMARY_PAD := 44.0
const SUMMARY_GAP := 18.0
const SUMMARY_CELL := 84.0  ## one looted item (hub_item_cell.gd)
const SUMMARY_CELL_GAP := 10.0
const SUMMARY_COLUMNS := 8
const SUMMARY_MAX_ITEMS := 16  ## more than this: "+N more"
const SUMMARY_ICON := 40.0  ## gold coin / material icon
const SUMMARY_BUTTON := Vector2(420.0, 104.0)
const SUMMARY_DIVIDER_H := 3.0
const FONT_SUMMARY_TITLE := 96
const FONT_SUMMARY_STAGE := 34
const FONT_SUMMARY_LINE := 26
const FONT_SUMMARY_BUTTON := 34
## Battle HUD squad cards (client/squad_panel.gd), in the stage's logical pixels (1280x720 base).
const SQUAD_HUD_CARD := Vector2(280.0, 80.0)  ## 74 + SQUAD_HUD_STA_ROOM (stamina strip, Boss 2026-11-19)
const SQUAD_HUD_MARGIN := 10.0
const SQUAD_HUD_GAP := 10.0
const SQUAD_HUD_EMBLEM := 62.0
const SQUAD_HUD_LEATHER := 5.0  ## leather rim around the name parchment
const SQUAD_HUD_BAR_H := 18.0
const SQUAD_HUD_CALLOUT_H := 30.0
const SQUAD_HUD_RADIUS := 12.0
const SQUAD_HUD_SELECT := 4.0  ## the picked card's cream ring
const FONT_SQUAD_HUD_NAME := 17
const FONT_SQUAD_HUD_HP := 14
const FONT_SQUAD_HUD_CALLOUT := 22
const SQUAD_HUD_DEAD := Color(0.55, 0.52, 0.5, 0.75)  ## a fallen card: dimmed (plus the grey shader and "DOWN")
## --- Stamina strip on the squad card (ux-ui 2026-11-19, Boss request): a thin strip under the HP bar, always shown
## while the fighter stands, fill = Fighter.energy / max_energy(). Thinner than the ult strip (8); 6 so it stays
## >= 3 window px on a 844x390 phone (stage scale 0.54). The card grew by SQUAD_HUD_STA_ROOM so the name, the ult
## strip and the HP bar keep their places; the strip takes the room under the HP bar.
const SQUAD_HUD_STA_H := 6.0
const SQUAD_HUD_STA_GAP := 2.0  ## between the HP bar and the strip
const SQUAD_HUD_STA_PAD := 4.0  ## under the strip, to the parchment edge
const SQUAD_HUD_STA_ROOM := 6.0  ## how much the card grew for the strip (SQUAD_HUD_CARD.y was 74)
const SQUAD_HUD_STA := Color("4FB7A6")  ## calm sea-teal (the InkUi.STAMINA family, lifted to read on the dark back)
const SQUAD_HUD_STA_BACK := Color("2A140C")  ## empty strip (the leather edge, like the ult strip)
const SQUAD_HUD_STA_LOW := 0.15  ## under this share the strip warns (the old HUD's "not enough stamina" blink)
const SQUAD_HUD_STA_EMPTY := Color("F0453A")  ## warning fill (InkUi.STAMINA_BLINK family)
const SQUAD_HUD_STA_EMPTY_BACK := Color("7A1C14")  ## warning back: the strip reads red even when the fill is a sliver
const SQUAD_HUD_STA_BLINK_HZ := 3.0  ## warning blinks per second (steady red with reduced motion)
## --- Per-card fight unit (Boss 2026-12-09 "UI per card, small skill frames around the card's circle"; v2 same day:
## card emblems, ink HP bar, centred mirrored pair [ plate (emblem) ][ (emblem) plate ]). Each unit is the card's round
## emblem with its name / HP / stamina plate on its outer side and one small skill frame per equipped build skill on a
## flat arc from the circle's top outward over its own plate (client/squad_panel.gd + client/squad_skill_orbit.gd).
const SQUAD_UNIT_MEDAL := 76.0  ## the card's circle (card emblem medallion)
const SQUAD_UNIT_BARS := Vector2(150.0, 36.0)  ## the HP brush bar + stamina stroke beside the circle (no plate, no name; Boss 2026-12-10)
const SQUAD_UNIT_BARS_GAP := 4.0  ## circle edge to the bars
const SQUAD_UNIT_BARS_DROP := 14.0  ## the bars' middle sits this far below the circle's centre (frames above them)
const SQUAD_UNIT_PILL_W := 170.0  ## the cast name pill's least width
const SQUAD_UNIT_GAP := 6.0  ## between the two emblems of the centred pair (and between units of a longer row)
const SQUAD_UNIT_COMPACT_H := 560  ## windows shorter than this (real px) are phones
const SQUAD_UNIT_K_MAX := 1.5  ## how far a unit may grow on a small screen
const SQUAD_SKILL_MIN_PX := 26.0  ## a skill frame is never under this many real window px (phone 844x390)
const SQUAD_SKILL_FRAME := 34.0  ## one skill frame (square, icon inside)
const SQUAD_SKILL_ORBIT_GAP := 3.0  ## circle top to the first frame
const SQUAD_SKILL_ARC_START := 264.0  ## degrees (screen, 270 = up): the first frame, over the circle's top, a little inward
const SQUAD_SKILL_ARC_RX_K := 3.2  ## the arc is this many times wider than tall (it runs out over the plate)
const SQUAD_SKILL_SPACING := 3.0  ## between two frames along the arc
const SQUAD_SKILL_ARC_W := 3.0  ## the thin ink orbit line behind the frames
const SQUAD_SKILL_EDGE_W := 2.0
const SQUAD_SKILL_READY_W := 3.0  ## a ready frame has a thicker brass edge (shape, not colour only)
const SQUAD_SKILL_INSET := 2.0  ## icon inset inside the frame
const SQUAD_SKILL_RADIUS := 5.0
const SQUAD_SKILL_USED_W := 3.0
const FONT_SQUAD_SKILL_CD := 18  ## seconds left on a cooling frame
const SQUAD_SKILL_USED_S := 0.55  ## the "just used" ring
const SQUAD_SKILL_READY := Color("E2B866")  ## ready edge: bright brass
const SQUAD_SKILL_EDGE := Color("2A140C")  ## cooling / locked edge: dark leather
const SQUAD_SKILL_ORBIT := Color(0.102, 0.063, 0.039, 0.78)  ## the ink orbit line
const SQUAD_SKILL_COOL_TINT := Color(0.74, 0.7, 0.66)  ## a cooling icon is darkened under the wipe
const SQUAD_SKILL_LOCKED_TINT := Color(0.34, 0.33, 0.32, 0.8)  ## a fallen card's skills: dim + grey
const SQUAD_SKILL_WIPE := Color(0.051, 0.035, 0.024, 0.7)  ## the cooldown clock wipe (dark ink)
const SQUAD_SKILL_USED := Color("F0E2C4")  ## the "just used" ring (cream ink, no glow)
const SQUAD_SKILL_TRIGGER := Color("F0E2C4")  ## the trigger skill's diamond mark (shape tells it apart)
const SQUAD_SKILL_NUMBER := Color("F0E2C4")
## The class emblem medallion on each OLD card frame (card_frame_<class>.png, 640x960): its region in art px. Not
## shown any more (a weapon; the cards use the card emblems below).
const CARD_FRAME_EMBLEM := Rect2(496.0, 14.0, 118.0, 118.0)
## Card emblems (Boss 2026-12-09, Set B brush marks cut from art_source/card_emblems/emblems_sheet_b.png by
## tools/ui/cut_card_emblems.py): <card>.png the whole medallion (192 px), <card>_mark.png the mark alone (160 px).
const CARD_EMBLEM_DIR := "res://art/ui/card_emblems/"
const CARD_EMBLEM_MARK_SUFFIX := "_mark"
const CARD_EMBLEM_IDS: Array[String] = ["gravestroke", "inkwright", "vowkeeper", "swiftquill"]
const CARD_MARK_IN_BADGE := 0.86  ## the card medallion's box, of the card badge (CardView, the card editor)
const SQUAD_HP_INK := Color(0.09, 0.06, 0.04, 0.92)  ## the HP bar's dry-brush body (the monsters' ink bar, fighter_view)
const SQUAD_HP_BRUSH := "bar_brush"  ## art/ui/ink_popups/bar_brush.png: body and fill of the ink HP bar
const SQUAD_HP_BODY_GROW := Vector2(6.0, 3.0)  ## the ink body reaches this far past the fill (as the monster bar)
const SQUAD_STA_BRUSH_H := 7.0  ## the stamina stroke (the HP brush, thinner; >= 3.5 window px on a 844x390 phone)
const SQUAD_STA_BODY_GROW_Y := 2.0  ## its ink body reaches this far above/below the fill
const SQUAD_STA_INK := Color(0.09, 0.06, 0.04, 0.88)  ## the stamina stroke's dry-brush body
const SQUAD_STA_INK_LOW := Color("7A1C14")  ## its body under SQUAD_HUD_STA_LOW: reads red even as a sliver
## Battle HUD trip panel and banners (client/hud.gd, auto-battle look).
const HUD_TRIP_PAD := Vector2(14.0, 6.0)
const HUD_TRIP_H := 38.0
const HUD_TRIP_LEATHER := 4.0
const FONT_HUD_TRIP := 17
const FONT_HUD_BANNER := 40
const FONT_HUD_BOSS := 18
const HUD_BANNER_LEATHER := 7.0
const HUD_BOSS_PLATE_PAD := Vector2(12.0, 6.0)
const HUD_HP := Color("B3352A")  ## HP fill on leather (red, with the number on top)
const HUD_HP_BACK := Color("2A140C")
## Online status pill (client/online/online_account.gd), reference units at 1080p.
const ONLINE_PILL_H := 44.0
const ONLINE_PILL_PAD := 18.0
const ONLINE_DOT := 14.0
const FONT_ONLINE := 20
const ONLINE_OFF := Color("C8372D")  ## dot colours (the word says it too)
const ONLINE_WAIT := Color("E0A83A")
const ONLINE_ON := Color("5FB65A")
## Long names in tiles (client/hub_look.gd fit_lines): shrink to FONT_MIN, then wrap to this many lines, then "…".
const FIT_MAX_LINES := 2
const FIT_LINE_HEIGHT := 1.22  ## line height / font size

const STRINGS_HUB_LOOK := {
	"summary_won": ["ชนะ", "VICTORY"],
	"summary_lost": ["พ่ายแพ้", "DEFEAT"],
	"summary_retreated": ["ถอนทัพ", "RETREATED"],
	"summary_abandoned": ["ออกจากด่าน", "LEFT"],
	"summary_waves": ["ผ่านเวฟ %d / %d", "Waves cleared  %d / %d"],
	"summary_loot": ["ของที่ได้รอบนี้", "Loot this run"],
	"summary_loot_none": ["รอบนี้ไม่ได้ของ", "Nothing was picked up this run."],
	"summary_gold": ["+%d ทอง", "+%d gold"],
	"summary_material": ["%d %s", "%d %s"],
	"summary_more": ["+%d ชิ้น", "+%d more"],
	"summary_tiers": ["%d %s", "%d %s"],
	"summary_safe": ["ของที่เก็บได้อยู่ในคลังแล้ว", "Everything picked up is safe in Storage."],
	"summary_left_lost": ["ของในกระเป๋าหายไป", "The bag's loot was left behind."],
	"summary_back": ["กลับหน้าการ์ด", "Back to Cards"],
	"summary_saving": ["กำลังบันทึกผล…", "Saving the result..."],
	"online_offline": ["ออฟไลน์", "Offline"],
	"online_connecting": ["กำลังเชื่อมต่อ…", "Connecting..."],
	"online_online": ["ออนไลน์", "Online"],
	"online_reconnect": ["ออฟไลน์ · เชื่อมต่อใหม่", "Offline · Reconnect"],  ## boot sign-in failed (Boss 2026-11-13)
	"online_sign_in": ["ออฟไลน์ · เข้าสู่ระบบ", "Offline · Sign in"],  ## the page's sign-in is gone: back to the website
	"online_banner_offline": ["เล่นออฟไลน์อยู่: ยังไม่ได้โหลดตัวละครออนไลน์ของคุณ (ข้อมูลในบัญชียังอยู่ครบ) กดปุ่มเชื่อมต่อใหม่ด้านบน", "Playing offline: your online heroes are not loaded (your account progress is safe). Tap Reconnect above."],
	"online_banner_no_server": ["เกมรุ่นนี้เชื่อมเซิร์ฟเวอร์ไม่ได้: ตัวละครออนไลน์ของคุณยังอยู่ครบในบัญชี กรุณารีเฟรชหน้าภายหลัง", "This game build cannot reach the server: your online heroes are safe in your account. Please reload the page later."],
	"online_reconnect_hint": ["เล่นแบบออฟไลน์อยู่ กดเพื่อเชื่อมต่อบัญชีอีกครั้ง", "Playing offline. Tap to sign in to your account again."],
	"squad_down": ["ล้ม", "DOWN"],
}


const FONT_SQUAD_HUD_PIN := 16  ## the "PIN" tab on a pinned squad card

# Small shared words that used to live in the race table (kept: the boss set lines and the pin badge use them).
## The Build tab (client/build_tab.gd, build system step 3): its own table, read by t() after STRINGS.
const STRINGS_BUILD := {
	# Build tab (client/build_tab.gd): the card's round tree, 4 skills and their runes (build system step 3)
	"tab_build": ["สกิล", "Build"],
	"build_view_tree": ["ต้นไม้", "Tree"],
	"build_view_skills": ["สกิล + รูน", "Skills"],
	"build_points": ["แต้มเหลือ %d / %d", "Points left %d / %d"],
	"build_ink": ["Ink %d / %d", "Ink %d / %d"],
	"build_level": ["เลเวล %d", "Lv %d"],
	"build_reset": ["รีเซ็ต", "Reset"],
	"build_reset_done": ["คืนแต้มต้นไม้ทั้งหมดแล้ว", "All tree points refunded"],
	"build_reset_confirm": ["กดอีกครั้งเพื่อคืนแต้มทั้งหมด", "Tap again to refund every point"],
	"build_allocate": ["ลงแต้ม (%d)", "Allocate (%d)"],
	"build_refund": ["คืนแต้ม", "Refund"],
	"build_fit": ["ทั้งต้น", "Whole"],
	"build_tap_node": ["แตะโหนดเพื่อดูรายละเอียด · ลากเพื่อเลื่อน · สองนิ้ว/ล้อเมาส์เพื่อซูม", "Tap a node for details · drag to move · pinch or scroll to zoom"],
	"build_allocated": ["ลงแต้มแล้ว", "Allocated"],
	"build_cost": ["ต้องใช้ %d แต้ม", "Costs %d points"],
	"build_cost_one": ["ต้องใช้ 1 แต้ม", "Costs 1 point"],
	"build_kind_start": ["จุดเริ่มของการ์ด", "Card start"],
	"build_kind_small": ["โหนดเล็ก", "Small node"],
	"build_kind_travel": ["ทางเดิน", "Path node"],
	"build_kind_notable": ["โหนดเด่น", "Notable"],
	"build_kind_confluence": ["Confluence", "Confluence"],
	"build_kind_keystone": ["คีย์สโตน", "Keystone"],
	"build_kind_socket": ["ช่อง Inkstone", "Inkstone socket"],
	"build_needs_axes": ["ต้องมีแต้มแกน: %s", "Needs axis points: %s"],
	"build_no_alloc_start": ["จุดเริ่มของการ์ดนี้ ได้ฟรีเสมอ", "This card's start: always yours"],
	"build_no_alloc_other_start": ["จุดเริ่มของการ์ดอื่น ผ่านไม่ได้", "Another card's start: a wall"],
	"build_no_alloc_unreachable": ["ไปไม่ถึงจากจุดเริ่มของการ์ดนี้", "Not reachable from this card's start"],
	"build_no_alloc_points": ["แต้มไม่พอ: ต้องใช้ %d เหลือ %d (เลเวลสูงขึ้นได้แต้มเพิ่ม)", "Not enough points: needs %d, %d left (levels give more)"],
	"build_no_refund_disconnects": ["คืนไม่ได้: อีก %d โหนดจะหลุดจากจุดเริ่ม", "Can't refund: %d other nodes would lose their link"],
	"build_no_refund_skill_attr": ["คืนไม่ได้: สกิล %s ต้องใช้ %s %d", "Can't refund: %s needs %s %d"],
	"build_no_refund_rune_attr": ["คืนไม่ได้: รูน %s ต้องใช้ %s %d", "Can't refund: %s needs %s %d"],
	"build_no_refund_extra_rune": ["คืนไม่ได้: ถอดรูนช่องที่ 4 ของ %s ก่อน", "Can't refund: take the 4th rune off %s first"],
	"build_attr_weight": ["Weight", "Weight"],
	"build_attr_wit": ["Wit", "Wit"],
	"build_attr_heart": ["Heart", "Heart"],
	"build_attr_flick": ["Flick", "Flick"],
	"build_slot_empty": ["ว่าง", "Empty"],
	"build_choose_skill": ["เลือกสกิล", "Choose skill"],
	"build_change_skill": ["เปลี่ยน", "Change"],
	"build_remove": ["ถอด", "Remove"],
	"build_preview": ["ดูเอฟเฟกต์", "Preview"],
	"build_choose": ["เลือก", "Choose"],
	"build_pick_element_title": ["เลือกธาตุ: %s", "Pick an element: %s"],
	"build_pick_element_hint": ["โหนดนี้เพิ่มความแรงธาตุ เลือกธาตุหนึ่ง (เปลี่ยนได้เมื่อคืนแต้มหรือรีเซ็ต)", "This node adds element damage. Pick one element (change it by refunding the node or resetting)."],
	"build_element_fire": ["ไฟ", "Fire"],
	"build_element_frost": ["น้ำแข็ง", "Frost"],
	"build_element_storm": ["สายฟ้า", "Storm"],
	"build_element_blight": ["พิษ", "Blight"],
	"build_element_neutral": ["ไร้ธาตุ", "Neutral"],
	"build_element_chosen": ["ธาตุที่เลือก: %s", "Element: %s"],
	"build_element_damage": ["ความแรงธาตุ", "element damage"],
	"build_element_your_pick": ["ธาตุที่เลือก", "your pick"],
	"build_element_pick_first": ["ต้องเลือกธาตุตอนลงแต้ม", "Pick its element when you allocate it"],
	"build_close": ["ปิด", "Close"],
	"build_pick_skill_title": ["เลือกสกิล (ช่อง %d)", "Choose a skill (slot %d)"],
	"build_pick_rune_title": ["รูนของ %s (ช่อง %d)", "Rune for %s (socket %d)"],
	"build_skills_hint": ["แตะสกิลหรือช่องรูน · สกิล 4 ช่อง รูนช่องละ 3", "Tap a skill or a rune socket · 4 skills, 3 runes each"],
	"build_no_skill": ["ยังไม่มีสกิล: ฮีโร่จะตีธรรมดาอย่างเดียว", "No skill yet: the hero only uses basic attacks"],
	"build_socket_locked": ["เปิดที่เลเวล %d", "Opens at Lv %d"],
	"build_needs_weapon": ["ต้องถืออาวุธแบบ %s", "Needs a %s weapon"],
	"build_weapon_mismatch": ["ต้องใช้ %s", "Needs %s"],
	"build_needs_attr": ["ต้องมี %s %d (มี %d)", "Needs %s %d (have %d)"],
	"build_skill_chosen": ["เลือกไว้แล้ว", "Already chosen"],
	"build_skill_full": ["สกิลเต็ม %d ช่อง", "All %d skill slots are full"],
	"build_rune_chosen": ["ใส่ไว้แล้ว", "Already socketed"],
	"build_rune_category": ["มีรูนหมวด %s แล้ว (หมวดละ 1)", "Already has a %s rune (one per type)"],
	"build_rune_sockets": ["ช่องรูนเต็ม (%d)", "No free socket (%d)"],
	"build_rune_kit": ["ต้องถืออาวุธ %s", "Needs a %s weapon"],
	"build_rune_tags": ["ใส่กับสกิลนี้ไม่ได้: ต้องเป็น %s", "Doesn't fit this skill: needs %s"],
	"build_rune_legend": ["Legend: ต้องมี %s %d", "Legend: needs %s %d"],
	"build_rune_ink": ["Ink ไม่พอ: ต้องใช้ %d เหลือ %d", "Not enough Ink: needs %d, %d left"],
	"build_rune_line": ["%s · Ink %d · ขั้น %s", "%s · Ink %d · Tier %s"],
	"build_rune_tier_need": ["ขั้น II: %s 15 · ขั้น III: %s 35 (และเลเวล 12 / 28)", "Tier II: %s 15 · Tier III: %s 35 (and Lv 12 / 28)"],
	"build_rune_legend_need": ["Legend: %s 30 + %s 15", "Legend: %s 30 + %s 15"],
	"build_cat_shape": ["รูปร่าง", "Shape"],
	"build_cat_element": ["ธาตุ", "Element"],
	"build_cat_power": ["พลัง", "Power"],
	"build_cat_tempo": ["จังหวะ", "Tempo"],
	"build_cat_affliction": ["สถานะ", "Affliction"],
	"build_cat_ward": ["ป้องกัน", "Ward"],
	"build_cat_trigger": ["ทริกเกอร์", "Trigger"],
	"build_skill_line": ["คูลดาวน์ %s วิ · %s", "Cooldown %s s · %s"],
	"build_requires_none": ["ทุกอาวุธ", "Any weapon"],
	"build_requires_weapon": ["ปรับตามอาวุธ", "Adapts to the weapon"],
	"build_saved": ["บันทึกบิลด์แล้ว", "Build saved"],
	"err_invalid_build": ["บิลด์นี้ผิดกติกา", "That build breaks a rule"],
	# Stats tab (client/stats_tab.gd, Boss 2026-12-11)
	"tab_stats": ["ค่าสถานะ", "Stats"],
	"stats_hint": ["ค่าสถานะรวมที่การ์ดใบนี้ใช้ในการต่อสู้", "The totals this card fights with"],
	"stats_stat_hp": ["HP", "HP"],
	"stats_stat_atk": ["ATK", "ATK"],
	"stats_stat_matk": ["MATK", "MATK"],
	"stats_stat_def": ["DEF", "DEF"],
	"stats_stat_mdef": ["MDEF", "MDEF"],
	"stats_stat_pen": ["เจาะเกราะ", "PENETRATION"],
	"stats_stat_crit_rate": ["โอกาสคริ", "Crit rate"],
	"stats_stat_crit_damage": ["แรงคริ", "Crit damage"],
	"stats_stat_damage_bonus": ["โบนัสดาเมจ", "Damage bonus"],
	"stats_stat_flat_damage": ["ดาเมจคงที่", "Flat damage"],
	"stats_error_no_card": ["ไม่พบการ์ดใบนี้", "This card is not in the deck"],
	"stats_error_build_does_not_compile": ["บิลด์นี้ใช้ในการต่อสู้ไม่ได้ (การ์ดจะสู้ด้วยท่าพื้นฐาน)", "This build cannot fight (the card fights with basics only)"],
}

const STRINGS_RACE := {
	"set_line": ["%s %d/%d", "%s %d/%d"],
	"set_step": ["%d ชิ้น %s [%s, %s]: %s", "%d pcs %s [%s, %s]: %s"],
	"set_step_on": ["ทำงาน", "on"],
	"set_step_off": ["ไม่ทำงาน", "off"],
	"pin_badge": ["ปักหมุด", "PIN"],  # a pinned squad card (client/card_pin.gd)
}
