extends RefCounted
class_name WaitingVolleys

# ---------------------------------------------------------------------------
# While the scripts run, the volleys they fire wait here, then go to BulletCore
# all at once: a hundred small bursts in one frame are one call instead of a
# hundred. The bullets are the same as if each volley was fired right away, in
# the same slots: whatever looks at the bullets, or changes them, must call
# BulletManager.fire_waiting() first (EclVM does before any instruction that
# isn't in EclVM.KEEPS_WAITING).
# Empty between two frames: not game state.
# ---------------------------------------------------------------------------

const HEAD_SIZE := 8   # x, y, bullets, owner, owner generation, source, source generation, step list

var is_open := false       # do volleys wait? (while the scripts run)
var count := 0             # how many are waiting
var room := 0              # there are at least this many free slots, once they're all fired
var heads := PackedInt32Array()
var angles := PackedInt32Array()
var speeds := PackedInt32Array()
var setups := PackedInt32Array()   # a setup row for each volley

# Adds a volley, false if it has to be fired the usual way
func add(bullets: BulletManager, from: Vector2i, new_angles: PackedInt32Array, new_speeds: PackedInt32Array, cfg: PackedInt32Array, row: int, owner: int, owner_gen: int, source: int, source_gen: int) -> bool:
	if new_angles.is_empty() or bullets.needs_writing(cfg, row):
		return false
	# No room for its steps: the lists are sorted out, which needs every bullet there
	if bullets.step_list_numbers.size() >= bullets.step_list_limit:
		return false
	if room <= 0:   # count them again: some may be free since
		bullets.fire_waiting()
		room = bullets.is_used.count(0)
		if room <= 0:
			return true   # the pool is full: it's lost
	room -= new_angles.size()
	from = from.clamp(-GameBoard.FARTHEST, GameBoard.FARTHEST)
	heads.append_array(PackedInt32Array([from.x, from.y, new_angles.size(), owner, owner_gen, source, source_gen, bullets.find_step_list(cfg, row)]))
	angles.append_array(new_angles)
	speeds.append_array(new_speeds)
	setups.append_array(cfg.slice(row, row + BulletState.CFG_SIZE))
	count += 1
	if cfg[row + BulletState.CFG_SPAWN] > 0:
		bullets.spawn_effects_used = true
	if cfg[row + BulletState.CFG_BOUNCE_EVENT] != 0 or cfg[row + BulletState.CFG_NEAR] > 0:
		bullets.triggers_used = true
	return true

# Forgets them
func clear() -> void:
	count = 0
	heads.clear()
	angles.clear()
	speeds.clear()
	setups.clear()
