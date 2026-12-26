extends Node
class_name MusicPlayer

# ---------------------------------------------------------------------------
# Plays the music the scripts choose (play_music, stop_music; MUS in ECL):
#
#   var music := MusicPlayer.new()
#   add_child(music)
#   ...after stepping the game, every physics frame:
#   music.follow(game.enemies)
#
# It only reads the game state (EnemyState.music), so going back in time
# (rollback) brings back the right track. The tracks: assets/assets.json.
# ---------------------------------------------------------------------------

const BUS := Options.MUSIC
const LATE := 30         # frames: a track that started before that goes on from where it should be
const SILENT := -60.0   # dB a track fades down to before it stops

@export var volume_db := -8.0   # for every track, under the sounds

var playing: AudioStreamPlayer = null   # the current track, null = silence
var track := -1                         # its number (-1 also for the scene's own music)
var serial := 0                         # the last MUS heard (EnemyState.music_serial)
var leaving := []                       # tracks fading out: { player, left, total, from }

func _ready() -> void:
	Options.find_bus(BUS)

# Plays a stream (a scene's own music, before its script chooses one)
func play_stream(stream: AudioStream, db := volume_db) -> void:
	set_loop(stream, true, 0.0)
	start(stream, db)

# Plays what the script chose, and goes on with the fades. One call a frame
func follow(enemies: EnemyManager) -> void:
	if enemies.music_serial != serial:
		serial = enemies.music_serial
		stop(enemies.music_fade)
		track = enemies.music
		var entry := AssetList.entry_of("music", track)
		if not entry.is_empty():
			var stream: AudioStream = load(entry.file)
			if stream == null:
				push_error("MusicPlayer: can't load %s" % entry.file)
			else:
				set_loop(stream, entry.loop, entry.loop_start)
				start(stream, volume_db + entry.volume)
				if enemies.music_time > LATE:   # the stage started at one of its sections
					playing.seek(fposmod(enemies.music_time / 60.0, maxf(stream.get_length(), 0.1)))
	for fading in leaving.duplicate():
		fading.left -= 1
		if fading.left <= 0:
			fading.player.queue_free()
			leaving.erase(fading)
		else:
			fading.player.volume_db = lerpf(SILENT, fading.from, fading.left / float(fading.total))

# Starts a track
func start(stream: AudioStream, db: float) -> void:
	playing = AudioStreamPlayer.new()
	playing.stream = stream
	playing.volume_db = db
	playing.bus = BUS
	add_child(playing)
	playing.play()

# Lets the current track fade out (0 frames: at once)
func stop(frames: int) -> void:
	if playing == null:
		return
	leaving.append({ "player": playing, "left": frames, "total": maxi(frames, 1), "from": playing.volume_db })
	playing = null

# Pauses the music with the game
func set_paused(paused: bool) -> void:
	for child in get_children():
		child.stream_paused = paused

# Makes a stream loop, from a time in seconds (each format has its own way)
static func set_loop(stream: AudioStream, loop: bool, from: float) -> void:
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		stream.loop_begin = int(from * stream.mix_rate)
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	elif "loop" in stream:   # OGG, MP3
		stream.loop = loop
		stream.loop_offset = from
