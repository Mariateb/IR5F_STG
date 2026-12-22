extends RefCounted
class_name GameBoard

# ---------------------------------------------------------------------------
# The simulation's units and limits, shared by every part (and by BulletCore
# through BulletManager.CORE_CONSTANTS). Changing one changes every game:
# replays and golden files recorded before no longer match.
# ---------------------------------------------------------------------------

# Unit size for positions (256 units = 1 px)
const UNIT: int = 256
# 181/256 approximates 1/root2 for diagonal movement
const DIAGONAL_MUL: int = 181

# Unit size for angles (4096 = 1 full circle), 0 = right, 1024 = down
const ANGLE_UNIT: int = 4096
const ANGLE_MASK: int = ANGLE_UNIT - 1
@warning_ignore("integer_division")
const QUARTER_TURN: int = ANGLE_UNIT / 4

# Trig tables return values scaled by 65536 to avoid floats
const TRIG_SCALE: int = 65536

# Pool sizes. The bullet pool sets most of a snapshot's size (GameState)
const MAX_BULLETS: int = 16384
const MAX_ENEMIES: int = 100

const FIELD_WIDTH: int = 384 * UNIT
const FIELD_HEIGHT: int = 448 * UNIT

# Bullets this far outside the field are removed
const DESPAWN_MARGIN: int = 64 * UNIT
# A script can compute any number: nothing is fired from farther than this, and
# no laser is longer. (Near the 32-bit limit, positions come around to the other
# side, and BulletCore and GDScript would not agree on what touches what)
const FARTHEST := Vector2i(1 << 24, 1 << 24)   # 65536 px
const LONGEST_LASER: int = 1 << 20             # 4096 px
