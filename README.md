# IR5F_STG

A danmaku (bullet hell) engine for Godot, in the style of the Touhou Project
games, with its own scripting language: `.ir5f`. Spell cards, enemies,
bosses, whole stages, the player's shots and bombs are all written as
scripts, and the engine plays them.

```
class Orb : Bullet {
    shape = Shape.ORB;
    color = Color.BLUE;
}

class TestSign : SpellCard {
    name = 'Test Sign "Test"';
    time = 30s;

    void main() {
        forever {
            Orb.fire_ring(12, start_angle=random_angle(), speed=1.5px);
            wait(30f);
        }
    }
}
```

> This is an unofficial fan work of the Touhou Project. Touhou Project and its
> characters belong to Team Shanghai Alice (ZUN). Nothing here comes from the
> official games.

## What it has

- **A scripting language** made for patterns: classes for bullets, enemies,
  attacks, bosses and stages; units (`2px`, `30f`, `90deg`, `1.5s`); waiting
  and doing several things at once; patterns, curves, lasers, dialogues,
  timelines, rhythm, maps bigger than the screen, and packs to share your own.
  With abstract classes, interfaces, and warnings about likely mistakes.
- **Boss fights**: spell cards, health bars, and teams of two or three bosses
  who fight side by side or share one attack.
- **A deterministic simulation**: whole numbers only, so the same inputs
  always give the same game, bit for bit. Ready for rollback.
- **Replays**: a stage or a card saved in a small file, to watch again or share.
- **Fast bullets**: thousands at once, simulated in C++ (BulletCore, a
  GDExtension) with the same results as its GDScript twin.
- **Tools**: a card tester that reloads a script as you save it, compile
  errors shown over the field, colors and hover help in the Godot script
  editor and in VS Code, and a test suite.

## Requirements

- **Godot 4.8** (the standard build, not .NET). The project uses the
  Compatibility renderer.
- **Windows** (x86_64). BulletCore is only built for Windows.

## Getting started

1. Open `project.godot` in Godot.
2. Run the project (F5): a menu (`scenes/menu.tscn`) lets you choose between
   three lists, with the arrows and Z or Enter; X goes back. A new file shows up
   in them by itself.
   - Stages: every stage in `ecl/stages/` and in the packs. A page then asks for
     the difficulty, the character and the shot type, and remembers them
     (`settings.json`, in the game's user folder). A stage with sections
     (`section("boss")`) can also start from one of them, to practise it.
   - Spells: every card in `ecl/cards/` and in the packs, played in the spell
     test (`scenes/spell_test.tscn`). F1 shows its keys; F4 reloads the card
     from disk after you save it.
   - Replays: the games you saved, the last one first.
   The spell test can also be opened and run on its own (F6). So can the stage
   player (`scenes/stage_player.tscn`): it then plays the stage set by
   `stage_path` in the inspector, from its `start_section` if there's one.

Controls (the options change them): arrows to move, Z to shoot, Shift to focus, X
to bomb, F to pause (or Esc in the stage player). A paused stage shows a list: go
on, play it again (with your edits to its files), save a replay, the options, go
back to the menu. R, S and Q play it again, save and quit too, also once the stage
is over: a screen then says how it went (score, cards captured, lives lost, bombs,
graze), with the same list. In the spell test, Esc goes back to the menu.

### Options

In the menu, and while a stage is paused: the volume of the music and of the
sounds, the size of the window, how many effects there are (all, few, none: those
that are only there to look good), the keys, and the buttons of a gamepad (it works
without setting anything: the stick or the d-pad, A to shoot, B to bomb, RB to
focus, Start to pause). They're kept in `settings.json`, in the game's user folder.

### Continue

After a game over, "Continue" goes on from where you were, with new lives and
bombs and full power, 3 times at most in a game (`MAX_CONTINUES` in
`simulation/player.gd`). The score starts again from 0: the best score is the one
you had before the first continue.

### Scores

The page of a stage shows the best score for each difficulty, character and shot
type, and the end of a game says when it's beaten. It counts when the stage is
played to its end (or to a game over), from its beginning. If you change the
stage's files, the score stays, marked "older version".

The list of spells shows how many times you captured each card in the spell test,
out of how many tries. A card you leave without being hit or bombing isn't a try,
and nothing counts while invincible.

They're in `scores.json`, in the game's user folder.

### Replays

S saves a replay: of a stage while it's paused or once it's over, of a card at any
time in the spell test. While you watch one, holding Shift plays it 4 times
faster, and pause works as usual.

They are `.ir5r` files, in the `replays` folder of the game's user folder (in
Godot: Project > Open User Data Folder). To watch someone else's, put it there. It
holds the buttons, not the script: you need the same script. If a file has
changed since, or the engine, the replay says so before it starts, and it stops
as soon as it isn't the game that was recorded. A replay only plays scripts of
`ecl/` and characters of `character/`.

## Writing scripts

| Folder | What goes there |
|---|---|
| `ecl/cards/` | spell cards, one per file, played by the card tester |
| `ecl/stages/` | stages: waves, bosses, backgrounds, dialogues |
| `ecl/packs/` | packs of patterns, bullets and assets to reuse and share |
| `character/` | playable characters: stats, shot types and bombs (see `character/README.md`) |
| `assets/` | images, sounds, music and fonts; `assets/assets.json` names them for the scripts |

The language is documented in **`ecl/stg_reference.html`**: a guide, then
every function, value and setting. The 21 example cards in `ecl/cards/`
are short, go from easy to hard, and show a few features each.
In `ecl/stages/`, `wooden_bridge.ir5f`, `misty_lake.ir5f` and `great_hall.ir5f`
are small stages to start from: waves, a midboss, a boss, each with its own
background. `night_storm.ir5f` is an Extra stage: longer, much harder, and the same
on every difficulty.

Scripts compile to a bytecode, ECL, documented in `ecl/ecl_reference.html`.
You never need to write it, but it's what the engine runs.

### Editor help

- **Godot**: the `addons/ir5f` plugin (on by default) colors `.ir5f` files
  and shows what a word means when the mouse is over it.
- **VS Code**: copy `tools/vscode-ir5f` into VS Code's extensions folder (see
  its README).

## Using the engine from GDScript

`scenes/stage_player.gd` plays a whole stage, with a pause and its choices. This
is the least a scene of your own needs, on a `Node2D`:

```gdscript
extends Node2D

var game: GameState
var screen: GameScreen
var sounds := SoundPlayer.new()
var music := MusicPlayer.new()

func _ready() -> void:
	var character := Character.load_id("reimu", 0)            # 0: her first shot type
	game = GameState.new(12345, PlayerState.new(character))   # 12345: the seed of the random numbers
	game.enemies.level = 1                                    # the difficulty, 0 to 3
	screen = GameScreen.new(game, FieldRenderer.for_game(game))
	add_child(screen)
	add_child(sounds)
	add_child(music)
	if not game.enemies.start_stage("res://ecl/stages/misty_lake.ir5f"):
		push_error("the stage has mistakes (they're in the output)")

func _physics_process(_delta: float) -> void:   # 60 times per second
	game.step(PlayerInput.read("p1_"))          # one frame, from the buttons held
	sounds.play(game.enemies.sounds, game.enemies.sound_settings)
	music.follow(game.enemies)
	screen.refresh()
```

- **Creating**: the `GameState` first, then what draws it. `game.step` is the
  only thing that changes a game; the rest reads it. A game without a screen
  works too.
- **Ending**: `game.enemies.stage_finished()` once the stage is over,
  `game.player.is_playing()` is false after the last life.
- **Restarting**: make a new `GameState` and a new `GameScreen`, and free the old
  screen. To read edited scripts again, call `ECLScripts.clear()` before.
- **Leaving**: free the nodes. A `GameState` has nothing to close: it goes away
  with the last variable that holds it.
- **Going back in time**: `game.snapshot()` and `game.restore(saved)`, in the
  same run of the program, as long as the scripts aren't cleared.

A game owns everything that decides what happens in it. Some things are shared
by the whole program:

| Shared | What it means |
|---|---|
| `ECLScripts`, the compiled scripts | A file is compiled once, for every game. `ECLScripts.clear()` forgets them all: only when no game is being played |
| `ScriptReport`, the mistakes found while playing | They are counted for all the games together |
| `AssetList`, `ScriptFolder` | The names of `assets.json` and the packs are read once, when the program starts |
| `RenderSettings.shared` | The look of every screen |
| The audio buses `SfxPitch0` to `SfxPitch7` | Made by the first sound that needs one, and kept |

Two games can be played at once, with different scripts, players and
difficulties: neither changes the other. Step them from the same thread.

### Replays of your own scene

`Replay` (`simulation/replay.gd`) makes the game, so that it starts the same way
when it's watched: set `script_path` and its other settings, then `make_game()`
and `start_script(game)`. Each frame, `add(input, game)` after `game.step(input)`;
`save(game)` writes the file. `scenes/stage_player.gd` does both sides.

## Running the tests

From the project folder:

```
godot --headless -s tests/run_tests.gd
godot --headless -s tests/run_tests.gd -- --only stg
node tests/hover_test.js
```

`tests/run_tests.gd` lists every test group and option at its top. The last
line is for the VS Code extension's hover help.

With Python, `tests/run_parallel.py` runs the groups side by side, much faster,
and `tests/check_export.py` exports the game with the settings above and plays
every script in it (Windows, with Godot's export templates installed):

```
python tests/run_parallel.py --godot path/to/godot
python tests/check_export.py --godot path/to/godot
```

The `tests/` folder isn't in the source
archives of the releases: clone the repository to have it.

`tests/golden/` holds how every card plays, frame by frame. After a change that
is meant to change that, or a new card, record it again with `--update-golden`
and commit it: a card without its file fails.

`tests/benchmark.gd` isn't a test: it says how long the simulation takes in
heavy scenes, and what takes the time.

```
godot --headless -s tests/benchmark.gd
```

`tests/two_fields.tscn` (open it, F6) plays two games side by side, with and
without going back in time every frame as rollback netplay does, and shows the
fps of each.

GitHub does all of this on each push (`.github/workflows/tests.yml`), and builds
the Windows `.dll`: it's in the run's artifacts.

## Building BulletCore

The project comes with the built library
(`bullet_core/bin/bullet_core.windows.x86_64.dll`), so this is only needed if
you change the C++ in `bullet_core/src/`.

1. Install the Visual Studio Build Tools (the "Desktop development with C++"
   workload) and Python 3 with SCons (`pip install scons`).
2. In the project folder, get godot-cpp 4.5:
   `git clone -b 4.5 https://github.com/godotengine/godot-cpp`
3. Close Godot (it locks the loaded DLL), then in `bullet_core/`:
   `scons target=template_release`

On Linux, the same with `scons target=template_release platform=linux` and a C++
compiler (the `.so` isn't in the repository).

The engine checks `BulletCore.version()`: with a DLL older than version 14, or
none, everything runs in the GDScript twins, slower but with the same results.
With version 14, only the player's shots do.
The `core`, `shots`, `heavy` and `draw` tests check that both give the same results.

## Exporting a game

Add a "Windows Desktop" preset in Project > Export. The scripts and tables are
read at runtime as plain files, so the preset's "Filters to export non-resource
files" must list them, or the game can't start:

```
ecl/stages/*.ir5f, ecl/cards/*.ir5f, ecl/packs/*.ir5f, ecl/packs/*.json,
simulation/math/*.txt, character/*.json, character/*.ir5f, assets/assets.json
```

An exported game reads the `ecl` folder next to its exe when there is one
(cards, stages, packs: their scripts, not their images or sounds), otherwise
the scripts packed inside it (`simulation/script_folder.gd`).

"Filters to exclude files" can leave out what the game doesn't need:

```
tests/*, tools/*, addons/*, godot-cpp/*, export/*, *.md, *.html
```

## License

MIT (see `LICENSE`), for the code and the project's own art and sounds.
BulletCore contains godot-cpp, also MIT (`bullet_core/godot-cpp-LICENSE.txt`: give
it with an exported game). The
fonts in `assets/fonts/` have their own licenses, next to them. Touhou Project
characters belong to ZUN.
