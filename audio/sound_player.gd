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
#   sfx.play(game.enemies.sounds, game.enemies.sound_settings)
#
# Volume, pitch and speed (play_sound(Sound.CHARGE, pitch=1.5x)): a sound is
# played faster or slower, which moves its pitch too, then a pitch shift on an
# audio bus of its own (PITCH_BUSES) moves it to where it was asked. A sound
# whose pitch and speed are the same doesn't need one: only that way is it
# exactly the file. The shift is a bit late (PITCH_FFT) and blurs sharp sounds
#
# Rollback: when replaying frames after a restore(), don't call play() for
# them (they were heard already); only for the frame you show.
#
# Your own sounds (or another file for one of these): one line in
# assets/assets.json (AssetList). Adding a built-in one:
#   1. its name in ECLNames.Sounds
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
const BUS := Options.SOUNDS
const PITCH_BUSES := 8    # how many different shifts can be heard at once; one more takes the oldest's
const PITCH_BUS_NAME := "SfxPitch%d"
const PITCH_FFT := AudioEffectPitchShift.FFT_SIZE_1024   # bigger = cleaner low sounds, but later
const PITCH_OVERSAMPLING := 8                             # more = smoother, and more work

var volume_db := VOLUME_DB:
	set(value):
		volume_db = value
		for voice in started:
			voice.volume_db = own_volume[voice] + value
var streams: Array[AudioStream] = []
var voices := []          # per sound: its AudioStreamPlayers, made when needed, VOICES at most
var started := {}         # AudioStreamPlayer -> the frame it last started
var own_volume := {}      # AudioStreamPlayer -> its volume in dB, without volume_db
var bus_shift := []       # per pitch bus: its shift, 0 = not used yet
var bus_started := []     # and the frame a sound last started on it
var last_played := PackedInt32Array()   # frame each sound last started
var frame := 0

# Loads the sounds
func _ready() -> void:
	Options.find_bus(BUS)   # before the pitch buses: a bus only sends to one before it
	if FILES.size() != ECLNames.Sounds.size():
		push_error("SoundPlayer: FILES has %d entries, ECLNames.Sounds %d" % [FILES.size(), ECLNames.Sounds.size()])
	for sound in AssetList.sounds.size():
		var entry := file_of(sound)
		var stream: AudioStream = load(entry[0]) if ResourceLoader.exists(entry[0]) else null
		if stream == null:
			push_error("SoundPlayer: can't load %s" % entry[0])
		streams.append(stream)
		voices.append([])
		last_played.append(-MIN_GAP)
	bus_shift.resize(PITCH_BUSES)
	bus_shift.fill(0.0)
	bus_started.resize(PITCH_BUSES)
	bus_started.fill(-1)

# The file and volume of a sound: the project's own (assets.json), or the built-in one
static func file_of(sound: int) -> Array:
	var own := AssetList.entry_of("sounds", sound)
	return FILES[sound] if own.is_empty() else [own.file, own.volume]

# Pauses the sounds
func set_paused(paused: bool) -> void:
	for voice in started:
		voice.stream_paused = paused

# Plays this frame's sounds. settings: volume, pitch, speed of each (none = as they are)
func play(sounds: PackedInt32Array, settings := PackedInt32Array()) -> void:
	frame += 1
	for k in sounds.size():
		var s := sounds[k]
		if s >= streams.size() or streams[s] == null:
			continue
		if frame - last_played[s] < MIN_GAP:
			continue
		var at := k * EnemyState.SOUND_SETTINGS
		var has_settings := at < settings.size()
		var volume := settings[at] / float(EnemyState.NORMAL_SOUND) if has_settings else 1.0
		if volume <= 0.0:
			continue
		last_played[s] = frame
		make_ready(s, volume, settings[at + 1] / float(EnemyState.NORMAL_SOUND) if has_settings else 1.0,
				settings[at + 2] / float(EnemyState.NORMAL_SOUND) if has_settings else 1.0).play()

# A player set for a sound, to play() (1 = as it is)
func make_ready(sound: int, volume: float, pitch: float, speed: float) -> AudioStreamPlayer:
	var voice := free_voice(sound)
	own_volume[voice] = file_of(sound)[1] + linear_to_db(volume)
	started[voice] = frame
	voice.volume_db = own_volume[voice] + volume_db
	voice.pitch_scale = speed
	voice.bus = BUS if is_equal_approx(pitch, speed) else pitch_bus(pitch / speed)
	return voice

# A player for a sound: a silent one, a new one, or the one that started first
func free_voice(sound: int) -> AudioStreamPlayer:
	var oldest: AudioStreamPlayer = null
	for voice: AudioStreamPlayer in voices[sound]:
		if not voice.playing:
			return voice
		if oldest == null or started[voice] < started[oldest]:
			oldest = voice
	if voices[sound].size() >= VOICES:
		return oldest
	var made := AudioStreamPlayer.new()
	made.stream = streams[sound]
	add_child(made)
	voices[sound].append(made)
	return made

# A bus that shifts the pitch: one that does already, or the one unused for the longest
func pitch_bus(shift: float) -> StringName:
	var index := 0
	for k in PITCH_BUSES:
		if is_equal_approx(bus_shift[k], shift):
			index = k
			break
		if bus_started[k] < bus_started[index]:
			index = k
	var bus_name := PITCH_BUS_NAME % index
	var bus := AudioServer.get_bus_index(bus_name)
	if bus == -1:   # they stay for the next SoundPlayer
		bus = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, bus_name)
		AudioServer.set_bus_send(bus, BUS)
		var effect := AudioEffectPitchShift.new()
		effect.fft_size = PITCH_FFT
		effect.oversampling = PITCH_OVERSAMPLING
		AudioServer.add_bus_effect(bus, effect)
	AudioServer.get_bus_effect(bus, 0).pitch_scale = shift
	bus_shift[index] = shift
	bus_started[index] = frame
	return bus_name
