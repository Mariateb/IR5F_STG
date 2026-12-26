# level

## load_map
Starts a level drawn as text: its walls appear, and its enemies, objects and items come in as the camera gets close to them.

- map: a class that extends `Map`.
- start: the point of the level at the top left of the field when it starts. Without it, the top left corner of the level.

```
class Cave : Map {
	rows = [
		"############",
		"#..F.......#",
		"#..........#",
	];
	F = Fairy;
}

class CaveStage : Stage {
	void main() {
		load_map(Cave, start=(0px, 0px));
		Camera.follow_player();
		wait_until(enemy_count == 0);
	}
}
```

> One map at a time: a new one replaces it, like `clear_map` then `load_map`.

See: Map, clear_map, Camera.follow_player, place_wall

## clear_map
Takes the map away, with its walls and what belongs to the level (what came from the map, or `set_anchored`), and puts the camera back at the start.

> The one that calls it stays, and its script goes on: it can `disappear()` after.
> An enemy or an object that should stay can leave the level before, with `set_anchored(false)`.

See: load_map, set_anchored

## place_wall
Puts a wall on the field: the player can't walk through it. It's a rectangle between two corners.

- from: its top left corner.
- to: its bottom right corner.
- time: how long it stays. With `0f`, as long as the enemy that placed it. The walls an attack places are removed when it ends.
- surface: how it looks, one of `Surface`. Without it, a plain block.
- bullets: what it does to the enemies' bullets, one of `WallEffect`. They stop on it unless you say otherwise.
- stops_shots: with `true`, the player's shots stop on it too.

```
place_wall((0px, 200px), (120px, 216px), bullets=WallEffect.BOUNCE);
place_wall((264px, 200px), (384px, 216px), 5s, Surface.BRICK_WALL);
```

> A player caught between a wall and the edge of the field is crushed: it's a hit.
> 64 walls at the same time at most. For a wall that moves, use an enemy or an `Entity` with `set_solid`.

See: clear_walls, set_solid, setting.solid_size, WallEffect

## clear_walls
Removes every wall placed by `place_wall`. The ones of the map stay.

See: place_wall, clear_map

## Camera.move_to
Moves the camera to a place of the level. The map, its walls and what came from it are carried along; the player, the bullets and the other enemies stay where they are on the screen.

- to: the point of the level that will be at the top left of the field.
- over: how long it takes.
- ease: how it speeds up and slows down, one of `Easing`.

```
Camera.move_to((384px, 0px), 2s, Easing.IN_OUT_SINE);
```

> With a map, the camera never shows what's outside of it.

See: Camera.scroll, Camera.follow_player, load_map

## Camera.scroll
Moves the camera all the time, like in a scrolling shooter. What belongs to the level is carried, the player and the bullets aren't.

- angle: which way it goes. `Direction.UP` makes the level come down.
- speed: how far it goes every frame.

```
Camera.scroll(Direction.UP, 0.5px);
wait(20s);
Camera.stop();
```

See: Camera.stop, Camera.move_to

## Camera.follow_player
The camera follows the player, who can walk through the whole level. Everything is carried when it moves, bullets too.

- margin_x: how close to the left and right sides the player gets before the camera moves.
- margin_y: how close to the top and bottom.

```
Camera.follow_player(margin_x=120px, margin_y=140px);
```

> What belongs to the level (what came from the map, or `set_anchored`) stays there when the player walks away, and goes on by itself off the screen. With the other cameras, it disappears once it's well off the field.
> 100 enemies and objects at the same time at most, the ones off the screen too.

See: Camera.stop, load_map, set_anchored

## Camera.stop
The camera stays where it is now.

See: Camera.scroll, Camera.follow_player

## set_solid
Makes this enemy or object a wall, as it moves: the player can't go through it, and is pushed if it comes to them. Doors and platforms are made this way.

- size: its width and its height, around its middle. `(0px, 0px)` makes it not solid anymore.

```
set_solid((64px, 16px));
move_to(This + (0px, -64px), 60f, wait=true);   // a door that slides up
set_solid((0px, 0px));
```

See: setting.solid_size, place_wall, Entity

## set_anchored
Says whether this enemy belongs to the level, so that the camera carries it. What comes from a map already does, what's spawned doesn't.

- on: `true`, it's carried; `false`, it stays where it is on the screen.

```
set_anchored(true);
```

See: Camera.scroll, Camera.follow_player, load_map

## level_point
Where a point of the level is on the screen now. Everything else in the language is measured on the screen, which shows only a part of a big level.

- at: the point, from the top left corner of the level.

```
spawn(Fairy, at=level_point((600px, 80px)));
print(Camera.x, Map.width);
```

See: Camera.x, load_map

# finding

## find_nearest
Gives the enemy, object or item of a class that's closest to a place, or `null` if there's none.

- who: its class. The classes that extend it count too, and `Enemy` is anybody.
- to: the place. Without it, `This`.

```
Fairy near = find_nearest(Fairy, to=Player);
if (near != null) { near.move_to(This, 60f); }
```

> It never finds the one that's looking.

See: find_all, count_enemies, null

## find_all
Goes over every enemy, object or item of a class, one at a time. It only goes in a `for`.

- who: its class. The classes that extend it count too, and `Enemy` is anybody.

```
for (Fairy one in find_all(Fairy)) {
	if (one.hp < 5) { one.disappear(); }
}
```

See: find_nearest, for, send

## count_enemies
How many enemies of a class are there.

- who: its class. The classes that extend it count too.

```
wait_until(count_enemies(Fairy) < 3);
```

See: enemy_count, find_all

## count_bullets
How many bullets of the enemies are around a place.

- at: the middle of the circle to look in.
- radius: how big it is.

```
if (count_bullets(at=Player, radius=60px) > 10) { clear_bullets(); }
```

> It looks at every bullet: once in a while is better than every frame in ten enemies.

See: find_nearest, Player.graze

# drawing

## draw_line
Draws a line, for this frame. Only in `on_draw`.

- from: one end.
- to: the other end.
- width: how thick it is.
- color: its color, one of `Color`.
- opacity: `1x` hides what's behind, `0.5x` lets half of it through.
- on_top: with `true`, over the bullets. Otherwise it's under them.

```
void on_draw() {
	draw_line(This, Player, width=2px, color=Color.RED, opacity=0.5x);
}
```

See: on_draw, draw_box, draw_circle

## draw_circle
Draws a circle, for this frame. Only in `on_draw`.

- at: its middle.
- radius: its size.
- width: how thick its line is. With `0px`, it's full.
- color: its color, one of `Color`.
- opacity: `1x` hides what's behind, `0.5x` lets half of it through.
- on_top: with `true`, over the bullets. Otherwise it's under them.

```
void on_draw() {
	draw_circle(This, 40px + sin(This.age * 3deg, 4px), width=1px);
}
```

See: on_draw, draw_line

## draw_box
Draws a rectangle, for this frame. Only in `on_draw`.

- from: its top left corner.
- to: its bottom right corner.
- width: how thick its line is. With `0px`, it's full.
- color: its color, one of `Color`.
- opacity: `1x` hides what's behind, `0.5x` lets half of it through.
- on_top: with `true`, over the bullets. Otherwise it's under them.
- angle: how much it's turned around its middle.

```
int energy = 60;

void on_draw() {        // a gauge
	draw_box((20px, 20px), (20px + This.energy * 1px, 26px), color=Color.GREEN, on_top=true);
	draw_box((20px, 20px), (120px, 26px), width=1px, on_top=true);
}
```

See: on_draw, draw_text

## draw_sprite
Draws the image of a look, for this frame. Only in `on_draw`.

- look: which one, one of `Look`.
- at: its middle.
- size: `1x` is the size it has as an enemy.
- angle: how much it's turned.
- opacity: `1x` hides what's behind, `0.5x` lets half of it through.
- on_top: with `true`, over the bullets. Otherwise it's under them.

```
void on_draw() {        // a reflection
	draw_sprite(Look.FAIRY_RED, (384px - This.x, This.y), opacity=0.4x);
}
```

See: on_draw, Look, set_look

## draw_text
Writes a text, for this frame. Only in `on_draw`.

- text: what it says. `{}` in it is replaced by `value`.
- at: where it is.
- value: the number to show.
- size: `2x` is twice as big.
- color: its color, one of `Color`.
- opacity: `1x` hides what's behind, `0.5x` lets half of it through.
- on_top: with `true`, over the bullets. Otherwise it's under them.

```
int keys = 0;

void on_draw() {
	draw_text("Keys: {}", (40px, 20px), value=This.keys, on_top=true);
}
```

See: on_draw, print, Text
