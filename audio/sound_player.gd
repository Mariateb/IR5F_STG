extends Node
class_name SoundPlayer

# ---------------------------------------------------------------------------
# Plays the sounds the scripts asked for (SFX). The simulation only lists
# them (EnemyManager.sounds, rebuilt every step); this node plays them, so
# sound never affects the game.
#
#   var sfx := SoundPlayer.new()
#   add_child(sfx)
#   ...every frame, after game.step():
#   sfx.play(game.enemies.sounds)
#
# Rollback: when replaying frames after a restore(), don't call play() for
# them (they were heard already); only for the frame you show.
#
# Your own sounds (or another file for one of these): one line in
# assets/assets.json (AssetList). Adding a built-in one:
#   1. its name in ECLParser.Sounds
#   2. its line in FILES below (same order)
# ---------------------------------------------------------------------------

# Sound files and volumes
const FILES := [
	["res://assets/sfx/attack_dark.wav", 0.0],      # ATTACK_DARK
	["res://assets/sfx/attack_mid.wav", 0.0],       # ATTACK_MID
	["res://assets/sfx/attack_bright.wav", 0.0],    # ATTACK_BRIGHT
	["res://assets/sfx/laser_long.wav", 0.0],       # LASER_LONG
	["res://assets/sfx/laser_short.wav", 0.0],      # LASER_SHORT
	["res://assets/sfx/charge.wav", 0.0],           # CHARGE
	["res://assets/sfx/twinkle.wav", 0.0],          # TWINKLE
	["res://assets/sfx/twinkle_sweep.wav", 0.0],    # TWINKLE_SWEEP
	["res://assets/sfx/twinkle_short.wav", 0.0],    # TWINKLE_SHORT
	["res://assets/sfx/spell_card.wav", 0.0],       # SPELL_CARD
	["res://assets/sfx/defeated.wav", 0.0],         # DEFEATED
	["res://assets/sfx/dead.wav", 0.0],             # DEAD
	["res://assets/sfx/one_up.wav", 0.0],           # ONE_UP
	["res://assets/sfx/bonus.wav", 0.0],            # BONUS
	["res://assets/sfx/bonus_2.wav", 0.0],          # BONUS_2
	["res://assets/sfx/caution.wav", 0.0],          # CAUTION
	["res://assets/sfx/horn.wav", 0.0],             # HORN
	["res://assets/sfx/energy.wav", 0.0],           # ENERGY
	["res://assets/sfx/graze.wav", 0.0],            # GRAZE
	["res://assets/sfx/item.wav", 0.0],             # ITEM
	["res://assets/sfx/player_shot.wav", -12.0],    # PLAYER_SHOT (quieter: it plays all the time)
	["res://assets/sfx/damage.wav", -12.0],         # DAMAGE (quieter: it plays all the time)
	["res://assets/sfx/power_up.wav", 0.0],         # POWER_UP
	["res://assets/sfx/time_stop.wav", 0.0],        # TIME_STOP
]
const VOLUME_DB := -4.0   # all sound effects (a settings menu can change `volume_db`)
const VOICES := 3         # how many copies of one sound can overlap
const MIN_GAP := 4        # frames before the same sound can start again (stops a busy card from machine-gunning it)
const BUS := &"Master"

var volume_db := VOLUME_DB:
	set(value):
		volume_db = value
		for k in players.size():
			players[k].volume_db = file_of(k)[1] + value
var players: Array[AudioStreamPlayer] = []
var last_played := PackedInt32Array()   # frame each sound last started
var frame := 0

# Makes one player per sound
func _ready() -> void:
	if FILES.size() != ECLParser.Sounds.size():
		push_error("SoundPlayer: FILES has %d entries, ECLParser.Sounds %d" % [FILES.size(), ECLParser.Sounds.size()])
	for sound in AssetList.sounds.size():
		var entry := file_of(sound)
		var p := AudioStreamPlayer.new()
		p.stream = load(entry[0]) if ResourceLoader.exists(entry[0]) else null
		if p.stream == null:
			push_error("SoundPlayer: can't load %s" % entry[0])
		p.volume_db = entry[1] + volume_db
		p.max_polyphony = VOICES
		p.bus = BUS
		add_child(p)
		players.append(p)
		last_played.append(-MIN_GAP)

# The file and volume of a sound: the project's own (assets.json), or the built-in one
static func file_of(sound: int) -> Array:
	var own := AssetList.entry_of("sounds", sound)
	return FILES[sound] if own.is_empty() else [own.file, own.volume]

# Pauses the sounds
func set_paused(paused: bool) -> void:
	for p in players:
		p.stream_paused = paused

# Plays this frame's sounds
func play(sounds: PackedInt32Array) -> void:
	frame += 1
	for s in sounds:
		if s >= players.size() or players[s].stream == null:
			continue
		if frame - last_played[s] < MIN_GAP:
			continue
		last_played[s] = frame
		players[s].play()
