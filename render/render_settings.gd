extends RefCounted
class_name RenderSettings

# ---------------------------------------------------------------------------
# How bullets and lasers are drawn. One shared instance (RenderSettings.shared)
# for every field on screen: changing a setting applies to all of them at
# once, on the next frame (the renderers listen to `changed`).
#
#   RenderSettings.shared.antialias = false
#   RenderSettings.shared.set_new_look(false)   # both off: the old look
#
# What these two do: see SpriteShaders.
#
# The effects that are only there to look good have a switch each. The player
# chooses how many there are (Options): set_effects(Effects.FEW).
# ---------------------------------------------------------------------------

signal changed

# Defaults
const ANTIALIAS := true      # smooth edges on rotated bullets and lasers
const MERGED_CORES := true   # overlapping bullets and lasers merge their white cores

# The effects, when the player wants all of them. FEW: the ones without "(ALL)"
enum Effects { ALL, FEW, NONE }
const BOSS_CIRCLE := true    # the magic circle behind a boss (BossEffects)
const CARD_TEXT := true      # the ring of text when a card starts (BossEffects)
const NAME_RIBBON := true    # behind a card's name (GameScreen), a dark strip without it
const BOSS_RIPPLES := true   # (ALL) the background moves around a boss (BackgroundEffects)
const FIRED_PUFFS := true    # (ALL) a small light where bullets are fired (EffectsRenderer)
const LASER_GLOW := true     # (ALL) a soft light around the lasers (LaserGlow)
const BULLET_GLOW := true    # (ALL) a soft light around the bullets (BulletGlow)...
const BULLET_EDGE := true    # (ALL) ...and a dark edge behind them, so they stand out
const FULL_WEATHER := true   # (ALL) all of the rain, snow, mist... of a stage, half of it without (WeatherRenderer)
const SMOOTH_BACKGROUND := true   # (ALL) smooth edges on the walls, pillars... of the 3D background (SceneryRenderer)
const PLAYER_TRAIL := false  # (ALL) images behind the player when it moves fast (FieldRenderer)

# How strong what's around the bullets is
const BULLET_GLOW_STRENGTH := 0.6   # of the light, added to what's behind
const BULLET_EDGE_STRENGTH := 0.8   # of the dark edge: 1 is black

# Settings shared by every field
static var shared := RenderSettings.new()

var antialias := ANTIALIAS:
	set(value):
		antialias = value
		changed.emit()

var merged_cores := MERGED_CORES:
	set(value):
		merged_cores = value
		changed.emit()

var boss_circle := BOSS_CIRCLE
var card_text := CARD_TEXT
var name_ribbon := NAME_RIBBON
var boss_ripples := BOSS_RIPPLES
var fired_puffs := FIRED_PUFFS
var laser_glow := LASER_GLOW
var bullet_glow := BULLET_GLOW
var bullet_edge := BULLET_EDGE
var full_weather := FULL_WEATHER
var smooth_background := SMOOTH_BACKGROUND
var player_trail := PLAYER_TRAIL

# How many effects there are
func set_effects(level: Effects) -> void:
	boss_circle = BOSS_CIRCLE and level != Effects.NONE
	card_text = CARD_TEXT and level != Effects.NONE
	name_ribbon = NAME_RIBBON and level != Effects.NONE
	boss_ripples = BOSS_RIPPLES and level == Effects.ALL
	fired_puffs = FIRED_PUFFS and level == Effects.ALL
	laser_glow = LASER_GLOW and level == Effects.ALL
	bullet_glow = BULLET_GLOW and level == Effects.ALL
	bullet_edge = BULLET_EDGE and level == Effects.ALL
	full_weather = FULL_WEATHER and level == Effects.ALL
	smooth_background = SMOOTH_BACKGROUND and level == Effects.ALL
	player_trail = PLAYER_TRAIL and level == Effects.ALL

# Turns the new look on or off
func set_new_look(on: bool) -> void:
	antialias = on
	merged_cores = on

# Test for the new look
func is_new_look() -> bool:
	return antialias and merged_cores
