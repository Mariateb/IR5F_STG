extends RefCounted
class_name ECLNames

# ---------------------------------------------------------------------------
# Names usable as arguments
# Bullet types must stay in the same order as the sprite sheet rows:
# the 16x16 ones (bullet_16.png), then the 32x32 ones (bullet_32.png, from
# BIG_ORB), then the 64x64 ones (bullet_64.png, from HUGE_ORB).
# Colors follow the sheets' column order (the same on both sheets).
# Every name must be unique across all these tables.
# ---------------------------------------------------------------------------

# Names usable in scripts (same order as the sheets)
enum BulletTypes {
	CRYSTAL, GEMSTONE, LASER, ARROWHEAD, RING, ORB, RICE, INVERTED_RICE, SMALL_ORB, OFUDA, KUNAI, BULLET, STAR,
	DART, COIN, FLASH,
	BIG_ORB, BUTTERFLY, KNIFE, YIN_YANG, ARROW, HEART, BIG_RICE, QUAVER, REST, BIG_STAR, BIG_FLASH,
	HUGE_ORB, HUGE_FLASH, HUGE_YIN_YANG, HUGE_INVERTED_ORB,
}
enum BulletColors { PINK, TEAL, RED, BLUE, YELLOW, GREEN, WHITE, CYAN, ORANGE, PURPLE }
enum Easing {
	LINEAR, IN, OUT, IN_OUT,
	IN_CUBIC, OUT_CUBIC, IN_OUT_CUBIC,
	IN_SINE, OUT_SINE, IN_OUT_SINE,
	IN_BACK, OUT_BACK,
	SMOOTH,
}
enum Rotation { NONE, FIXED, AIMED, SPIN, SPIN_R }
enum Walls { LEFT = 1, RIGHT = 2, SIDES = 3, TOP = 4, BOTTOM = 8, TOP_BOTTOM = 12, ALL = 15 }
enum WallModes { BOUNCE = 1, WRAP = 2, BOUNCE_EDGE = 3 }   # (BulletState.WallMode)
enum Steps { HOLD, ACCEL, CURVE, SPEED, TURN, ANGLE, AIM, LOOK, EMIT, POP, HOME, SIZE, FADE, FOLLOW, GHOST }
enum Targets { LASERS, BULLETS }
# Where bullets spawned on a curve fly (SPC), ANGLE added to it
enum CurveDirections { ACROSS, ALONG, OUTWARD, EXPAND, PARALLEL, AT_PLAYER }
enum Reactions { REFLECT, BURST }
enum Screen { DARK, ROTATE, FLIP_X, FLIP_Y, SHAKE }
# Where an enemy's health bar is (EHB)
enum HealthBars { BAR_HIDDEN, BAR_TOP, BAR_AROUND, BAR_ABOVE }
# How it shows where the next attacks start (EHB)
enum BarStyles { BAR_COLORS, BAR_NOTCHES }
# When a team of bosses goes to its next attacks (ETB): once all of them are down, or one
enum TeamRules { ALL_DOWN, ONE_DOWN }
# Spell cards (CTY)
enum CardTypes { REGULAR, TIMEOUT, LAST_WORD, FINAL }
# What an effect is on (SLE), and the effects
enum Layers { LAYER_BACKGROUND, LAYER_LASERS, LAYER_SHOTS, LAYER_ENEMIES, LAYER_PLAYER, LAYER_BULLETS, LAYER_EVERYTHING }
enum LayerFx { FX_BLUR, FX_PIXELATE, FX_WAVE, FX_HUE, FX_SATURATION, FX_BRIGHTNESS, FX_OPACITY }
# What PRL changes: the rules (PlayerState.rule), then what the player has
enum Rules { CAN_BOMB, CAN_SHOOT, CAN_FOCUS, GRAZE_POINTS, COLLECT_LINE, DEATH_POWER_LOSS, SET_LIVES, SET_BOMBS, SET_POWER, SET_SCORE }
enum PlayerEvents { PLAYER_HIT, PLAYER_BOMB, PLAYER_GRAZE, PLAYER_BOUNCE }   # EPL
# Spawn effect lengths for BSP, in frames (any number works too)
enum SpawnEffects { FAST = 8, NORMAL = 16, SLOW = 32 }
# Sound effects (SFX): their files are listed in SoundPlayer.FILES, same order
enum Sounds {
	ATTACK_DARK, ATTACK_MID, ATTACK_BRIGHT,
	LASER_LONG, LASER_SHORT,
	CHARGE,
	TWINKLE, TWINKLE_SWEEP, TWINKLE_SHORT,
	SPELL_CARD, DEFEATED, DEAD, ONE_UP,
	BONUS, BONUS_2,
	CAUTION, HORN, ENERGY,
	GRAZE, ITEM, PLAYER_SHOT, DAMAGE, POWER_UP, TIME_STOP,   # played by the player's rules; scripts can use them too
}
# Stage background (G commands). The art of each name: SceneryCatalog, same order.
enum Sides { FLOOR, CEILING, LEFT_WALL, RIGHT_WALL, WALLS, ALL_SIDES }
# Settings of a plane (GPS), in SceneryPlanes.SETTINGS order
enum PlaneSettings { PLANE_POSITION, PLANE_ANGLE, PLANE_WIDTH, PLANE_SIZE, PLANE_OPACITY, PLANE_TINT, PLANE_SCROLL, PLANE_GLOW }
# Settings of an object, a box, a row or a scatter (GDS), in SceneryObjects.SETTINGS order
enum ObjectSettings { OBJECT_POSITION, OBJECT_SIZE, OBJECT_ANGLE, OBJECT_FACING, OBJECT_OPACITY, OBJECT_TINT, OBJECT_GLOW, OBJECT_SPEED }
# Effects in the 3D background (GEF), in SceneryWeather.KINDS order, and their settings (GES)
enum Weather { MIST, RAIN, SNOW, PETALS, FIREFLIES }
enum WeatherSettings { WEATHER_AMOUNT, WEATHER_HEIGHT, WEATHER_WIND, WEATHER_TINT }
enum Surfaces { STONE_FLOOR, WOOD_FLOOR, BRICK_WALL, SHOJI_WALL, BEAM_CEILING, STARS, WATER }
enum Images { CITY_NIGHT, DAWN_PEAKS }
enum Props { PILLAR, LANTERN, ICE_SHARD, CLOUD }
enum SpellBacks { SIGIL, STARFIELD }
enum SceneryOff { CORRIDOR = 1000, OFF = 1000 }   # GIM CORRIDOR, GSC OFF (-1 works too)
# Background effects (GFX), same order as SceneryState's FX_ params
enum Effects { BLUR, GLOW, GLOW_LEVEL, GLOW_SIZE, SATURATION, CONTRAST, VIGNETTE, VIGNETTE_SIZE, WOBBLE, WOBBLE_SPEED, HAZE, HAZE_SPEED }

const NAME_TABLES := [BulletTypes, BulletColors, Easing, Rotation, Walls, WallModes, Steps, Targets, CurveDirections, Reactions, Screen, HealthBars, BarStyles, TeamRules, CardTypes, PlayerEvents, Rules, Layers, LayerFx, SpawnEffects, Sounds, Sides, PlaneSettings, ObjectSettings, Weather, WeatherSettings, Surfaces, Images, Props, SpellBacks, SceneryOff, Effects]

# 4-letter names used for a while, only for a helpful error message
const RENAMED := { "MOVE": "MOV", "MRND": "MRN", "MBND": "MBD", "MVEL": "MVS", "MTRN": "MVT", "MORB": "MVC", "MPAR": "MVP", "JUMP": "JMP", "CALL": "CAL", "RETN": "RET", "LOOP": "REP", "LEND": "END", "TNEW": "TGO", "TEND": "TEN", "TKIL": "TKA", "BLOK": "BST", "BHIT": "BHB", "BOFF": "BOF", "BDEL": "BDL", "BACC": "BAC", "BCRV": "BCV", "BGRV": "BGR", "BWAL": "BWL", "BRND": "BRN", "BSTP": "BSQ", "BRST": "BRS", "BGRP": "BGP", "BEVT": "BEV", "BORB": "BOR", "BSIZ": "BSZ", "BALP": "BAL", "BRCT": "BRC", "SONE": "SPA", "SRNG": "SPR", "SFAN": "SPF", "SLAY": "SPL", "LFIX": "LFX", "LSHT": "LSH", "LCRV": "LCV", "XCLR": "XCL", "XFRZ": "XFZ", "XSET": "XSQ", "ESPN": "ENM", "EDEL": "EDL", "VSET": "SET", "SPEL": "CRD", "SEND": "CEN", "SCRN": "SCR", "WAIT": "PAU", "INVRICE": "INVERTED_RICE" }
