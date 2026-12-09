extends RefCounted
class_name UiFont

# ---------------------------------------------------------------------------
# The engine's text font: Departure Mono by Helena Zhang (SIL Open Font
# License 1.1, assets/fonts/DepartureMono-LICENSE.txt: keep it with the font).
#
# A pixel font on an 11 px grid: give it sizes in steps of 11 (SMALL, LARGE,
# HUGE). The game is drawn at the window's resolution (1.5x by default), off
# that grid, so the font is rendered as a multichannel signed distance field:
# the pixel shapes stay crisp at any scale instead of going blurry
#
#   draw_string(UiFont.font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.SMALL)
#   dialogue_font(), DIALOGUE: the speech bubbles' (Touhou Biolinum, from Linux
#   Biolinum by Philipp H. Poll, GPL / OFL, assets/fonts/THBiolinum-LICENSE.txt)
#   label.add_theme_font_override("font", UiFont.font())
# ---------------------------------------------------------------------------

const PATH := "res://assets/fonts/DepartureMono-Regular.otf"
const SMALL := 11
const LARGE := 22
const HUGE := 33
const DIALOGUE_PATH := "res://assets/fonts/THBiolinum.otf"
const DIALOGUE := 15   # not a pixel font: any size works
const MSDF_RANGE := 16   # px; at least twice the thickest outline drawn (6)
const MSDF_SIZE := 48    # px the glyphs are stored at

static var _font: FontFile
static var _dialogue_font: FontFile

# The font of the speech bubbles (the other one if the file is missing)
static func dialogue_font() -> Font:
	if _dialogue_font == null:
		_dialogue_font = load(DIALOGUE_PATH) as FontFile if ResourceLoader.exists(DIALOGUE_PATH) else null
		if _dialogue_font == null:
			push_error("UiFont: cannot load %s" % DIALOGUE_PATH)
			return font()
	return _dialogue_font

# The font, set up on first use (Godot's default font if the file is missing)
static func font() -> Font:
	if _font == null:
		_font = load(PATH) as FontFile if ResourceLoader.exists(PATH) else null
		if _font == null:
			push_error("UiFont: cannot load %s, using Godot's default font" % PATH)
			return ThemeDB.fallback_font
		_font.multichannel_signed_distance_field = true
		_font.msdf_pixel_range = MSDF_RANGE
		_font.msdf_size = MSDF_SIZE
		_font.hinting = TextServer.HINTING_NONE
		_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_font.generate_mipmaps = true
	return _font
