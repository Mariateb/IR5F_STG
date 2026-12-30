# values

## This
The object of the class being written: the enemy running the script, the boss in an attack, the bullet in a `Bullet` class, the pattern in a `Pattern`. Written alone it's a point, the place where it is.

Everything that belongs to it is written after `This.`: what the engine knows (`This.hp`, `This.x`), the fields and methods of its class (`This.phase`, `This.fire_spiral(2px)`), and who it belongs to (`This.boss`, `This.parent`, `This.stage`). A name alone is always a variable of the method, a parameter, a constant or something built in, so the two never get mixed up. A variable with the name of a field still gives a warning, which `// ok: shadow` silences (see `warnings`).

```
class Fairy : Enemy {
	int anger = 0;                                   // a field

	void main() {
		// A variable of main: another one
		int anger = 3;                               // ok: shadow
		This.anger += anger;                         // the field gets 3
		This.fire_spiral(2px);                       // a method of the class
		move_to(This + (40px, 0px), 30f);            // where it is
	}

	void fire_spiral(Length speed) {
		Rice.fire_ring(8, speed=speed, at=This + (0px, 20px));
	}
}
```

> In a pattern, `This.x` and `This.y` are where whoever runs it is.

See: This.x, This.hp, This.parent, This.boss

## This.x
Where it is across the field. 0px is the left side, and 384px the right one.

```
Angle away = This.x < Field.center.x ? 180deg : 0deg;
```

> It can only be read: to move, use `move_to`.

See: This.y, move_to

## This.y
Where it is down the field. 0px is the top, and 448px the bottom.

See: This.x, move_to

## This.hp
The HP it has left. In an attack of a boss it's the attack's own, even when it shares a health bar.

```
Frames gap = This.hp > 1000 ? 30f : 15f;       // faster as it gets weaker
Rice.fire_ring(16, speed=2px);
wait(gap);
```

> It can only be read: `set_hp` changes it.

See: set_hp, on_hp, setting.hp

## This.age
How long the enemy has been there. In a shot type or a bomb, how long its `main` has been running.

```
if (This.age > 10s) { disappear(); }
```

See: time_left

## This.is_summoned
Whether another enemy made it appear with `summon`. If it's true, it has a `This.parent`.

```
if (This.is_summoned) { orbit_parent(50px, 0deg, spin=2deg); }
```

See: summon, This.parent

## This.is_moving
Whether it's still on its way, with `move_to`, `move_along` or `move_randomly`.

```
move_to((192px, 120px), 60f);
while (This.is_moving) {
	Rice.fire(Direction.DOWN, speed=2px);      // a trail
	wait(5f);
}
```

See: wait_for_move

## This.angle
The direction the enemy is going, without its gravity.

```
Rice.fire(This.angle + 180deg, speed=1px);      // behind it
```

See: This.speed, set_angle

## This.speed
How far the enemy goes every frame, without its gravity.

See: This.angle, set_speed

## This.is_on_ground
Whether it stands on something solid. It needs `hits_walls` to stay there.

```
wait_until(This.is_on_ground);
move(-90deg, speed=4px);                        // jumps
```

See: setting.hits_walls, setting.gravity

## This.parent
The enemy that summoned this one, as a point: where it is. `This.parent.hp` is its HP. For an enemy that wasn't summoned, it's itself.

```
Rice.fire(angle_to(This.parent) + 180deg, speed=2px);      // away from it
```

See: summon, orbit_parent

## This.parent.x
Where the enemy that summoned this one is, across the field.

See: This.parent

## This.parent.y
Where the enemy that summoned this one is, down the field.

See: This.parent

## This.parent.hp
The HP of the enemy that summoned this one. A familiar can get angrier as its boss gets weaker.

```
Length speed = This.parent.hp < 500 ? 4px : 2px;
Rice.fire(angle_to_player, speed);
```

See: This.parent

## This.boss
The boss of the fight, from any script: a familiar, a fairy, the stage. Written alone, it's the point where it is. In an attack, `This.boss.name` also reads the fields of its boss's class.

```
if (This.boss.is_alive) { move_to(This.boss + (0px, 40px), 60f); }
```

> Check `This.boss.is_alive` first: reading the rest when there's no boss is an error.

See: This.boss.is_alive, Boss

## This.boss.x
Where the boss is across the field.

See: This.boss

## This.boss.y
Where the boss is down the field.

See: This.boss

## This.boss.hp
The HP the boss has left on its health bar.

See: This.boss, This.hp

## This.boss.is_alive
Whether there's a boss. A stage waits for the end of a fight with it.

```text
spawn(Clockmaker);
wait_until(!This.boss.is_alive);
```

See: Stage, This.boss

## Player
The player. Written alone, it's the point where they are.

```
Rice.fire_ring(12, speed=1px, at=Player + (0px, -100px));
Orb.fire(angle_to(Player), speed=2px);
```

It takes the orders of an enemy: `move`, `move_to`, `move_along`, `move_randomly`, `orbit`, `curve`, `accelerate`, `turn`, `set_angle`, `set_gravity`, `set_bounces` and `stop_moving`.

```
Player.set_gravity(0.15px);                     // falls, and can still move
wait(5s);
Player.move_to(Field.center, 60f);              // the keys wait until the end
wait_until(!Player.is_moving);
```

> The keys work on top of the order, except on a path. `Player.take_control()` takes them away altogether.
> The player stays where they can go, and walls stop them. `set_bounces` bounces off both.
> It stops when the enemy that asked for it is gone, and when the player loses a life.

See: angle_to_player, distance_to_player

## Player.lives
How many lives the player has left after this one. It can be changed, in an enemy or a stage: `Player.lives = 1;`.

```
int rings = Player.lives == 0 ? 2 : 3;      // gentler on the last one
```

See: on_player_hit

## Player.bombs
How many bombs the player has left. It can be changed, in an enemy or a stage: `Player.bombs = 1;`.

See: on_player_bomb, Player.is_bombing

## Player.is_bombing
Whether a bomb is going on.

```
wait_until(!Player.is_bombing);
```

See: on_player_bomb

## Player.graze
How many bullets the player has grazed since the start of the game.

See: on_graze

## Player.x
Where the player is across the field.

```
move_to((Player.x, 80px), 40f);      // gets over the player
```

See: Player

## Player.y
Where the player is down the field.

See: Player

## angle_to_player
The direction of the player, to aim at them. It's measured from the enemy, from the bullet in `on_burst`, and from `at=` in the arguments of a shot that has one.

```
Rice.fire(angle_to_player, speed=3px);
Rice.fire_fan(5, angle_to_player, spread=40deg, speed=2px, at=(40px, 40px));
```

> It's read at that moment. Kept in a variable, it doesn't follow the player.

See: angle_to, distance_to_player

## distance_to_player
How far the player is.

```
if (distance_to_player < 80px) {
	Rice.fire_ring(20, speed=3px);      // too close
}
```

See: distance_to, setting.burst_near_player

## Field.center
The middle of the field, a point.

```
move_to((Field.center.x, 100px), 60f);
```

See: Field, Point

## Field.center.x
The middle of the field across: 192px.

See: Field.center

## Field.center.y
The middle of the field down: 224px.

See: Field.center

## Field.width
How wide the field is: 384px.

```
Length x = random(20px, Field.width - 20px);
```

See: Field.height

## Field.height
How high the field is: 448px.

See: Field.width

## time_left
How much time the attack has left.

```
int amount = time_left < 10s ? 30 : 20;
Rice.fire_ring(amount, random_angle(), speed=2px);
```

> To change the attack at a precise moment, use `on_time_left`.

See: on_time_left, setting.time

## difficulty
The difficulty of the game, from `Difficulty.EASY` to `Difficulty.LUNATIC`.

```
if (difficulty >= Difficulty.HARD) { Rice.fire_ring(30, speed=3px); }
```

To choose a number, write the four values with `|` between them: easy, normal, hard, lunatic.

```
Rice.fire_ring(12 | 16 | 20 | 26, speed=2px);
```

See: choose_by_difficulty, Difficulty

## enemy_count
How many other enemies there are, without counting this one.

```
wait_until(enemy_count == 0);      // the wave is over
```

See: wait_until, Stage

## Player.input_x
Which way the player pushes: `-1` left, `1` right, `0` neither.

See: Player.input_y, on_player_move

## Player.input_y
Which way the player pushes: `-1` up, `1` down, `0` neither.

See: Player.input_x

## Player.speed
How far the player goes in a frame now: less when focused, and changed by `Player.set_speed`.

See: Player.set_speed, on_player_move

## Player.is_on_ground
Whether the player stands on something solid: a wall, or the bottom of the field.

See: on_player_move, place_wall

## Player.is_moving
Whether a script is taking the player somewhere, with `Player.move_to`, `Player.move_along` or `Player.move_randomly`.

```
Player.move_to(Field.center, 60f);
wait_until(!Player.is_moving);
```

See: Player, Player.take_control

## Player.score
The score. It can be changed.

```
Player.score += 10000;
```

## Camera
The point of the level at the top left of the field.

See: level_point, Camera.move_to

## Camera.x
How far the camera is from the left of the level.

See: Camera, level_point

## Camera.y
How far the camera is from the top of the level.

See: Camera, level_point

## Map.width
How wide the level is. Without a map, as wide as the field.

See: load_map

## Map.height
How high the level is. Without a map, as high as the field.

See: load_map

## Rules.can_bomb
Whether the player can bomb. The rules go back to normal with the next stage.

```
Rules.can_bomb = false;
Rules.graze_points = 2000;
```

See: Rules.can_shoot

## Rules.can_shoot
Whether the player can shoot.

See: Rules.can_bomb

## Rules.can_focus
Whether the focus key slows the player down.

See: Rules.can_bomb

## Rules.graze_points
How many points a grazed bullet gives. 500 normally.

See: Player.graze

## Rules.collect_line
How high the player has to go for every item to come to them: the `y` of the line.

```
Rules.collect_line = 200px;
```

See: Rules.can_bomb

## Rules.death_power_loss
How much power a lost life costs: `100` is 1.00.

See: Player.power

## Player.is_focused
Whether the player holds the focus button, to move slowly. Shot types use it to shoot straighter, and an enemy can react to it.

```text
if (Player.is_focused) {
	Needle.fire(Direction.UP, speed=20px);
}
```

See: ShotType

## Player.power
The player's power, in hundredths: 0 to 400, which is shown as 4.00. It can be changed, in an enemy or a stage: `Player.power = 1;`.

See: Player.option_count

## Player.option_count
How many options the player has: one for each full 1.00 of power, 4 at most.

See: Option

## Player.options
The player's options, to go over with `for`. It's only for shot types and bombs.

```text
for (Option option in Player.options) {
	Needle.fire(Direction.UP, speed=20px, at=option);
}
```

See: Option, for

## FOREVER
For `bounces`, `wraps` and `set_bounces`: as many times as it takes.

```
set_bounces(FOREVER);
```

See: setting.bounces, setting.wraps

# event_values

## This
The bullet that burst or bounced, as a point: where it is.

```
class Seed : Bullet {
	shape = Shape.ORB;
	color = Color.RED;
	void main() { wait(30f); burst(); }
	void on_burst() { Rice.fire(0deg, speed=2px, at=This + (10px, 0px)); }
}
```

See: on_burst, on_bounce

## This.x
Where the bullet is across the field.

See: on_burst

## This.y
Where the bullet is down the field.

See: on_burst

## This.angle
The direction the bullet was flying in. After a bounce, it's the new one.

```
class Splitter : Bullet {
	shape = Shape.ORB;
	color = Color.RED;
	void main() { wait(30f); burst(); }
	void on_burst() { Rice.fire_fan(3, This.angle, spread=40deg, speed=This.speed); }
}
```

See: on_burst, event.This.speed

## This.speed
The speed the bullet had.

See: on_burst, event.This.angle

## This.value
In `on_burst`, the number given to `burst()` or `burst_repeatedly()`, or the class's `touch_value`. In `on_bounce`, how many bounces the bullet has left.

```
class Ball : Bullet {
	shape = Shape.ORB;
	color = Color.RED;
	bounces = 3;
	void on_bounce() {
		if (This.value == 0) { Rice.fire_ring(8, speed=1.5px); }      // the last one
	}
}
```

See: step.burst, on_bounce

## This.color
The bullet's color, to give it to the ones it makes: `color=This.color`.

See: on_burst, Color

## This.length
For a curved laser, how long its trail is, in frames.

See: fire_curved_laser

# math

## random
A random value between two, both included. It's of their type: two lengths give a length.

- low: the smallest it can be.
- high: the biggest.

```
wait(random(20f, 40f));
Rice.fire(angle_to_player + random(-10deg, 10deg), speed=random(1px, 3px));
```

> The same game with the same buttons gives the same numbers, so replays work.

See: random_angle, random_from

## random_angle
A random direction, anywhere around.

```
Rice.fire_ring(20, random_angle(), speed=2px);
```

See: random

## random_from
One of the values of a list, at random.

- list: the name of a list. If it can change and is empty, the result is 0, or nobody.

```
Color[] colors = [Color.RED, Color.WHITE, Color.PINK];
Rice.fire(random_angle(), speed=2px, color=random_from(colors));
```

See: random, in

## choose_by_difficulty
One of four values, depending on the difficulty. `easy | normal | hard | lunatic` is the short way to write it.

- easy: the value in easy.
- normal: in normal.
- hard: in hard.
- lunatic: in lunatic.

```
int amount = choose_by_difficulty(12, 16, 20, 26);
int same_amount = 12 | 16 | 20 | 26;
```

See: difficulty

## angle_to
The direction of a point from here. "Here" is the enemy, or the bullet in `on_burst`.

- target: a point, or an enemy kept in a variable.

```
Enemy left = summon(Fairy, at=(60px, 100px));
Rice.fire(angle_to(left), speed=2px);
Rice.fire(angle_to(Field.center), speed=2px);
```

See: angle_to_player, distance_to

## distance_to
How far a point is from here.

- target: a point, or an enemy kept in a variable.

```
wait_until(distance_to(Field.center) < 40px);
```

See: distance_to_player, angle_to

## offset
How far to go in a direction, as a point to add to another: "80px away, at 45 degrees".

- angle: the direction.
- distance: how far.

```
for (Angle a in circle(8)) {
	Orb.fire(a, speed=1px, at=Player + offset(a, 100px));      // around the player
}
```

See: Point, sin, cos

## sqrt
The square root, without what's after the decimal point: `sqrt(50)` is 7.

- value: a whole number. Below 0, the result is 0.

```
int rings = sqrt(enemy_count * 4);
```

See: distance_to, abs

## lerp
A value between two others. `0x` gives the first one, `1x` the second, `0.5x` the middle. Below 0 or above `1x`, it goes past them.

- from: the value at `0x`.
- to: the value at `1x`.
- amount: how far from the first to the second.

```
for (int i = 0; i < 10; i++) {
	Rice.fire_ring(12, speed=lerp(1px, 4px, i * 0.1x));
	wait(6f);
}
```

> With `ease`, it doesn't go evenly: `lerp(1px, 4px, ease(i * 0.1x, Easing.IN))`.

See: ease, clamp

## ease
Bends an amount that goes from `0x` to `1x`: slow at first, slow at the end, with a bounce... It's what `ease=` does in the movements, for anything else.

- amount: from `0x` to `1x`. Outside, it's taken back to the nearest.
- easing: how it goes, one of `Easing`.

```
for (int i = 0; i < 20; i++) {
	Orb.fire(lerp(0deg, 180deg, ease(i * 0.05x, Easing.IN_OUT_SINE)), speed=2px);
	wait(3f);
}
```

See: lerp, Easing

## abs
The value without its minus sign.

- value: a number, a length, an angle...

```
Length gap = abs(This.x - Player.x);
```

See: max

## min
The smaller of two values.

- a: the first.
- b: the second.

```
int amount = min(10 + This.age / 1s, 30);      // one more every second, up to 30
```

See: max, clamp

## max
The bigger of two values.

- a: the first.
- b: the second.

```
Length speed = max(1px, 4px - distance_to_player / 100);
```

See: min, clamp

## clamp
The value, but never under `low` or over `high`.

- value: the value.
- low: the smallest allowed.
- high: the biggest allowed.

```
move_to((clamp(Player.x, 60px, 324px), 100px), 60f);      // follows the player, but not into the corners
```

See: min, max

## sin
A wave that goes between `-length` and `length` as the angle turns. It's also how far down a step of this length goes in that direction.

- angle: where on the wave. A full wave is 360deg.
- length: how high the wave is.

```
Angle phase = 0deg;
repeat 60 {
	Rice.fire(Direction.DOWN, speed=2px, at=This + (sin(phase, 60px), 0px));      // a wavy curtain
	phase += 6deg;
	wait(2f);
}
```

See: cos, offset

## cos
The same wave as `sin`, a quarter of a turn earlier: it starts at `length`. It's also how far right a step of this length goes in that direction.

- angle: where on the wave. A full wave is 360deg.
- length: how high the wave is.

```
Length speed = 2px + cos(This.age / 1f * 3deg, 1px);
```

See: sin, offset

## Player.is_pressed
Whether the player pressed a key on this frame. Holding it doesn't count: once per press.

- key: which one, one of `Key`.

```
if (Player.is_pressed(Key.FOCUS)) { play_sound(Sound.TWINKLE); }
```

See: Player.is_held, Key

## Player.is_held
Whether the player is holding a key.

- key: which one, one of `Key`.

```
wait_until(!Player.is_held(Key.SHOOT));
```

See: Player.is_pressed, Key

## get_kept_value
The number kept under a name by `keep_value`, in this stage or one before.

- name: its name, in quotes.
- start: what it gives if nothing was kept.

```
int keys = get_kept_value("keys", 0);
```

See: keep_value, go_to

# constants

## HealthBar
Where a health bar is. `TOP`: a bar over the field; several are one under the other. `AROUND`: a ring around the enemy. `ABOVE`: a small bar over the enemy, that follows it. `HIDDEN`: there's none.

See: setting.health_bar

## BarStyle
How a health bar shows the attacks that share it. `COLORS`: each has its color, pink for a non-spell, then red, purple, blue, teal and green for the cards. `NOTCHES`: the bar is red, with a blue notch where each attack to come starts. The phases of a `FinalCard` are shown the same way.

See: setting.bar_style

## BounceFrom
What part of a bullet bounces. `CENTER`: its middle. `EDGE`: the edge of its picture.

See: setting.bounce_from

## NextAttack
When the bosses of a team go to their next attacks. `ALL_DOWN`: once they are all down. `ONE_DOWN`: as soon as one is.

See: BossTeam, setting.next_attack

## Shape
The shapes of bullets. Each has its image and its hitbox, from a 2.4px radius for the small ones to 20px for the `HUGE_` ones, which are drawn 64px wide. Yours are added in `assets/assets.json`.

See: setting.shape

## Color
The colors of bullets.

See: setting.color

## Easing
How a movement or a change speeds up and slows down on its way. `LINEAR` keeps the same speed. `IN` starts slowly, `OUT` ends slowly, and `IN_OUT` does both. `SINE` is gentle and `CUBIC` strong. `BACK` goes a little too far and comes back.

```
move_to((192px, 100px), 60f, Easing.OUT_CUBIC);
```

See: move_to

## Rotation
How a bullet's image turns. `AIMED` follows its direction, `FIXED` keeps the angle of `rotation_angle`, `SPIN` and `SPIN_REVERSE` turn by `rotation_angle` every frame, and `NONE` never turns.

See: setting.rotation

## Speed
Usual times for `spawn_time` and `fade`: `FAST` is 8 frames, `NORMAL` 16, and `SLOW` 32.

```
clear_bullets(fade=Speed.SLOW);
```

See: setting.spawn_time, clear_bullets

## Along
Where the bullets of `fire_along` fly. `ACROSS`: off the curve, to its side. `ALONG`: the way the curve goes. `OUTWARD`: away from the enemy. `EXPAND`: the same, but the far ones faster, so the shape grows without changing. `PARALLEL`: all in the direction of `angle`. `AT_PLAYER`: each at the player.

See: fire_along

## Wall
The sides of the field. `SIDES` is left and right, `TOP_BOTTOM` top and bottom.

See: setting.walls

## Touch
What a bullet can react to: the enemies' lasers, or their bullets.

See: setting.touch

## Reaction
What a bullet does when it touches something. `REFLECT`: it bounces off. `BURST`: it runs its `on_burst` and disappears.

See: setting.reaction

## Sound
The sounds, with yours from `assets/assets.json`. `ATTACK_DARK`, `ATTACK_MID` and `ATTACK_BRIGHT` are for volleys, `CHARGE` for what comes before a big one, and `CAUTION` for a warning.

```
play_sound(Sound.CHARGE);
```

See: play_sound

## Music
Your music, from `assets/assets.json`. The engine comes with none: the reference says how to add yours.

See: play_music

## Side
The sides of the corridor in the background. `WALLS` is left and right.

See: Background.set_texture

## Surface
What the sides of the corridor and the boxes can be covered with, with yours from `assets/assets.json`.

See: Background.set_texture, Background.add_box

## Prop
The objects that can be put in the corridor, with yours from `assets/assets.json`. A pillar is a solid box, the others are flat.

See: Background.add_object

## Effect
What `Background.add_effect` can put in the background: `MIST`, `RAIN`, `SNOW`, `PETALS` and `FIREFLIES`.

See: Background.add_effect

## Image
Still backgrounds, with yours from `assets/assets.json`.

See: Background.show_image

## Backdrop
Backgrounds for spell cards, with yours from `assets/assets.json`.

See: Background.show_spell

## Direction
Four angles with a name: `RIGHT` is 0deg, `DOWN` 90deg, `LEFT` 180deg, `UP` 270deg.

```
move(Direction.DOWN, speed=2px);
```

See: Angle

## Difficulty
The four difficulties, to compare with `difficulty`.

```
if (difficulty == Difficulty.LUNATIC) { Rice.fire_ring(40, speed=3px); }
```

See: difficulty

## Around
What a bullet with `orbit_spin` circles around. `FIRING_POINT`: where it was fired. `ENEMY`: the enemy, following it. `BULLET`: the bullet that burst, in an `on_burst`.

See: setting.orbit_around

## Look
What enemies look like, with yours from `assets/assets.json`, which can be animated. `INVISIBLE` isn't drawn.

```
set_look(Look.FAIRY_RED);
```

See: setting.look, set_look

## Portrait
The portraits of dialogues, all from `assets/assets.json`: each has an image per face.

See: setting.portrait, show_portrait, Face

## Face
The faces of the portraits. Any other name in capitals given to a portrait in `assets/assets.json` is one too. A portrait without that face shows its `NORMAL` one.

```
This.boss.say("You again?", face=Face.SURPRISED);
```

See: say, Portrait

## Layer
The parts of the picture, for the effects of `Screen`. `EVERYTHING` is all of them together.

See: Screen.blur

## Key
The player's keys: the arrows, and what they do (`SHOOT`, `FOCUS`, `BOMB`, `CHARGE`), whatever key it is on the keyboard.

See: Player.is_pressed, Player.is_held

## WallEffect
What a wall does to the enemies' bullets. `STOP`: they disappear. `BOUNCE`: they bounce off. `PASS`: they go through.

See: place_wall, setting.bullets
