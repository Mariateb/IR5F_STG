# playershots

## fire
Fires one shot of the player's.

- angle: the direction. `Direction.UP` for most.
- speed: how far it goes every frame. Player shots are fast: 10px to 20px.
- at: where it leaves from: `Player` if it's not given, an option, or a place near one, like `Player + (6px, -16px)`.

```
Needle.fire(Direction.UP, speed=20px, at=Player + (-6px, -16px));
Needle.fire(Direction.UP, speed=20px, at=Player + (6px, -16px));
```

> It also takes the settings of a `PlayerShot`, for this shot only: `damage=3`.

See: PlayerShot, ShotType, Option

# bombs

## play_sound
Plays a sound once.

- sound: one of `Sound`, or one of yours from `assets/assets.json`.
- volume: how loud. 0.5x is half, 2x twice; 4x at most.
- pitch: how high. 2x is an octave higher, 0.5x an octave lower. It lasts as long. From 0.25x to 4x.
- speed: how fast it's played. 2x lasts half as long, at the same pitch. From 0.25x to 4x.

```
play_sound(Sound.SPELL_CARD, pitch=0.8x);
```

See: Sound

## clear_bullets
Removes the enemies' bullets and lasers around the player. Each is worth some points.

- radius: how far from the player. 0px is the whole field.

```
repeat 60 {
	clear_bullets(radius=120px);
	wait(1f);
}
```

> It clears them once, at that moment: do it again and again to keep them away.

See: setting.clear_radius

## damage_enemies
Hurts the enemies around the player at once.

- damage: how much.
- boss_damage: how much for a boss. If it's not given, the same as the others.
- radius: how far from the player. 0px is the whole field.

```
damage_enemies(50, boss_damage=20, radius=150px);
```

See: setting.damage

## protect_player
The player can't be hit for at least this long, from now.

- time: how long.

```
protect_player(2s);
```

> The bomb's `invincibility` already protects them from its start.

See: setting.invincibility

## collect_items
Every item on the field flies to the player for this long.

- time: how long.

```
collect_items(1s);
```

See: Bomb
