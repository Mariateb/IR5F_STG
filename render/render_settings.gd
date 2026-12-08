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
# What the settings do: see SpriteShaders.
# ---------------------------------------------------------------------------

signal changed

# Defaults
const ANTIALIAS := true      # smooth edges on rotated bullets and lasers
const MERGED_CORES := true   # overlapping bullets and lasers merge their white cores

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

# Turns the new look on or off
func set_new_look(on: bool) -> void:
	antialias = on
	merged_cores = on

# Test for the new look
func is_new_look() -> bool:
	return antialias and merged_cores
