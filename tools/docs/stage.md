# screen

## play_sound
Plays a sound once. The same sound asked several times on one frame only plays once.

- sound: one of `Sound`, or one of yours from `assets/assets.json`.
- volume: how loud. 0.5x is half, 2x twice; 4x at most.
- pitch: how high. 2x is an octave higher, 0.5x an octave lower. It lasts as long. From 0.25x to 4x.
- speed: how fast it's played. 2x lasts half as long, at the same pitch. From 0.25x to 4x.

```
play_sound(Sound.ATTACK_MID);
Rice.fire_ring(20, speed=2px);
```

A volley that rises:

```
Scale pitch = 1x;
repeat 8 {
	play_sound(Sound.TWINKLE_SHORT, volume=0.7x, pitch=pitch);
	Rice.fire_ring(20, random_angle(), speed=2px);
	pitch += 0.1x;
	wait(8f);
}
```

> Put it once per volley, not once per bullet. The same sound can't start again for 4 frames, even with another pitch.

> A sound sounds best when its pitch and speed are the same, `pitch=1.5x, speed=1.5x`: like a tape played faster. Otherwise it's a little blurred, more so far from 1x.

See: Sound, play_music

## play_music
Plays a music, looped. If another one is playing it stops.

- music: one of `Music`, the ones you added in `assets/assets.json`.
- fade: how long the one before takes to fade out.

```text
play_music(Music.BOSS_THEME, fade=1s);
```

> The engine comes with no music: the reference says how to add yours.

See: stop_music, Music

## set_beat
Says how fast the music is, for `every beat` and the times written in `beats`. The beats are counted from the last `play_music`.

- bpm: how many beats in a minute.
- first: when the first beat is, after the music starts.

```
set_beat(140, first=12f);
every 2beats { Rice.fire_ring(20, random_angle(), speed=2px); }
```

See: beat, wait_for_beat, play_music

## stop_music
Stops the music.

- fade: how long it takes to fade out.

```
stop_music(fade=2s);
```

See: play_music

## Screen.shake
Shakes the whole field. It's strongest at first, and dies down.

- strength: how far it moves. 3px is light, 10px is a lot.
- time: how long it takes to die down. 0 goes on until the next call.

```
play_sound(Sound.LASER_LONG);
Screen.shake(5px, 40f);
```

See: Screen.rotate

## Screen.darken
Darkens the field, except a circle of light around the player.

- radius: the size of the circle. 0px brings the light back.
- over: how long the change takes.

```
Screen.darken(80px, over=60f);
wait(10s);
Screen.darken(0px, over=30f);
```

> It stays after the attack: put the light back in `on_end`.

See: on_end, Background.set_brightness

## Screen.rotate
Turns the whole field, with everything in it.

- angle: the angle to reach. 0deg is straight.
- over: how long it takes.

```
Screen.rotate(180deg, over=2s);
```

> The controls turn with it. Put it back in `on_end`.

See: Screen.flip_vertically

## Screen.flip_horizontally
Mirrors the field left to right.

- on: `true` to flip it, `false` to put it back.
- over: how long it takes.

```
Screen.flip_horizontally(true, over=40f);
```

See: Screen.flip_vertically, Screen.rotate

## Screen.flip_vertically
Mirrors the field top to bottom.

- on: `true` to flip it, `false` to put it back.
- over: how long it takes.

```
Screen.flip_vertically(true, over=40f);
```

See: Screen.flip_horizontally, Screen.rotate

## Screen.blur
Blurs a part of the picture, until it's set back to `0px`.

- radius: how blurred it is.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.blur(4px, Layer.ENEMIES, over=1s);
wait(3s);
Screen.blur(0px, Layer.ENEMIES, over=1s);
```

See: Layer

## Screen.pixelate
Draws a part of the picture with big squares.

- size: how big the squares are. `0px` is the normal picture.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.pixelate(6px, over=30f);
```

See: Layer

## Screen.wave
Makes a part of the picture wave, like under water.

- strength: how far it moves.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.wave(3px, Layer.BULLETS, over=1s);
```

> It only looks different: the hitboxes stay where they are.

See: Layer

## Screen.shift_hue
Changes every color for another one, all by the same amount: red becomes green, green becomes blue.

- angle: how far around the circle of colors. `120deg` is a third.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.shift_hue(180deg, Layer.BACKGROUND, over=2s);
```

See: Layer

## Screen.set_saturation
How strong the colors are.

- amount: `1x` is normal, `0x` is gray, `2x` is very strong.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.set_saturation(0x, over=2s);       // the world loses its colors
```

See: Layer

## Screen.set_brightness
How bright a part of the picture is.

- amount: `1x` is normal, `0x` is black.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.set_brightness(0.5x, Layer.BACKGROUND, over=30f);
```

See: Layer

## Screen.set_opacity
Lets what's behind show through a part of the picture.

- amount: `1x` is normal, `0x` can't be seen at all.
- layer: what it's for, one of `Layer`. Without it, everything on the field.
- over: how long it takes to get there.

```
Screen.set_opacity(0.3x, Layer.BULLETS, over=1s);
```

> Bullets that can't be seen still hit: warn the player.

See: Layer

## Panel.show
Shows a number of the script's in the info panel on the right, under Graze: a row with its name on the left and the number on the right. Call it again with the same name each time the number changes.

- label: the row's name. The first call with a new name adds a row.
- value: the number shown.
- out_of: when it's more than 0, the row shows `value/out_of`.

```
class Medal : Enemy {
    hp = 10;

    void on_death() {
        This.stage.medals++;
        Panel.show("Medals", This.stage.medals, out_of=20);
    }
}

class Level : Stage {
    int medals = 0;

    void main() {
        Panel.show("Medals", 0, out_of=20);
        spawn(Medal, at=Field.center);
        wait(10s);
    }
}
```

> The panel has room for 2 rows of the scripts: a third name isn't shown. The rows go away with the next stage.

See: Panel.hide

## Panel.hide
Removes the row with this name from the info panel. A name that isn't shown does nothing.

- label: the row's name, as given to `Panel.show`.

```
Panel.hide("Medals");
```

See: Panel.show

# player_effects

## Player.push
Pushes the player, like wind: they drift that way, and can still move. A new push replaces the one before.

- angle: where to.
- speed: how far in a frame. The player's own speed is about 2px focused and 4.5px otherwise: above 2px, focusing isn't enough to stay in place.
- time: how long. 0 lasts until the attack is over, or the enemy is gone.

```
Player.push(Direction.RIGHT, speed=0.8px, time=4s);
```

> Nothing shows the push on the screen: warn the player with a sound or the background (`Background.set_haze_speed`).

See: Player.pull, Player.clear_effects

## Player.pull
Pulls the player toward a point, like a black hole. Once there, they stay on it unless they move away.

- to: the point. It doesn't follow an enemy that moves: call it again.
- speed: how far in a frame.
- time: how long. 0 lasts until the attack is over, or the enemy is gone.

```
every 1f {
	Player.pull(This, speed=0.6px);      // follows the boss
}
```

See: Player.push, attract_bullets

## Player.set_speed
Makes the player slower or faster.

- speed: 0.5x is half the speed of the character, 1x is normal.
- time: how long. 0 lasts until the attack is over, or the enemy is gone.

```
void on_player_hit() {
	Player.set_speed(0.5x, time=2s);
}
```

> It changes both speeds, focused or not.

See: Player.push, stop_time

## Player.set_area
Keeps the player in a part of the field, a box. The rest is darkened. If the box moves, its edges push the player along.

- from: one corner.
- to: the opposite corner.
- over: how long the edges take to get there.

```
Player.set_area((80px, 200px), (300px, 448px), over=2s);
wait(10s);
Player.set_area((0px, 0px), (Field.width, Field.height), over=1s);      // the whole field again
```

> It only stops the player: bullets and enemies go through. It lasts until the attack is over, or the enemy is gone.

See: Player.clear_effects, place_zone

## Player.clear_effects
Stops everything above, at once. The end of an attack does it by itself.

```
Player.clear_effects();
```

See: Player.push, Player.set_area

## Player.take_control
The keys don't move the player anymore: the script does, with `Player.move_by`. They still shoot and bomb.

- time: how long. With `0f`, as long as the enemy, the attack or the stage that asked is there.

```
Player.take_control(2s);
repeat 120 {
	Player.move_by((0px, -1px));       // walks in by themselves
	wait(1f);
}
```

See: Player.move_by, on_player_move

## Player.move_by
Moves the player, from where they are. The walls and the edges of the field stop them.

- by: how far, across and down.

```
Player.move_by((0px, 2px));
```

See: Player.take_control, on_player_move, Player.push

## Player.hit
Hits the player, as if a bullet had touched them: they can still bomb in time. Nothing happens while they're invincible.

```
if (Player.y > 440px) { Player.hit(); }       // fell in the hole
```

See: Player.protect, on_player_hit

## Player.protect
Nothing hits the player for a while.

- time: how long.

```
Player.protect(3s);
```

See: Player.hit

# background

## Background.set_speed
How fast the camera goes through the corridor.

- speed: how far it goes every frame. 0px stands still, negative goes back.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_speed(2px);
Background.set_speed(8px, over=3s, ease=Easing.IN);      // the chase begins
```

See: Background.turn_camera

## Background.turn_camera
Where the camera looks.

- pitch: up or down. 0deg is straight ahead, -90deg straight down at the floor. It's -40deg to start with.
- yaw: left or right. Positive is right.
- roll: tilts the view, clockwise if it's positive.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.turn_camera(-15deg, yaw=10deg, over=3s, ease=Easing.IN_OUT_SINE);
```

See: Background.move_camera, Background.set_view_angle

## Background.move_camera
Where the camera is across the corridor.

- at: its place. The middle of the corridor is (0px, 0px), right is positive, and up is positive. It's (0px, 120px) to start with.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.move_camera((-60px, 40px), over=2s, ease=Easing.IN_OUT_SINE);
```

See: Background.turn_camera

## Background.set_view_angle
How wide the camera sees. Wide makes the corridor look longer and faster, narrow flattens it.

- angle: the angle of view. It's 60deg to start with.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_view_angle(90deg, over=1s);
```

See: Background.turn_camera

## Background.set_size
The size of the corridor.

- width: from one wall to the other.
- height: from the floor to the ceiling.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_size(800px, 600px, over=3s);
```

> Without a size for its image, a side stretches it: give `Background.set_texture` a `size` in a wide corridor.
> For open water or a wide sky, hide the sides and add planes instead.

See: Background.set_texture, Background.hide_side, Background.add_floor

## Background.set_bend
Bends the corridor: it turns to a side, climbs or goes down. It's a curve, little nearby and more and more far away.

- bend: how far right and up the corridor has gone 1000px ahead, up to 1000px either way. `(0px, 0px)` is straight.
- over: how long the change takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Background.set_bend((300px, 0px), over=4s, ease=Easing.IN_OUT_SINE);    // to the right
wait(6s);
Background.set_bend((-250px, 150px), over=4s);                          // to the left, and it climbs
wait(6s);
Background.set_bend((0px, 0px), over=4s);                               // straight again
```

> Everything in the background follows: the sides, planes, objects and effects. The sky turns with a bend to a side, as fast as the background travels.
> Only the background bends: bullets, enemies and the player aren't touched.

See: Background.set_speed, Background.turn_camera, Background.set_size

## Background.set_texture
What a side of the corridor looks like.

- side: which one: `Side.FLOOR`, `Side.CEILING`, `Side.LEFT`, `Side.RIGHT`, both `Side.WALLS`, or `Side.ALL`.
- surface: one of `Surface`, or one of yours from `assets/assets.json`.
- over: how long the change takes: the old one fades into the new one.
- size: how wide the image is; it's then repeated. 0 stretches it over the whole side.

```
Background.set_texture(Side.FLOOR, Surface.STONE_FLOOR);
Background.set_texture(Side.WALLS, Surface.SHOJI_WALL, over=2s);
Background.set_texture(Side.FLOOR, Surface.WOOD_FLOOR, size=160px);
```

> On a wall, the size is how tall the image is.
> Transparent parts of an image show what's behind it.

See: Side, Surface, Background.get_side, plane.set_texture

## Background.hide_side
Hides a side of the corridor: what's behind it shows, or the color of the fog.

- side: which one, as in `Background.set_texture`.
- over: how long it takes to fade out.

```
Background.hide_side(Side.WALLS, over=2s);
Background.hide_side(Side.CEILING, over=2s);
```

See: Background.show_side, Background.add_floor

## Background.show_side
Shows a side of the corridor that was hidden.

- side: which one, as in `Background.set_texture`.
- over: how long it takes to fade in.

```
Background.hide_side(Side.WALLS);
wait(5s);
Background.show_side(Side.WALLS, over=2s);
```

See: Background.hide_side

## Background.get_side
A side of the corridor as a `Plane`, to change it like one: its color, its opacity, how its image slides.

- side: which one. `Side.WALLS` and `Side.ALL` change several at once.

```
Plane walls = Background.get_side(Side.WALLS);
walls.set_tint(255, 120, 120, over=2s);
walls.set_scroll((0px, 3px));
```

> A side can't be moved, turned, resized or removed: `Background.set_size` changes the corridor, and `Background.hide_side` hides it.

See: Plane, Background.hide_side

## Background.add_floor
Adds a floor, anywhere under the camera, and gives it back as a `Plane`.

- surface: its image: one of `Surface`, or one of yours from `assets/assets.json`.
- y: how high it is. 0 is the middle of the corridor, and the camera is at 120px.
- x: where its middle is.
- width: from its left edge to its right edge. 0 is as far as one can see.
- texture_size: how wide the image is; it's then repeated. 0 stretches it over the width.
- opacity: 1x is solid, 0x can't be seen.
- glow: how much its bright parts shine, up to 2x.

```
Background.hide_side(Side.ALL);
Background.add_floor(Surface.WATER, y=-420px, texture_size=360px);        // a river, far below
Background.add_floor(Surface.WOOD_FLOOR, y=-200px, width=340px, texture_size=340px);
```

> It comes at once. To fade it in, add it with `opacity=0x`, then use `set_opacity`.

See: Plane, Background.add_plane, Background.hide_side

## Background.add_ceiling
Adds a ceiling, and gives it back as a `Plane`. It's a floor above the camera.

- surface: its image, as in `Background.add_floor`.
- y: how high it is. The camera is at 120px.
- x: where its middle is.
- width: from its left edge to its right edge. 0 is as far as one can see.
- texture_size: how wide the image is; it's then repeated. 0 stretches it over the width.
- opacity: 1x is solid, 0x can't be seen.
- glow: how much its bright parts shine, up to 2x.

```
Background.hide_side(Side.CEILING);
Background.add_ceiling(Surface.STARS, y=600px, texture_size=500px);
```

See: Background.add_floor

## Background.add_wall
Adds an upright wall along the way, and gives it back as a `Plane`.

- surface: its image, as in `Background.add_floor`.
- x: where it is: negative on the left, positive on the right.
- y: how high its middle is.
- height: from its bottom to its top. 0 is as far as one can see.
- texture_size: how tall the image is; it's then repeated. 0 stretches it over the height.
- opacity: 1x is solid, 0x can't be seen.
- glow: how much its bright parts shine, up to 2x.

```
Background.hide_side(Side.WALLS);
Background.add_wall(Surface.BRICK_WALL, x=-300px, y=-150px, height=100px, texture_size=100px);   // two low walls
Background.add_wall(Surface.BRICK_WALL, x=300px, y=-150px, height=100px, texture_size=100px);
```

> For a wall across the way, use `Background.add_box`.

See: Background.add_plane, Background.add_box

## Background.add_plane
Adds a plane at any angle, and gives it back.

- surface: its image, as in `Background.add_floor`.
- at: where its middle is, across the corridor. (0px, 0px) is the middle of the corridor, and y goes up.
- angle: 0deg is flat, like a floor. 20deg is higher on its right, and 90deg is upright.
- width: from one edge to the other. 0 is as far as one can see.
- texture_size: how wide the image is; it's then repeated. 0 stretches it over the width.
- opacity: 1x is solid, 0x can't be seen.
- glow: how much its bright parts shine, up to 2x.

```
Background.hide_side(Side.ALL);
Background.add_plane(Surface.STONE_FLOOR, at=(-200px, -100px), angle=-40deg, width=400px);   // a valley
Background.add_plane(Surface.STONE_FLOOR, at=(200px, -100px), angle=40deg, width=400px);
```

See: Background.add_floor, Background.add_wall, plane.set_angle

## Background.set_fog
The fog at the end of the corridor, which hides where it stops.

- near: how far ahead it starts.
- far: how far ahead it hides everything.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_fog(near=200px, far=900px, over=2s);
```

See: Background.set_fog_color, Background.set_fog_opacity, Background.set_screen_fog, Background.set_haze

## Background.set_fog_opacity
How much the fog hides at its end.

- amount: 1x hides everything, as at first. 0x is no fog at all.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_sky(Image.CITY_NIGHT, bottom=-20deg);
Background.set_fog(near=300px, far=4000px);
Background.set_fog_opacity(0.4x);        // the whole street can be seen, a little pale far away
```

> With less than 1x, what's at the end of the fog fades into the sky: put it far away with `Background.set_fog`.
> The fog in front of the sky, at the horizon, gets thinner too.

See: Background.set_fog, Background.set_screen_fog, Background.set_sky

## Background.set_screen_fog
Puts fog over the whole background, as much near as far, in the color of `Background.set_fog_color`.

- amount: 0x is none, 0.2x is a thin veil, and 1x hides the background.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_fog_color(40, 50, 80);
Background.set_screen_fog(0.15x, over=2s);
```

> Bullets, enemies and the player are never in it.
> It's the same everywhere: for clouds that drift, see `Background.set_haze`.

See: Background.set_fog, Background.set_fog_color, Background.set_haze

## Background.set_fog_color
The color of the fog, which is also what's seen at the end of the corridor.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255.
- over: how long the change takes.

```
Background.set_fog_color(40, 10, 60, over=2s);       // dark purple
```

See: Background.set_fog

## Background.set_brightness
How bright the background is. Making it a little darker makes the bullets easier to read.

- level: 1x is normal, 0 is black.
- over: how long the change takes.

```
Background.set_brightness(0.6x, over=1s);
```

See: Background.set_saturation

## Background.set_sky
Puts an image in the sky, behind everything. It stays far away while the corridor goes by, and moves when the camera turns.

- image: one of `Image`, or one of yours from `assets/assets.json`.
- over: how long it takes to fade in, or to replace the one before.
- width: how wide it looks. It's repeated sideways, every other one mirrored so that they join.
- bottom: how high its bottom is. 0deg is the horizon, and a negative angle hides its lower part.

```
Background.turn_camera(-10deg, over=3s);      // up: the sky is only above the horizon
Background.set_sky(Image.DAWN_PEAKS, bottom=-20deg);
Background.set_sky_fog(5deg);
```

> With the camera as it is at first (-40deg), the sky can't be seen: look up with `Background.turn_camera`.
> The corridor's ceiling and walls hide it too: see `Background.hide_side`.
> What goes away in the fog takes the color of the sky behind it.

See: Background.set_sky_color, Background.set_sky_fog, Background.hide_sky, Background.turn_camera, Image

## Background.set_sky_color
Colors the sky, from the fog's color at the horizon to this one higher up.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255.
- over: how long the change takes.

```
Background.set_fog_color(230, 130, 90);       // the horizon
Background.set_sky_color(40, 40, 110);        // above
Background.set_sky_fog(40deg);                // how high it blends
```

> Behind the image of `Background.set_sky`, if there's one.

See: Background.set_sky, Background.set_sky_fog, Background.set_fog_color

## Background.set_sky_fog
Chooses how high the fog goes in the sky. It's thinner and thinner up to there.

- height: 0deg is only under the horizon, 90deg goes to the top of the sky. It's 20deg at first.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_sky(Image.CITY_NIGHT);
Background.set_sky_fog(35deg, over=3s);
```

See: Background.set_sky, Background.set_fog_color

## Background.set_sky_speed
Makes the image of the sky turn slowly, like clouds or stars.

- speed: how far it turns each second, to the right. A negative angle goes left.
- over: how long it takes to get to that speed.

```
Background.set_sky(Image.CITY_NIGHT);
Background.set_sky_speed(0.5deg);
```

See: Background.set_sky

## Background.hide_sky
Removes the sky, its image and its color: only the fog's color is left.

- over: how long it takes to fade out.

```
Background.set_sky(Image.DAWN_PEAKS);
wait(10s);
Background.hide_sky(over=2s);
```

See: Background.set_sky

## Background.add_object
Puts one object in the corridor. It comes closer with the corridor's speed, and is gone once it's behind.

- object: one of `Prop`. A pillar is a solid box, the others are flat pictures.
- at: its place across the corridor, whose middle is (0px, 0px).
- size: 1x is the size of its image.
- distance: how far ahead. 0px is at the end of the fog, where it isn't seen appearing.
- glow: makes its bright parts shine. 1x is full, 2x at most.

```
Background.add_object(Prop.LANTERN, at=(-120px, 60px), glow=1x);
```

> The glow follows the object, and is hidden by what's in front of it.
> It gives back a `Decoration`, to move, turn, color or remove it later.

See: Background.add_object_row, Background.add_box, Background.scatter, Decoration, Prop

## Background.add_object_row
Puts objects in the corridor again and again, evenly spaced, as it goes by.

- object: one of `Prop`.
- at: their place across the corridor.
- spacing: how far apart they are.
- size: 1x is the size of the image.
- glow: makes their bright parts shine. 1x is full, 2x at most.
- distance: how far ahead the first one is. 0px is at the end of the fog; 1px starts right in front of the camera.

```
Background.add_object_row(Prop.PILLAR, at=(-200px, 0px), spacing=160px);
Background.add_object_row(Prop.PILLAR, at=(200px, 0px), spacing=160px);
```

> `Background.clear_objects()` stops every row. To stop only this one, keep it as a `Decoration` and use its `stop()`.

See: Background.add_object, Background.scatter, Background.clear_objects, decoration.stop

## Background.add_box
Puts a 3D box in the corridor, every face covered with a surface: a wall, a step, a beam.

- surface: one of `Surface`.
- at: where its middle is across the corridor, whose middle is (0px, 0px).
- width: its size from left to right.
- height: its size from bottom to top.
- depth: its size along the corridor. 0px is a flat rectangle, only seen from the front.
- distance: how far ahead. 0px is at the end of the fog.
- glow: makes its bright parts shine. 1x is full, 2x at most.
- texture_size: how wide the image is; it's then repeated, from the bottom up. 0px: it covers the height once.

```
Background.add_box(Surface.BRICK_WALL, at=(0px, -100px), width=200px, height=60px, depth=80px);
```

See: Background.add_box_row, Background.add_object

## Background.add_box_row
Puts 3D boxes in the corridor again and again, evenly spaced, as it goes by.

- surface: one of `Surface`.
- at: where their middle is across the corridor.
- spacing: how far apart they are.
- width: their size from left to right.
- height: their size from bottom to top.
- depth: their size along the corridor. 0px is a flat rectangle.
- glow: makes their bright parts shine. 1x is full, 2x at most.
- distance: how far ahead the first one is. 0px is at the end of the fog; 1px starts right in front of the camera.
- min_width: with one, each box gets its own width at random, from this to `width`. 0px: they're all the same.
- min_height: the same for the height. The boxes all stand as low, only their tops change.
- min_depth: the same for the depth.
- texture_size: how wide the image is; it's then repeated, from the bottom up. 0px: it covers the height once.

```
Background.add_box_row(Surface.BRICK_WALL, at=(300px, 0px), spacing=220px, width=200px, height=500px, depth=200px,
		min_width=120px, min_height=250px, min_depth=120px);        // buildings, each with its own size
Background.add_box_row(Surface.BEAM_CEILING, at=(0px, 180px), spacing=200px, width=500px, height=20px, depth=30px);
```

See: Background.add_box, Background.clear_objects

## Background.scatter
Scatters objects at random over the ground, again and again as the corridor goes by: rocks, reeds, trees, banks of mist.

- object: one of `Prop`.
- amount: about how many there are between the camera and the end of the fog, up to 200.
- width: how wide the area is, from left to right.
- y: how high the ground is. The objects stand on it, whatever their size.
- x: where the middle of the area is.
- gap: nothing is put this close to the middle, half on each side: room for a path.
- min_size: the smallest size. 1x is the size of the image.
- max_size: the biggest size.
- distance: how far ahead the first one is. 0px is at the end of the fog; 1px starts right in front of the camera.
- glow: makes their bright parts shine. 1x is full, 2x at most.

```
Background.scatter(Prop.ICE_SHARD, amount=30, width=900px, gap=300px, min_size=0.5x, max_size=1.5x);
```

> The places are random, but the same in a replay.
> `Background.clear_objects()` stops it, or `stop()` on the `Decoration` it gives back.

See: Decoration, Background.add_object_row, Background.clear_objects, Prop

## Background.add_effect
Starts mist, rain, snow, petals or fireflies in the background, and gives it back.

- effect: one of `Effect`.
- amount: how much of it. 1x is the usual, 2x at most.
- y: how high the ground is. The mist lies on it, and the rest falls to it or flies over it.
- height: how high above the ground it goes. 0px is the effect's usual height: 130px for mist, 640px for what falls, 260px for fireflies.
- over: how long it takes to come. 0 is at once.

```
Background.add_effect(Effect.RAIN, over=3s);
StageEffect mist = Background.add_effect(Effect.MIST, amount=0.6x, height=80px);
```

> There can be 8 at once.
> They are in the corridor, so they move with the camera and disappear in the fog. Enemies, bullets and the player are always over them.
> They stay until `remove()`. `Background.clear_objects()` leaves them there.
> Flat objects (`Prop.LANTERN`...) are drawn over the mist, and under the other effects.
> When the player's Effects option isn't on All, less is drawn: half the drops, and fewer layers of mist.

See: StageEffect, Effect, stageeffect.set_wind, stageeffect.remove, Background.set_haze

## Background.clear_objects
Stops the rows of objects and boxes, and the scatters. The ones already in the corridor go by as usual.

- now: with `true`, those are removed at once too.

```
Background.clear_objects();
```

See: Background.add_object_row

## Background.show_image
Shows a still image instead of the corridor.

- image: one of `Image`, or one of yours from `assets/assets.json`.
- over: how long it takes to appear.

```
Background.show_image(Image.CITY_NIGHT, over=1s);
```

See: Background.show_corridor, Image

## Background.show_corridor
Goes back to the corridor, after `show_image`.

- over: how long it takes.

```
Background.show_corridor(over=1s);
```

See: Background.show_image

## Background.show_spell
Shows a spell card background over everything else in the background.

- backdrop: one of `Backdrop`, or one of yours from `assets/assets.json`.
- over: how long it takes to appear.

```
Background.show_spell(Backdrop.SIGIL, over=30f);
```

> It stays after the card: remove it in `on_end`.

See: Background.hide_spell, on_end

## Background.hide_spell
Removes the background of `show_spell`.

- over: how long it takes.

```
Background.hide_spell(over=30f);
```

See: Background.show_spell

## Background.set_blur
Blurs the background.

- radius: how much. 24px at most, 0px is sharp.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_blur(6px, over=1s);
```

See: Background.set_glow

## Background.set_glow
Makes every bright part of the background shine around itself.

- amount: how strong. 1x is full, 4x at most, 0 is off.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_glow(1.5x, over=2s);
Background.set_glow_size(16px);
```

> To make one object glow and not the rest, use its own `glow=`.

See: Background.set_glow_level, Background.set_glow_size, Background.set_glow_area

## Background.set_glow_level
How bright a part must be to glow. Lower it and more of the background shines.

- level: from 0 (everything) to 1x (only pure white). It's about 0.6x to start with.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_glow_level(0.4x);
```

See: Background.set_glow

## Background.set_glow_size
How far the glow spreads, the objects' own glow too.

- radius: how far. It's 10px to start with.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_glow_size(20px, over=1s);
```

See: Background.set_glow

## Background.set_glow_area
Keeps the glow around one point of the field. It fades toward the edge of the circle.

- at: the middle of the circle, a place on the field.
- radius: its size. 0px glows everywhere.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_glow(2x);
Background.set_glow_area(Field.center, radius=120px);
```

See: Background.set_glow

## Background.set_saturation
How strong the colors of the background are.

- amount: 1x is normal, 0 is black and white, more is stronger.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_saturation(0x, over=2s);
```

See: Background.set_contrast, Background.set_brightness

## Background.set_contrast
The difference between the dark and bright parts of the background.

- amount: 1x is normal, less is flatter.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_contrast(1.3x, over=1s);
```

See: Background.set_saturation

## Background.set_vignette
A shadow around the border of the field.

- amount: how dark, up to 1x. 0 is none.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_vignette(0.8x, over=1s);
Background.set_vignette_color(120, 0, 0);       // red: danger
```

See: Background.set_vignette_size, Background.set_vignette_color

## Background.set_vignette_size
How far the shadow of the border reaches into the field.

- amount: up to 1x, which reaches the middle. It's 0.5x to start with.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_vignette_size(0.8x, over=5s);      // closes in
```

See: Background.set_vignette

## Background.set_vignette_color
The color of the shadow around the border. It's black to start with.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255.
- over: how long the change takes.

```
Background.set_vignette_color(0, 40, 120, over=1s);
```

See: Background.set_vignette

## Background.set_wobble
Makes the background wave, as if it was under water.

- amount: how far it moves. 12px at most, 0px is off.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_wobble(4px, over=2s);
```

See: Background.set_wobble_speed

## Background.set_wobble_speed
How fast the waves of `set_wobble` move.

- speed: 32 to start with. Twice as much is twice as fast.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_wobble_speed(64, over=1s);
```

See: Background.set_wobble

## Background.set_haze
Clouds of fog that drift over the background.

- amount: how thick, up to 1x. 0 is none.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_haze(0.6x, over=3s);
Background.set_haze_color(180, 200, 255);
```

See: Background.set_haze_speed, Background.set_haze_color, Background.set_fog

## Background.set_haze_speed
How fast the clouds of `set_haze` drift.

- speed: how far every frame. 0.25px to start with, negative goes the other way.
- over: how long the change takes.
- ease: how the change speeds up and slows down.

```
Background.set_haze_speed(-1px, over=1s);
```

See: Background.set_haze

## Background.set_haze_color
The color of the clouds of `set_haze`.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255.
- over: how long the change takes.

```
Background.set_haze_color(180, 200, 255);
```

See: Background.set_haze

# plane

## move_to
Moves the plane across the corridor.

- to: where its middle goes. (0px, 0px) is the middle of the corridor, and y goes up.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Plane water = Background.add_floor(Surface.WATER, y=-300px);
water.move_to((0px, -180px), over=10s, ease=Easing.IN_OUT_SINE);      // the water rises
```

See: Background.add_plane

## set_angle
Turns the plane around the way ahead.

- angle: 0deg is flat, like a floor. 20deg is higher on its right, and 90deg is upright.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Plane deck = Background.add_floor(Surface.WOOD_FLOOR, y=-200px, width=500px);
deck.set_angle(8deg, over=2s, ease=Easing.IN_OUT_SINE);
```

See: Background.add_plane

## set_width
Changes how wide the plane is.

- width: from one edge to the other. 0 is as far as one can see.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Plane path = Background.add_floor(Surface.STONE_FLOOR, y=-200px, width=400px);
path.set_width(120px, over=3s);
```

> From 0 or to 0, it changes at once.

See: plane.set_texture_size

## set_texture
Gives the plane another image.

- surface: one of `Surface`, or one of yours from `assets/assets.json`.
- over: how long the change takes: the old one fades into the new one.
- size: how wide the image is; it's then repeated. 0 stretches it over the plane's width.

```
Plane ground = Background.add_floor(Surface.STONE_FLOOR, y=-200px);
ground.set_texture(Surface.WATER, over=3s);
```

See: plane.set_texture_size, Surface

## set_texture_size
Changes the size of the plane's image, without changing the plane.

- size: how wide the image is; it's then repeated. 0 stretches it over the plane's width.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Plane sky = Background.add_ceiling(Surface.STARS, y=500px);
sky.set_texture_size(900px, over=4s);
```

> From 0 or to 0, it changes at once.

See: plane.set_width

## set_opacity
Makes the plane more or less see-through.

- opacity: 1x is solid, 0x can't be seen.
- over: how long it takes. 0 is at once.

```
Plane water = Background.add_floor(Surface.WATER, y=-200px, opacity=0x);
water.set_opacity(1x, over=2s);
```

See: plane.remove, Background.hide_side

## set_tint
Colors the plane: its image is multiplied by this color.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255. (255, 255, 255) is the image as it is.
- over: how long it takes. 0 is at once.

```
Plane water = Background.add_floor(Surface.WATER, y=-200px);
water.set_tint(255, 90, 90, over=3s);
```

> A tint only darkens: `Background.set_brightness` lights up the whole background.

See: Background.set_brightness

## set_scroll
Makes the plane's image slide on its own, besides the travel of the camera.

- speed: how far it goes each frame: x across the plane, y toward the camera. (0px, 0px) stops it.
- over: how long it takes to get to that speed. 0 is at once.

```
Plane clouds = Background.add_floor(Surface.WATER, y=-400px, texture_size=600px);
clouds.set_scroll((1px, 0.5px), over=2s);
```

> On a wall, x is upward.

See: Background.set_speed

## set_glow
Makes the bright parts of the plane shine.

- amount: 0x is none, 1x is full, up to 2x.
- over: how long it takes. 0 is at once.

```
Plane sky = Background.add_ceiling(Surface.STARS, y=500px);
sky.set_glow(1x, over=1s);
```

See: Background.set_glow

## remove
Fades the plane out, then removes it.

- over: how long it takes. 0 is at once.

```
Plane water = Background.add_floor(Surface.WATER, y=-200px);
wait(10s);
water.remove(over=2s);
```

See: plane.set_opacity

# decoration

## move_to
Moves the object across the corridor. It keeps coming closer with the corridor's speed.

- to: where its middle goes. (0px, 0px) is the middle of the corridor, and y goes up.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Decoration cloud = Background.add_object(Prop.CLOUD, at=(-200px, 80px));
cloud.move_to((200px, 80px), over=8s, ease=Easing.IN_OUT_SINE);
```

> A row or a scatter moves all together. A scatter's place is the middle of its ground.

See: decoration.set_speed

## set_size
Makes the object bigger or smaller.

- size: 1x is the size of its image, or of a box as it was made.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Decoration shard = Background.add_object(Prop.ICE_SHARD, at=(0px, 0px), distance=800px);
shard.set_size(3x, over=2s, ease=Easing.OUT);
```

> A scatter keeps its different sizes: they're all multiplied.

See: Background.scatter

## set_angle
Tilts the object.

- angle: 0deg is upright, 90deg lies on its right side.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Decoration pillar = Background.add_object(Prop.PILLAR, at=(-120px, -60px), distance=700px);
pillar.set_angle(70deg, over=1s, ease=Easing.IN);      // it falls
```

See: decoration.set_facing

## set_facing
Turns the object around itself, like a door.

- facing: 0deg faces the camera, 90deg shows its side.
- over: how long it takes. 0 is at once.
- ease: how the change speeds up and slows down.

```
Decoration box = Background.add_box(Surface.BRICK_WALL, at=(0px, 0px), width=80px, height=80px, depth=80px);
box.set_facing(720deg, over=6s);      // two turns
```

> A flat picture can't be seen from its side: it vanishes at 90deg.

See: decoration.set_angle

## set_opacity
Makes the object more or less see-through.

- opacity: 1x is solid, 0x can't be seen.
- over: how long it takes. 0 is at once.

```
Decoration mist = Background.scatter(Prop.CLOUD, amount=12, width=1000px);
mist.set_opacity(0.4x);
```

See: decoration.remove

## set_tint
Colors the object: its image is multiplied by this color.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255. (255, 255, 255) is the image as it is.
- over: how long it takes. 0 is at once.

```
Decoration lanterns = Background.add_object_row(Prop.LANTERN, at=(-140px, 0px), spacing=200px);
lanterns.set_tint(255, 80, 80, over=2s);
```

See: decoration.set_glow

## set_glow
Makes the bright parts of the object shine.

- amount: 0x is none, 1x is full, up to 2x.
- over: how long it takes. 0 is at once.

```
Decoration lantern = Background.add_object(Prop.LANTERN, at=(0px, 40px), distance=700px);
lantern.set_glow(1.5x, over=1s);
```

See: Background.set_glow

## set_speed
Makes the object go along the corridor on its own, besides the travel of the camera.

- speed: how far it goes each frame. It goes away from the camera, or toward it if it's negative.
- over: how long it takes to get to that speed. 0 is at once.

```
Decoration shard = Background.add_object(Prop.ICE_SHARD, at=(100px, 0px));
shard.set_speed(-3px, over=1s);      // it rushes toward the camera
```

> With the corridor's own speed, it stays in front of the camera.

See: Background.set_speed

## stop
Stops a row or a scatter: nothing new comes, and the ones already there go by as usual.

```
Decoration pillars = Background.add_object_row(Prop.PILLAR, at=(-150px, 0px), spacing=200px);
wait(10s);
pillars.stop();
```

> It does nothing on a single object.

See: decoration.remove, Background.clear_objects

## remove
Fades the object out, then removes it.

- over: how long it takes. 0 is at once.

```
Decoration cloud = Background.add_object(Prop.CLOUD, at=(0px, 100px), distance=600px);
cloud.remove(over=2s);
```

See: decoration.set_opacity, decoration.stop

# stageeffect

## set_amount
Changes how much of the effect there is.

- amount: 1x is the usual, 0x is none, 2x at most.
- over: how long it takes. 0 is at once.
- ease: how the change goes.

```
StageEffect mist = Background.add_effect(Effect.MIST, amount=0.4x);
wait(10s);
mist.set_amount(1x, over=4s);      // it gets thicker
```

> At 0x it's still there, and can come back. To be done with it, use `remove()`.

See: Background.add_effect, stageeffect.remove

## set_height
Changes how high above its ground the effect goes.

- height: from the ground to the top.
- over: how long it takes. 0 is at once.
- ease: how the change goes.

```
StageEffect mist = Background.add_effect(Effect.MIST, height=60px);
mist.set_height(300px, over=6s);      // it rises
```

See: Background.add_effect

## set_wind
Pushes the effect: the mist drifts, the rain slants, the petals fly.

- speed: how far it goes each frame: x to the right, y toward the camera. (0px, 0px) is no wind.
- over: how long it takes to get to that speed. 0 is at once.

```
StageEffect petals = Background.add_effect(Effect.PETALS);
petals.set_wind((2px, 0.5px), over=2s);
```

> At first the mist, the petals and the snow drift slowly to the right, and the rain falls a little to the left.

See: Background.add_effect

## set_tint
Changes the effect's color.

- red: 0 to 255.
- green: 0 to 255.
- blue: 0 to 255.
- over: how long it takes. 0 is at once.

```
StageEffect mist = Background.add_effect(Effect.MIST);
mist.set_tint(217, 178, 184, over=3s);      // a warm one
```

See: Background.set_fog_color

## remove
Less and less of the effect, then it's removed.

- over: how long it takes. 0 is at once.

```
StageEffect rain = Background.add_effect(Effect.RAIN);
wait(20s);
rain.remove(over=3s);
```

See: stageeffect.set_amount
