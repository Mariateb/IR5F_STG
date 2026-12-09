extends RefCounted
class_name PlayerInput

# Reads one player's held buttons as PlayerState.IN_* bits (what GameState.step
# takes). prefix: "p1_" for player 1's actions (Project Settings > Input Map):
# up down left right shoot focus bomb charge. Missing actions count as released.

const ACTIONS := [
	["up", PlayerState.IN_UP], ["down", PlayerState.IN_DOWN],
	["left", PlayerState.IN_LEFT], ["right", PlayerState.IN_RIGHT],
	["shoot", PlayerState.IN_SHOT], ["focus", PlayerState.IN_FOCUS],
	["bomb", PlayerState.IN_BOMB], ["charge", PlayerState.IN_CHARGE],
]

# Reads a player's buttons as an int
static func read(prefix: String) -> int:
	var input := 0
	for pair in ACTIONS:
		var action: String = prefix + pair[0]
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			input |= pair[1]
	return input
