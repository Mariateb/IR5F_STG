class_name Ghosts

# ---------------------------------------------------------------------------
# Ghost bullets and lasers: see-through, they can't hit, be grazed or be shot
# down, but do everything else as usual.
#
# It's one number per bullet, where the length of its spawn effect goes
# (BulletState.spawn_frames), and per laser (LaserState.ghost):
#   under GHOST   the spawn effect (BSP), 0 = none
#   GHOST         a ghost, or becoming one: harmless from the start
#   SOLID         was a ghost, and becomes solid: harmless until it's done
# plus how long the change takes (LENGTH) and the age at which it's done (AGE).
# The same in bullet_core.cpp.
# ---------------------------------------------------------------------------

const GHOST := 1 << 29
const SOLID := 1 << 30
const AGE := (1 << 20) - 1
const LENGTH_SHIFT := 20
const LONGEST := 511        # frames: the longest change
const OPACITY := 102        # of 256: what's seen of a ghost

# Test for a bullet or a laser that can hit
static func can_hit(age: int, value: int) -> bool:
	if value < GHOST:
		return age >= value
	return value >= SOLID and age >= value & AGE

# How much of a ghost it is now, from 0 (solid) to 256
@warning_ignore("integer_division")
static func share(age: int, value: int) -> int:
	if value < GHOST:
		return 0
	var length := (value >> LENGTH_SHIFT) & LONGEST
	var left := 256 * clampi((value & AGE) - age, 0, length) / length if length > 0 else 0
	return left if value >= SOLID else 256 - left

# How solid it's drawn, of 256
@warning_ignore("integer_division")
static func opacity(age: int, value: int) -> int:
	return 256 - (256 - OPACITY) * share(age, value) / 256

# The number of one that becomes a ghost, or solid again, over some frames.
# In the middle of the opposite change, it goes back from where it is
@warning_ignore("integer_division")
static func change(age: int, value: int, on: bool, frames: int) -> int:
	if on == (value >= GHOST and value < SOLID) or (not on and value < GHOST):
		return value   # it already is
	frames = clampi(frames, 0, LONGEST)
	var left := frames
	var length := (value >> LENGTH_SHIFT) & LONGEST
	if value >= GHOST and length > 0:
		left = frames * (length - clampi((value & AGE) - age, 0, length)) / length
	return (GHOST if on else SOLID) | frames << LENGTH_SHIFT | mini(age + left, AGE)
