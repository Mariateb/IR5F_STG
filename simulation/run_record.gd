extends RefCounted
class_name RunRecord

# ---------------------------------------------------------------------------
# What a player did in one game: the score, the spell cards seen and captured,
# the lives lost, the bombs used, the grazes. It only reads the game: call
# follow() after each GameState.step().
#
# It closes when the game ends (game over, or the stage is finished): a card
# still going then was seen, not captured. Only the score goes on, with the
# items still falling. A stage that goes on to another one is the same game.
# ---------------------------------------------------------------------------

var score := 0
var lives_lost := 0
var bombs := 0
var graze := 0
var cards := []            # the cards seen, in order: [name, was it captured]
var is_closed := false
var cut := []              # the ones of cards that close() ended: [card slot, its place in cards]
var continues := 0
var is_stage := true       # false: a card on its own, the stage behind it doesn't end anything
var going := {}            # card slot (one per boss) -> the name of its card

# Notes what the last frame did
func follow(game: GameState) -> void:
	var p := game.player
	score = p.score
	if is_closed:
		return
	lives_lost = p.deaths
	bombs = p.bombs_used
	graze = p.graze
	var ended := game.rules.cards_ended
	for k in range(0, ended.size(), 2):
		end_card(ended[k], ended[k + 1] == 1)
	for card in EnemyState.MAX_CARDS:
		if p.spell_seen[card]:
			going[card] = game.enemies.spell_name[card]
		else:
			end_card(card, false)   # gone with its stage
	if not p.is_playing() or (is_stage and game.enemies.stage_finished()):
		close()

# The game ends here
func close() -> void:
	if is_closed:
		return
	cut.clear()
	for card in going.keys():
		cut.append([card, cards.size()])
		end_card(card, false)
	is_closed = true

# The player continues after a game over. A card that's still there goes on: it's
# only counted once
func resume(game: GameState) -> void:
	is_closed = false
	continues = game.player.continues
	cut.reverse()
	for entry in cut:
		if game.player.spell_seen[entry[0]] and game.enemies.spell_name[entry[0]] == cards[entry[1]][0]:
			cards.remove_at(entry[1])
	cut.clear()

# The player leaves in the middle. The card going on counts if it was already lost
func leave(game: GameState) -> void:
	if is_closed:
		return
	for card in going.keys():
		if not game.player.spell_failed[card]:
			going.erase(card)
	close()

func end_card(card: int, is_captured: bool) -> void:
	if going.has(card):
		cards.append([going[card], is_captured])
		going.erase(card)

func count_captured() -> int:
	return cards.filter(func(c): return c[1]).size()
