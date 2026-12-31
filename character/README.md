# Playable characters

One JSON file per character: `character/<id>.json`, e.g. `reimu.json`,
and its shot types next to it (`character/reimu/*.ir5f`), with their bombs.

The JSON holds the name and the stats. Its `shot_types` list holds the
character's shot types: the path of each one's script (see below), relative
to the JSON's folder. A shot type that changes something else is written
`{ "script": "reimu/fast.ir5f", "movement": { "speed": 5 } }`, with the
sections it changes (`movement`, `lives`, `options`, `art`).

To add a character, copy `reimu.json` and the `reimu/` folder, rename them
and change the values. Pick one with `character` and `shot_type` (from 0)
on the stage player, or F12 in the spell test (every shot type of every
character in turn). Read by `simulation/character.gd` (`Character`).

Any key left out keeps Reimu's value. A wrong value or an unknown key (a
typo) is reported in Godot's output and the default is kept. A shot type
with mistakes is reported line by line, and the shot type falls back to
plain straight shots.

Units in the JSON: distances and speeds in **px** (decimals allowed), times
in **frames** (60 a second).

| Key | What |
|---|---|
| `name`, `title` | shown in menus / the HUD |
| `shot_types` | `["reimu/homing_amulet.ir5f", "reimu/spread_talisman.ir5f"]` |
| `movement.speed`, `focused_speed` | px per frame, unfocused / focus held |
| `movement.hitbox_radius` | px (Reimu: 2.3) |
| `movement.graze_radius` | px: bullets this close (plus their own radius) graze |
| `lives.start_lives` | spare lives at the start |
| `lives.start_bombs` | bombs at the start and after each death |
| `lives.deathbomb_frames` | after a hit, a bomb within this many frames saves you |
| `options.ease` | each frame an option covers 1/`ease` of the way to its spot |
| `options.unfocused`, `focused` | 4 lists (for 1, 2, 3, 4 options) of `[x, y]` spots in px around the player |
| `art.shot_sheet`, `body_sheet` | `res://` paths: shots and options (pointing up); the body's frames in a row |
| `art.body_frame`, `body_frames`, `body_frame_time` | `[w, h]` of a frame, frame count, game frames per frame |
| `art.option_region` | `[x, y, w, h]` of the option on the shot sheet |
| `art.sprites` | the shot sprites: `{ "region": [x, y, w, h], "name": "NEEDLE", "radius": 4 }` (`region`: on the shot sheet; `name`: `Sprite.NEEDLE` in the scripts; `radius`: default hitbox in px, half the smaller side if left out). Two more for the look only: `"sheet": "res://..."`, another image than the shot sheet, and `"spin": 6`, degrees it turns every frame instead of pointing where it flies |

## Shot types and bombs

A shot type is an `.ir5f` script, like the cards and the stages. It holds a
class that extends `ShotType` (how it fires), its `Bomb`, and the
`PlayerShot` classes they fire. The whole reference: `ecl/stg_reference.html`,
"Shot types and bombs".

```c
class Needle : PlayerShot {
	sprite = Sprite.NEEDLE;       // the name of a sprite in the JSON
	damage = 2;
}

class Amulet : PlayerShot {
	sprite = Sprite.AMULET;
	damage = 1;
	homing_delay = 6f;            // flies straight for 6 frames, then homes
}

class SimpleBomb : Bomb {
	duration = 150f;
	invincibility = 210f;

	void main() {
		play_sound(Sound.SPELL_CARD);
		forever {
			clear_bullets();
			damage_enemies(4, boss_damage=1);
			wait(1f);
		}
	}
}

class HomingAmulet : ShotType {
	name = "Homing Amulet";
	bomb = SimpleBomb;

	void main() {
		Needle.fire(Direction.UP, speed=20px, at=Player + (-6px, -16px));
		Needle.fire(Direction.UP, speed=20px, at=Player + (6px, -16px));
		for (Option option in player.options) {
			Amulet.fire(Direction.UP, speed=10px, at=option);
		}
		wait(4f);
	}
}
```

- `main` runs again and again while the shot button is held. Released, it
  starts over next time, but a `wait` still finishes first, so tapping never
  fires faster than holding.
- What a bomb looks like is its shots: big (`size`), going through enemies
  (`pierce_interval`), clearing the bullets around them (`clear_radius`),
  exploding (`explosion_radius`), or a beam (`beam_time`). They vanish when
  the bomb is over. `player_speed` slows the player down meanwhile.
- A shot with a `beam_time` is a laser that stays on the option it's fired
  from, as long as the button is held.
- Two shot types can share classes: put them in a file of their own and
  `use "needle.ir5f";`.
- No random numbers: a player's shots are the same every time.

The four shot types show everything: `reimu/homing_amulet.ir5f` (Fantasy
Seal), `reimu/spread_talisman.ir5f` (Barrier Circle),
`marisa/magic_missile.ir5f` (Stardust Reverie) and
`marisa/illusion_laser.ir5f` (Master Spark).

The rules every character shares (max lives, bombs, power, respawn,
extends) are at the top of `simulation/player.gd`.
