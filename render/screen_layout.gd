extends RefCounted
class_name ScreenLayout

# ---------------------------------------------------------------------------
# Where things go on the game screen (pixels of the base resolution).
#
# A standard single-player Touhou screen, 640 x 480: the 384 x 448 playing
# field at 32,16, the information panel on its right.
#   640 = 32 + 384 + 16 + 192 + 16        480 = 16 + 448 + 16
#
#   +--------------------------------+
#   |   +--------------+  +-------+  |
#   |   |              |  | panel |  |
#   |   |    field     |  |       |  |
#   |   |              |  |-------|  |
#   |   |              |  |  box  |  |
#   |   +--------------+  +-------+  |
#   +--------------------------------+
#
# The screen art (FRAME) is drawn behind everything; the field covers its
# hole in it. Draw it at 640 x 480 keeping these rectangles.
# ---------------------------------------------------------------------------

const SCREEN_SIZE := Vector2i(640, 480)
@warning_ignore("integer_division")
const FIELD_SIZE := Vector2i(GameBoard.FIELD_WIDTH / GameBoard.UNIT, GameBoard.FIELD_HEIGHT / GameBoard.UNIT)   # the simulation's field, in px
const FIELD_POS := Vector2i(32, 16)
# The information panel: hi score, score, lives, bombs, power, graze
const PANEL := Rect2i(432, 16, 192, 448)
# The box under the panel's rows, for logo / character art. The test scenes
# write their debug text in it
const INFO_BOX := Rect2i(432, 216, 192, 248)
# The whole-screen art under the field and the panel
const FRAME := "res://assets/ui/screen.png"

# Field rectangle
static func field_rect() -> Rect2i:
	return Rect2i(FIELD_POS, FIELD_SIZE)

# Panel rectangle
static func panel_rect() -> Rect2i:
	return PANEL

# Box under the panel
static func info_box() -> Rect2i:
	return INFO_BOX
