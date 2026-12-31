extends RefCounted
class_name StgLibrary

# ---------------------------------------------------------------------------
# Everything the .ir5f language knows by name: the classes a script can extend
# and their settings, constants, values, functions and bullet steps. The
# compiler (StgCompiler) only reads these tables, so adding something to the
# language is usually one line here, plus its description in
# tools/docs/.
#
# Names: what does something starts with a verb (fire_ring, play_sound), what
# gives a value is named after it (random, angle_to), a yes or no starts with
# is_, a method the engine calls starts with on_.
#
# A function: "name": ["type param, type param=default", "ECL to write"]
#   A third text is the ECL for a class that extends Curve: its CRV is already written.
#   {param} is replaced by the argument (a point gives its two numbers).
#   Defaults are written in ECL, not in the .ir5f language.
#   A line starting with "?a|b " is only written if a or b was given.
#
# Types: int, Length (px), Angle (deg), Frames (f or s), Scale (x, 1x = 256),
# Point, Curve (a Bezier or a class that extends Curve), class (a Bullet class), or the name of a table in NAMES.
# ---------------------------------------------------------------------------

# Types a variable can have, besides the tables in NAMES
const VALUE_TYPES := ["int", "Length", "Angle", "Frames", "Scale"]

# What each type looks like (error messages)
const UNIT_HINTS := {
	"int": "a whole number, like 12",
	"Length": "a length, like 2px",
	"Angle": "an angle, like 90deg",
	"Frames": "a duration, like 30f or 1.5s",
	"Scale": "a scale, like 1.5x",
	"Point": "a point, like (10px, 20px) or This",
	"place": "a place, like Player + (6px, -16px)",
	"Bezier": "a curve, like Bezier(p0, p1, p2, p3)",
	"Curve": "a curve, like Bezier(p0, p1, p2, p3) or a class that extends Curve",
	"class": "a Bullet class",
	"Bullet": "a Bullet class, like Spark",
	"Group": "a group of bullets, like Group left; then group=left",
	"Sprite": "a sprite of the character, like Sprite.NEEDLE",
	"Enemy": "an enemy, like summon(Puppet, at=This)",
	"Entity": "an entity, like summon(Door, at=This)",
	"null": "null",
	"Task": "a running method, like start(spiral())",
	"Laser": "a laser, like Light.fire_beam(...)",
	"Plane": "a plane of the background, like Background.add_floor(...)",
	"Decoration": "an object of the background, like Background.add_object(...)",
	"StageEffect": "an effect of the background, like Background.add_effect(...)",
	"percent": "a percentage, like 50%",
	"bool": "true or false",
}

# ---------------------------------------------------------------------------
# Classes: class Fairy : Enemy { look = Look.FAIRY_BLUE; ... }
# ---------------------------------------------------------------------------

# Settings of each kind of class: "type name=default" (the default in ECL)
# How it moves, for everything that isn't fired (bullets have most of them in
# BULLET_SETTINGS, shots in SHOT_SETTINGS). See StgCompiler.write_movement
const MOVEMENT := "Length acceleration=0, Frames acceleration_time=0, Length max_speed=0, Angle turn=0, Frames turn_time=0, " \
	+ "Length gravity=0, Angle gravity_angle=1024, int bounces=0, int wraps=0, Wall walls=ALL, bool hits_walls=0"
const ENEMY_SETTINGS := "Look look=0, Length radius=-1, Portrait portrait=-1, HealthBar health_bar=0, int hp=10, Point solid_size=0 0, int power_items=1, int point_items=1, int life_pieces=0, " + MOVEMENT
const BOSS_SETTINGS := "text name=, Look look=2, Length radius=-1, Portrait portrait=-1, HealthBar health_bar=1, BarStyle bar_style=0, Point solid_size=0 0, Point position=$CX 28160, " + MOVEMENT
const ATTACK_SETTINGS := "Point position=, int power_items=6, int point_items=10, int life_pieces=0, " + MOVEMENT
# The bool settings of a Stage that are read before it starts, and the ECL of
# each once it isn't its default (OPT, ECLScripts.has_option)
const STAGE_OPTIONS := { "has_difficulty": ["0", "NO_DIFFICULTY"], "full_power": ["1", "FULL_POWER"] }

const CLASSES := {
	"Enemy": ENEMY_SETTINGS,
	"Entity": "Look look=-1, Length radius=4096, HealthBar health_bar=0, Point solid_size=0 0, int hp=0, int power_items=0, int point_items=0, int life_pieces=0, " + MOVEMENT,
	"Item": "Look look=0, Length radius=4096, " + MOVEMENT,
	"Map": "Length tile=8192, Surface wall=-1, WallEffect bullets=0",   # and rows = ["#..F", ...], F = Fairy
	"Boss": BOSS_SETTINGS,   # and bars = [[...], ...]
	"BossTeam": "NextAttack next_attack=0",   # and bosses = [Moon, Sun]
	"NonSpell": "int hp=2000, Frames time=1800, " + ATTACK_SETTINGS,
	"SpellCard": "text name=, text goal=, int hp=2000, Frames time=2400, " + ATTACK_SETTINGS,
	"TimeoutCard": "text name=, text goal=, Frames time=1800, " + ATTACK_SETTINGS,
	"LastWord": "text name=, text goal=, int hp=2000, " + ATTACK_SETTINGS,
	"FinalCard": "text name=, text goal=, int hp=2000, " + ATTACK_SETTINGS,
	"Stage": "text label=, text title=, text subtitle=, bool has_difficulty=1, bool full_power=0",   # what show_title() shows, then how it starts (STAGE_OPTIONS)
	"Pattern": "",   # its fields are its settings
	"Dialogue": "bool is_interactive=1, Frames line_time=0, Point offset=0 0",   # a pattern whose say() waits for the shoot key, or its time
	"Curve": "Angle start=0, Angle end=4096",   # what t goes from and to. Its fields are settings too
	"Bullet": BULLET_SETTINGS,
	"PlayerShot": SHOT_SETTINGS,
	"ShotType": "text name=",   # and bomb = a Bomb class
	"Bomb": "text name=, Frames duration=150, Frames invincibility=210, Scale player_speed=256",
}
# Names that changed: old -> new
const RENAMED := { "curve_path": "curve", "follow": "move_along" }
const ATTACKS := ["NonSpell", "SpellCard", "TimeoutCard", "LastWord", "FinalCard"]
const UNTIMED := ["LastWord", "FinalCard"]   # the attacks without a time
const ENEMY_SIDE := ["Enemy", "Entity", "Item", "Boss", "BossTeam", "NonSpell", "SpellCard", "TimeoutCard", "LastWord", "FinalCard", "Stage"]
const TEAM_CARD := "TeamCard"   # an interface of the language: class Eclipse : SpellCard, TeamCard. Any type of attack, for a whole BossTeam
const PATTERNS := ["Pattern", "Dialogue"]   # what run() takes
const PLAYER_SIDE := ["ShotType", "Bomb"]
const THINGS := ["Enemy", "Entity", "Item"]   # what stands on the field, besides bosses
const ENEMY_KINDS := ["Enemy", "Entity", "Item", "Boss", "BossTeam"]   # what spawn() takes, with the attacks
# In the tree, but no class can extend them: name -> why
const CLOSED_CLASSES := {
	"Object": "write class {class} : Entity (an Object is what bullets, lasers, shots and entities all are)",
	"Laser": "a laser is fired from a Bullet class: class {class} : Bullet, then {class}.fire_laser(...)",
	"Player": "the player's character is a file of its own (assets/player)",
}

# What an enemy, an attack or a stage does when something happens to the player:
# in the order of ECLNames.PlayerEvents (EPL)
const COMMON_METHODS := ["on_player_hit", "on_player_bomb", "on_graze", "on_player_bounce", "on_player_move", "on_draw"]   # then MOVE_HOOK and DRAW_HOOK

# Methods the engine calls by itself: none of them takes parameters (but get_point
# and the ones of ENGINE_PARAMS)
const ENGINE_METHODS := {
	"Enemy": ["main", "on_death", "on_shot", "on_touch", "on_bounce"] + COMMON_METHODS,
	"Entity": ["main", "on_death", "on_shot", "on_touch", "on_bounce"] + COMMON_METHODS,
	"Item": ["main", "on_collect", "on_bounce"] + COMMON_METHODS, "Map": [],
	"Boss": ["on_start", "on_defeat", "on_touch", "on_bounce"], "BossTeam": ["on_start", "on_defeat"],
	"NonSpell": ["main", "on_end"] + COMMON_METHODS, "SpellCard": ["main", "on_end"] + COMMON_METHODS,
	"TimeoutCard": ["main", "on_end"] + COMMON_METHODS, "LastWord": ["main", "on_end"] + COMMON_METHODS,
	"FinalCard": ["main", "on_end"] + COMMON_METHODS,
	"Stage": ["main"] + COMMON_METHODS, "Pattern": ["main"], "Dialogue": ["main"], "Curve": ["get_point"], "Bullet": ["main", "on_burst", "on_bounce", "on_death", "on_touch"], "PlayerShot": [],
	"ShotType": ["main"], "Bomb": ["main", "on_end"],
}

# What they're given
const ENGINE_PARAMS := { "on_shot": ["int", "void on_shot(int damage)"] }

# A boss between its attacks (frames)
const ATTACK_INTRO := 60          # it goes to its place, then the attack's main starts
const REST_SAME_BAR := 30         # after an attack, before the next one of its bar
const PHASE_REST := 60            # at a notch of a FinalCard, before its next phase
const MAX_PHASES := 5             # of a FinalCard, its main included
const REST_NEXT_BAR := 60         # before the next bar, and before it leaves
const TIMEOUT_HP := 1000          # a timeout card's bar (it can't be shot)
const TEAM_BOSSES := [2, 3]       # how many a BossTeam has, at least and at most (EnemyState.MAX_CARDS)
const MAX_BAR_ATTACKS := 4        # on one bar (the rest of EnemyState.MAX_THRESHOLDS is for their on_hp)

# ---------------------------------------------------------------------------
# Constants: Prefix.NAME
# ---------------------------------------------------------------------------

# Prefix -> [ECLParser's table, names that are different here, their type].
# The type is the prefix itself, unless given: Speed.FAST is a time.
# AssetList's tables also have the names of assets/assets.json.
static var NAMES := {
	"Shape": [AssetList.bullets, { "PELLET": "BULLET" }],
	"Color": [ECLNames.BulletColors, {}],
	"Easing": [ECLNames.Easing, {}],
	"Rotation": [ECLNames.Rotation, { "SPIN_REVERSE": "SPIN_R" }],
	"Speed": [ECLNames.SpawnEffects, {}, "Frames"],
	"Along": [ECLNames.CurveDirections, {}],
	"Wall": [ECLNames.Walls, {}],
	"BounceFrom": [{ "BOUNCE": ECLNames.WallModes.BOUNCE, "BOUNCE_EDGE": ECLNames.WallModes.BOUNCE_EDGE }, { "CENTER": "BOUNCE", "EDGE": "BOUNCE_EDGE" }],
	"Touch": [ECLNames.Targets, {}],
	"Reaction": [ECLNames.Reactions, {}],
	"Sound": [AssetList.sounds, {}],
	"Music": [AssetList.music, {}],
	"Side": [ECLNames.Sides, { "LEFT": "LEFT_WALL", "RIGHT": "RIGHT_WALL", "ALL": "ALL_SIDES" }],
	"Surface": [AssetList.surfaces, {}],
	"Prop": [AssetList.props, {}],
	"Effect": [ECLNames.Weather, {}],
	"Image": [AssetList.images, {}],
	"Backdrop": [AssetList.backdrops, {}],
	# Numbers that aren't names in ECL
	"Direction": [{ "RIGHT": 0, "DOWN": 1024, "LEFT": 2048, "UP": 3072 }, {}, "Angle"],
	"Difficulty": [{ "EASY": 0, "NORMAL": 1, "HARD": 2, "LUNATIC": 3 }, {}, "int"],
	"Around": [{ "FIRING_POINT": 0, "ENEMY": 1, "BULLET": 2 }, {}],
	"Look": [AssetList.looks, {}],   # enemies (a plain number works too)
	"Portrait": [AssetList.portraits, {}],   # in a dialogue
	"NextAttack": [ECLNames.TeamRules, {}],
	"HealthBar": [ECLNames.HealthBars, { "HIDDEN": "BAR_HIDDEN", "TOP": "BAR_TOP", "AROUND": "BAR_AROUND", "ABOVE": "BAR_ABOVE" }],
	"BarStyle": [ECLNames.BarStyles, { "COLORS": "BAR_COLORS", "NOTCHES": "BAR_NOTCHES" }],
	"Face": [AssetList.faces, {}],
	"Layer": [ECLNames.Layers, { "BACKGROUND": "LAYER_BACKGROUND", "LASERS": "LAYER_LASERS", "SHOTS": "LAYER_SHOTS", "ENEMIES": "LAYER_ENEMIES", "PLAYER": "LAYER_PLAYER", "BULLETS": "LAYER_BULLETS", "EVERYTHING": "LAYER_EVERYTHING" }],
	"Key": [{ "UP": 1, "DOWN": 2, "LEFT": 4, "RIGHT": 8, "SHOOT": 16, "FOCUS": 32, "CHARGE": 64, "BOMB": 128 }, {}],   # PlayerState.IN_
	"WallEffect": [TerrainState.Bullets, {}],   # what a wall does to the bullets
}

# ---------------------------------------------------------------------------
# Values: name -> [type, ECL] or ["point", ECL x, ECL y]
# ---------------------------------------------------------------------------

const VALUES := {
	"this": ["Point", "$SELFX", "$SELFY"],
	"this.x": ["Length", "$SELFX"], "this.y": ["Length", "$SELFY"],
	"this.hp": ["int", "$HP"], "this.age": ["Frames", "$T"],
	"this.is_summoned": ["int", "$SLAVE"], "this.is_moving": ["int", "$MOVING"],
	"this.angle": ["Angle", "entity_angle(-1)"], "this.speed": ["Length", "entity_speed(-1)"], "this.is_on_ground": ["int", "on_ground(-1)"],
	"parent": ["Point", "$PARX", "$PARY"],
	"parent.x": ["Length", "$PARX"], "parent.y": ["Length", "$PARY"], "parent.hp": ["int", "$PHP"],
	"boss": ["Point", "$BOSSX", "$BOSSY"],
	"boss.x": ["Length", "$BOSSX"], "boss.y": ["Length", "$BOSSY"],
	"boss.hp": ["int", "$BOSSHP"], "boss.is_alive": ["int", "$BOSS"],
	"Player": ["Point", "$PX", "$PY"],
	"Player.x": ["Length", "$PX"], "Player.y": ["Length", "$PY"],
	"Camera": ["Point", "$CAMX", "$CAMY"], "Camera.x": ["Length", "$CAMX"], "Camera.y": ["Length", "$CAMY"],
	"Map.width": ["Length", "$MAPW"], "Map.height": ["Length", "$MAPH"],
	"Field.center": ["Point", "$CX", "$CY"],
	"Field.center.x": ["Length", "$CX"], "Field.center.y": ["Length", "$CY"],
	"Field.width": ["Length", "$FW"], "Field.height": ["Length", "$FH"],
	"angle_to_player": ["Angle", "$AIM"], "distance_to_player": ["Length", "$DIST"],
	"Player.lives": ["int", "$LIVES"], "Player.bombs": ["int", "$BOMBS"],
	"Player.score": ["int", "$SCORE"],
	"Player.power": ["int", "$POWER"], "Player.graze": ["int", "$GRAZE"],
	"Player.input_x": ["int", "$INX"], "Player.input_y": ["int", "$INY"], "Player.speed": ["Length", "$PSPEED"],
	"Player.is_on_ground": ["int", "$GROUND"], "Player.is_moving": ["int", "is_moving(-2)"],
	"Rules.can_bomb": ["int", "rule(0)"], "Rules.can_shoot": ["int", "rule(1)"], "Rules.can_focus": ["int", "rule(2)"],
	"Rules.graze_points": ["int", "rule(3)"], "Rules.collect_line": ["Length", "rule(4)"], "Rules.death_power_loss": ["int", "rule(5)"],
	"Player.is_focused": ["int", "$FOCUS"], "Player.is_bombing": ["int", "$BOMBING"],
	"time_left": ["Frames", "$TIME"],
	"difficulty": ["int", "$LVL"],
	"enemy_count": ["int", "$ENEMIES"],
	"true": ["int", "1"], "false": ["int", "0"],
	"null": ["null", "0"],
	"FOREVER": ["int", "1000000000"],   # bounces = FOREVER
}

# What can be read from an enemy kept in a variable: Enemy left = summon(...);
# then left.hp. {e} is its number. Gone: is_alive is false, it's read as being
# where the reader is, the rest is 0. Its class's fields too (Puppet left)
const ENEMY_VALUES := {
	"x": ["Length", "enemy_x({e})"], "y": ["Length", "enemy_y({e})"],
	"hp": ["int", "enemy_hp({e})"], "is_alive": ["int", "enemy_alive({e})"],
	"is_moving": ["int", "enemy_moving({e})"], "age": ["Frames", "enemy_age({e})"],
	"angle": ["Angle", "entity_angle({e})"], "speed": ["Length", "entity_speed({e})"], "is_on_ground": ["int", "on_ground({e})"],
}
# The FUNCTIONS it can be told to do: left.move_to(...). And left.start(method)
const ENEMY_ORDERS := ["move_to", "move_along", "move", "curve", "accelerate", "turn", "set_speed", "set_angle", "aim_at_player", "home",
	"set_gravity", "set_bounces", "move_randomly", "set_move_area", "set_solid", "set_anchored",
	"orbit", "orbit_parent", "stop_moving", "set_look", "set_drops", "set_hp", "die", "disappear"]

const TEAM_CARD_ORDERS := ["set_hp", "set_drops", "die"]   # the ones of ENEMY_ORDERS a TeamCard can give itself: it isn't on the field

# What the player can be told to do: Player.move_to(...)
const PLAYER_ORDERS := ["move_to", "move_along", "move", "curve", "accelerate", "turn", "set_angle", "set_gravity", "set_bounces",
	"move_randomly", "orbit", "stop_moving"]

# In a bullet's on_burst, on_bounce and on_death: `this` is the bullet
const BULLET_VALUES := {   # $32...: what the event says (EnemyManager.run_events). The fields of its class come after
	"this": ["Point", "$X", "$Y"],
	"this.x": ["Length", "$X"], "this.y": ["Length", "$Y"],
	"this.angle": ["Angle", "$32"], "this.speed": ["Length", "$33"],
	"this.value": ["int", "$34"], "this.color": ["Color", "$35"],
	"this.length": ["Frames", "$36"],
}

# In shot types and bombs. Places are measured from the player
const PLAYER_VALUES := {
	"Player.is_focused": ["int", "$FOCUS"], "Player.power": ["int", "$POWER"],
	"Player.option_count": ["int", "$OPTIONS"],
	"this.age": ["Frames", "$T"],
	"true": ["int", "1"], "false": ["int", "0"],
}

# Blocks in a method that run later, on their own: name -> [parameters, ECL]
const HOOKS := {
	"on_hp": ["int hp", "ETH {hp} {label} 1"],
	"on_phase": ["int hp", "ETH {hp} {label} 2"],
	"on_time_left": ["Frames time", "ETT {time} {label}"],
	"on_message": ["text message", "EMS {message} {label}"],   # StgCompiler.message_number
}

# The values a script can change: Rules.can_bomb = false; Player.lives = 1;
const SETTABLE := {
	"Rules.can_bomb": "PRL CAN_BOMB", "Rules.can_shoot": "PRL CAN_SHOOT", "Rules.can_focus": "PRL CAN_FOCUS",
	"Rules.graze_points": "PRL GRAZE_POINTS", "Rules.collect_line": "PRL COLLECT_LINE", "Rules.death_power_loss": "PRL DEATH_POWER_LOSS",
	"Player.lives": "PRL SET_LIVES", "Player.bombs": "PRL SET_BOMBS", "Player.power": "PRL SET_POWER", "Player.score": "PRL SET_SCORE",
}

# ---------------------------------------------------------------------------
# Functions
# ---------------------------------------------------------------------------

# Where an area is if at= isn't given: on the enemy (BulletAreas.ON_ENEMY)
const AREA_HERE := "-1073741824 0"
const ZONE := "Length radius=15360, Point size=0 0, Frames time=0, Scale speed=256, Color color=-1, bool burst=0, bool visible=1, Point at=" + AREA_HERE
const ZONE_ECL := "{radius} {size} {time} {speed} {color} {burst} {visible} {at}"

# For everyone, and for bombs
const PLAY_SOUND := "Sound sound, Scale volume=256, Scale pitch=256, Scale speed=256"

# Several enemies at once (StgCalls.write_formation). into: a list they're added to
const ROW := "class who, int amount, Point from, Point to, Frames every=0, Enemy[] into="
const RING := "class who, int amount, Length radius, Point at=$SELFX $SELFY, Angle start_angle=0, Frames every=0, Enemy[] into="
const FORMATIONS := { "spawn_row": ROW, "summon_row": ROW, "spawn_ring": RING, "summon_ring": RING }

# What anyone can say: boss.say(...), Player.show_portrait(). {who}: SPEAKERS,
# or the number of an enemy kept in a variable
const TALK := {
	"say": ["text text, Face face=0, Frames time=0, Point offset=0 0", "DSY {who} {face} {time} {offset} | \"{text}\""],
	"show_portrait": ["Face face=0", "DPO {who} 1 {face}"],
	"hide_portrait": ["", "DPO {who} 0 0"],
	"ask": ["", ""],   # StgCompiler.write_question
}
# How a built-in name is written in a script: the tables keep the compiler's
# spelling (this.hp, boss.hp), scripts write This.hp, This.boss.hp
static func written(name: String) -> String:
	for relative in ["boss", "parent", "stage"]:
		if name == relative or name.begins_with(relative + "."):
			return "This." + name
	if name == "this" or name.begins_with("this."):
		return "This" + name.substr(4)
	return name

# The other way: This.boss.hp -> boss.hp
static func compiler_name(name: String) -> String:
	if name == "This" or name.begins_with("This."):
		name = "this" + name.substr(4)
	for relative in ["boss", "parent", "stage"]:
		if name.begins_with("this." + relative) and (name.length() == 5 + relative.length() or name[5 + relative.length()] == "."):
			return name.substr(5)
	return name

const SPEAKERS := { "": DialogueState.SELF, "this": DialogueState.SELF, "Player": DialogueState.PLAYER, "boss": DialogueState.BOSS, "parent": DialogueState.PARENT }
const TEAM_BOSS := "bosses__"   # This.bosses[1] is bosses__1 in the compiler (StgParser.parse_path)
const MAX_ANSWERS := 4
const MAX_SAY := 140   # letters in a bubble

# Methods of a list that can change. {list}: its number in ECL, T: what it holds
const LIST_METHODS := {
	"add": ["T value", "ARA {list} {value}"],
	"remove": ["T value", "ARR {list} {value}"],
	"remove_at": ["int index", "ARD {list} {index}"],
	"clear": ["", "ARC {list}"],
}

# clear_bullets and clear: with a radius or a size, StgCalls.clear_area
const CLEAR := "Frames fade=0, Length radius=0, Point size=0, Angle angle=0, Point at=0"

const FUNCTIONS := {
	# Movement
	"move_to": ["Point to, Frames over, Easing ease=LINEAR, bool wait=0", "MOV {to} {over} {ease}"],
	"move_along": ["Curve curve, Frames over, Easing ease=LINEAR, bool wait=0", "MBZ {curve} {over} {ease}", "MCR {over} {ease}"],
	"move": ["Angle angle, Length speed, Angle turn=0, Length acceleration=0", "MVS {angle} {speed}\n?turn MCV {turn}\n?acceleration MAC {acceleration}"],
	"curve": ["Angle turn, Frames time=0, bool wait=0", "MCV {turn} {time}"],
	"accelerate": ["Length by, Frames time=0, bool wait=0", "MAC {by} {time}"],
	"turn": ["Angle by", "MTU {by}"],
	"set_speed": ["Length speed", "MSP {speed}"],
	"set_angle": ["Angle angle", "MAN {angle}"],
	"aim_at_player": ["Length speed=0", "MAI {speed}"],
	"home": ["Angle turn, Frames time=0, bool wait=0", "MHO {turn} {time}"],
	"set_gravity": ["Length strength, Angle angle=1024", "MGR {strength} {angle}"],
	"set_bounces": ["int bounces, Wall walls=ALL", "MWL BOUNCE {walls} {bounces}"],
	"move_randomly": ["Length x, Length y, Frames over, Easing ease=LINEAR, bool wait=0", "MRN {x} {y} {over} {ease}"],
	"set_move_area": ["Point from, Point to", "MBD {from} {to}"],
	"orbit": ["Point center, Length radius, Angle angle, Angle spin, Length grow=0", "MVC {center} {radius} {angle} {spin} {grow}"],
	"orbit_parent": ["Length radius, Angle angle, Angle spin, Length grow=0", "MVP {radius} {angle} {spin} {grow}"],
	"stop_moving": ["", "MSO"],
	# Waiting and threads (wait_until, wait_for_move, run, start, stop_other_tasks: StgCompiler)
	"wait": ["Frames time", "PAU {time}"],
	# This enemy
	"set_look": ["Look look, Length radius=-1", "ELK {look} {radius}"],
	"set_drops": ["int power_items, int point_items, int life_pieces=0", "EIT {power_items} {point_items} {life_pieces}"],
	"set_hp": ["int hp", "EHS {hp}"],
	"die": ["", "EHP 0 1"],
	"set_solid": ["Point size", "EWA {size}"],
	"set_anchored": ["bool on=1", "EAN {on}"],
	"disappear": ["", "EDL"],
	# Bullets already fired (one class: Knife.all.freeze(...), GROUP_METHODS)
	"clear_bullets": [CLEAR, "XCL -1 {fade}"],
	"freeze_bullets": ["Frames time", "XFZ -1 {time}"],
	# Areas of the field (AREA_HERE: on this enemy as it moves)
	"attract_bullets": ["Length strength, Length radius=0, Frames time=0, Point at=" + AREA_HERE, "XAT -1 {strength} {radius} {time} {at}"],
	"place_zone": [ZONE, "XZN -1 " + ZONE_ECL],
	"clear_zones": ["", "XAR"],
	"show_warning": ["Frames time, Length radius=10240, Point size=0 0, Point at=" + AREA_HERE, "WAR {radius} {size} {time} {at}"],
	"show_warning_line": ["Angle angle, Frames time, Length length=153600, Length width=3072, Point at=" + AREA_HERE, "WLN {angle} {length} {width} {time} {at}"],
	# The level (load_map: StgCompiler)
	"place_wall": ["Point from, Point to, Frames time=0, Surface surface=-1, WallEffect bullets=0, bool stops_shots=1", "TWA {from} {to} {time} {surface} {bullets} {stops_shots}"],
	"clear_walls": ["", "TWX"],
	"clear_map": ["", "TEX"],
	"Camera.move_to": ["Point to, Frames over=0, Easing ease=LINEAR", "TCM {to} {over} {ease}"],
	"Camera.scroll": ["Angle angle, Length speed", "TCS {angle} {speed}"],
	"Camera.follow_player": ["Length margin_x=40960, Length margin_y=46080", "TCF {margin_x} {margin_y}"],
	"Camera.stop": ["", "TCS 0 0"],
	# The player (PLAYER_EFFECTS)
	"Player.push": ["Angle angle, Length speed, Frames time=0", "PPU {angle} {speed} {time}"],
	"Player.pull": ["Point to, Length speed, Frames time=0", "PPL {to} {speed} {time}"],
	"Player.set_speed": ["Scale speed, Frames time=0", "PSP {speed} {time}"],
	"Player.set_area": ["Point from, Point to, Frames over=0", "PAR {from} {to} {over}"],
	"Player.clear_effects": ["", "PCL"],
	"Player.take_control": ["Frames time=0", "PCT {time}"],
	"Player.move_by": ["Point by", "PMB {by}"],
	"Player.hit": ["", "PHI"],
	"Player.protect": ["Frames time", "PIN {time}"],
	# The bonus of a card, and its goal
	"fail_bonus": ["", "CFL"],
	"complete_goal": ["", "CGD"],
	# Sound
	"play_sound": [PLAY_SOUND, "SFX {sound} {volume} {pitch} {speed}"],
	# Music (assets/assets.json)
	"play_music": ["Music music, Frames fade=0", "MUS {music} {fade}"],
	"set_beat": ["int bpm, Frames first=0", "BPM {bpm} {first}"],
	"stop_music": ["Frames fade=60", "MUS -1 {fade}"],
	# Screen
	"Screen.shake": ["Length strength, Frames time=0", "SCR SHAKE {strength} {time}"],
	"Screen.darken": ["Length radius, Frames over=0", "SCR DARK {radius} {over}"],
	"Screen.rotate": ["Angle angle, Frames over=0", "SCR ROTATE {angle} {over}"],
	"Screen.flip_horizontally": ["int on, Frames over=0", "SCR FLIP_X {on} {over}"],
	"Screen.flip_vertically": ["int on, Frames over=0", "SCR FLIP_Y {on} {over}"],
	"Screen.blur": ["Length radius, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_BLUR {radius} {over}"],
	"Screen.pixelate": ["Length size, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_PIXELATE {size} {over}"],
	"Screen.wave": ["Length strength, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_WAVE {strength} {over}"],
	"Screen.shift_hue": ["Angle angle, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_HUE {angle} {over}"],
	"Screen.set_saturation": ["Scale amount, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_SATURATION {amount} {over}"],
	"Screen.set_brightness": ["Scale amount, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_BRIGHTNESS {amount} {over}"],
	"Screen.set_opacity": ["Scale amount, Layer layer=LAYER_EVERYTHING, Frames over=0", "SLE {layer} FX_OPACITY {amount} {over}"],
	# Info panel
	"Panel.show": ["text label, int value, int out_of=0", "PNL 1 {value} {out_of} | \"{label}\""],
	"Panel.hide": ["text label", "PNL 0 0 0 | \"{label}\""],
	"set_game_speed": ["Scale speed, Frames over=0, bool player=1", "SLO {speed} {over} {player}"],
	# Drawing: only in on_draw (DRAWING)
	"draw_line": ["Point from, Point to, Length width=256, Color color=WHITE, Scale opacity=256, bool on_top=0", "DRL {from} {to} {width} {color} {opacity} {on_top}"],
	"draw_circle": ["Point at, Length radius, Length width=0, Color color=WHITE, Scale opacity=256, bool on_top=0", "DRC {at} {radius} {width} {color} {opacity} {on_top}"],
	"draw_box": ["Point from, Point to, Length width=0, Color color=WHITE, Scale opacity=256, bool on_top=0, Angle angle=0", "?-angle DRB {from} {to} {width} {color} {opacity} {on_top}\n?angle DTB {from} {to} {width} {color} {opacity} {on_top} {angle}"],
	"draw_sprite": ["Look look, Point at, Scale size=256, Angle angle=0, Scale opacity=256, bool on_top=0", "DRS {look} {at} {size} {angle} {opacity} {on_top}"],
	"draw_text": ["text text, Point at, int value=0, Scale size=256, Color color=WHITE, Scale opacity=256, bool on_top=0", "DRT {at} {size} {color} {opacity} {on_top} {value} | \"{text}\""],
	# Background: the corridor
	"Background.set_speed": ["Length speed, Frames over=0, Easing ease=LINEAR", "GSP {speed} {over} {ease}"],
	"Background.turn_camera": ["Angle pitch, Angle yaw=0, Angle roll=0, Frames over=0, Easing ease=LINEAR", "GCA {pitch} {yaw} {roll} {over} {ease}"],
	"Background.move_camera": ["Point at, Frames over=0, Easing ease=LINEAR", "GCP {at} {over} {ease}"],
	"Background.set_view_angle": ["Angle angle, Frames over=0, Easing ease=LINEAR", "GFV {angle} {over} {ease}"],
	"Background.set_bend": ["Point bend, Frames over=0, Easing ease=LINEAR", "GBE {bend} {over} {ease}"],
	"Background.set_size": ["Length width, Length height, Frames over=0, Easing ease=LINEAR", "GSZ {width} {height} {over} {ease}"],
	"Background.set_texture": ["Side side, Surface surface, Frames over=0, Length size=0", "GTX {side} {surface} {over} {size}"],
	"Background.hide_side": ["Side side, Frames over=0", "GPS ({side} + 1) PLANE_OPACITY {over} LINEAR 0"],
	"Background.show_side": ["Side side, Frames over=0", "GPS ({side} + 1) PLANE_OPACITY {over} LINEAR 256"],
	"Background.add_floor": ["Surface surface, Length y=-51200, Length x=0, Length width=0, Length texture_size=81920, Scale opacity=256, Scale glow=0", "GPL {surface} {x} {y} 0 {width} {texture_size} {opacity} {glow}"],
	"Background.add_ceiling": ["Surface surface, Length y=51200, Length x=0, Length width=0, Length texture_size=81920, Scale opacity=256, Scale glow=0", "GPL {surface} {x} {y} 0 {width} {texture_size} {opacity} {glow}"],
	"Background.add_wall": ["Surface surface, Length x, Length y=0, Length height=0, Length texture_size=81920, Scale opacity=256, Scale glow=0", "GPL {surface} {x} {y} 1024 {height} {texture_size} {opacity} {glow} 1"],
	"Background.add_plane": ["Surface surface, Point at, Angle angle=0, Length width=0, Length texture_size=81920, Scale opacity=256, Scale glow=0", "GPL {surface} {at} {angle} {width} {texture_size} {opacity} {glow}"],
	"Background.set_fog": ["Length near, Length far, Frames over=0, Easing ease=LINEAR", "GFG {near} {far} {over} {ease}"],
	"Background.set_fog_color": ["int red, int green, int blue, Frames over=0", "GFC {red} {green} {blue} {over}"],
	"Background.set_fog_opacity": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFO {amount} {over} {ease}"],
	"Background.set_screen_fog": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFS {amount} {over} {ease}"],
	"Background.set_brightness": ["Scale level, Frames over=0", "GLT {level} {over}"],
	"Background.set_sky": ["Image image, Frames over=0, Angle width=683, Angle bottom=0", "GSK {image} {over} {width} {bottom}"],
	"Background.set_sky_color": ["int red, int green, int blue, Frames over=0", "GKC {red} {green} {blue} {over}"],
	"Background.set_sky_fog": ["Angle height, Frames over=0, Easing ease=LINEAR", "GKF {height} {over} {ease}"],
	"Background.set_sky_speed": ["Angle speed, Frames over=0", "GKS {speed} {over}"],
	"Background.hide_sky": ["Frames over=0", "GKX {over}"],
	"Background.add_object": ["Prop object, Point at, Scale size=256, Length distance=0, Scale glow=0", "GOB {object} {at} {size} {distance} {glow}"],
	"Background.add_object_row": ["Prop object, Point at, Length spacing, Scale size=256, Scale glow=0, Length distance=0", "GOR {object} {at} {spacing} {size} {glow} {distance}"],
	"Background.add_box": ["Surface surface, Point at, Length width, Length height, Length depth=0, Length distance=0, Scale glow=0, Length texture_size=0", "GBX {surface} {at} {width} {height} {depth} {distance} {glow}\n?texture_size GBS 0 0 0 {texture_size}"],
	"Background.add_box_row": ["Surface surface, Point at, Length spacing, Length width, Length height, Length depth=0, Scale glow=0, Length distance=0, Length min_width=0, Length min_height=0, Length min_depth=0, Length texture_size=0", "GBR {surface} {at} {spacing} {width} {height} {depth} {glow} {distance}\nGBS {min_width} {min_height} {min_depth} {texture_size}"],
	"Background.scatter": ["Prop object, int amount, Length width, Length y=-51200, Length x=0, Length gap=0, Scale min_size=256, Scale max_size=256, Length distance=0, Scale glow=0", "GSR {object} {x} {y} {amount} {width} {gap} {min_size} {max_size} {distance} {glow}"],
	"Background.add_effect": ["Effect effect, Scale amount=256, Length y=-51200, Length height=0, Frames over=0", "GEF {effect} {amount} {y} {height} {over}"],
	"Background.clear_objects": ["int now=0", "GOX {now}"],
	# Background: images and effects
	"Background.show_image": ["Image image, Frames over=0", "GIM {image} {over}"],
	"Background.show_corridor": ["Frames over=0", "GIM CORRIDOR {over}"],
	"Background.show_spell": ["Backdrop backdrop, Frames over=0", "GSC {backdrop} {over}"],
	"Background.hide_spell": ["Frames over=0", "GSC OFF {over}"],
	"Background.set_blur": ["Length radius, Frames over=0, Easing ease=LINEAR", "GFX BLUR {radius} {over} {ease}"],
	"Background.set_glow": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFX GLOW {amount} {over} {ease}"],
	"Background.set_glow_level": ["Scale level, Frames over=0, Easing ease=LINEAR", "GFX GLOW_LEVEL {level} {over} {ease}"],
	"Background.set_glow_size": ["Length radius, Frames over=0, Easing ease=LINEAR", "GFX GLOW_SIZE {radius} {over} {ease}"],
	"Background.set_glow_area": ["Point at, Length radius, Frames over=0, Easing ease=LINEAR", "GGA {at} {radius} {over} {ease}"],
	"Background.set_saturation": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFX SATURATION {amount} {over} {ease}"],
	"Background.set_contrast": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFX CONTRAST {amount} {over} {ease}"],
	"Background.set_vignette": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFX VIGNETTE {amount} {over} {ease}"],
	"Background.set_vignette_size": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFX VIGNETTE_SIZE {amount} {over} {ease}"],
	"Background.set_vignette_color": ["int red, int green, int blue, Frames over=0", "GVC {red} {green} {blue} {over}"],
	"Background.set_wobble": ["Length amount, Frames over=0, Easing ease=LINEAR", "GFX WOBBLE {amount} {over} {ease}"],
	"Background.set_wobble_speed": ["int speed, Frames over=0, Easing ease=LINEAR", "GFX WOBBLE_SPEED {speed} {over} {ease}"],
	"Background.set_haze": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GFX HAZE {amount} {over} {ease}"],
	"Background.set_haze_speed": ["Length speed, Frames over=0, Easing ease=LINEAR", "GFX HAZE_SPEED {speed} {over} {ease}"],
	"Background.set_haze_color": ["int red, int green, int blue, Frames over=0", "GHC {red} {green} {blue} {over}"],
}

const DRAWING := ["draw_line", "draw_circle", "draw_box", "draw_sprite", "draw_text"]

# An attack that uses one of these stops them at its end (Player.push...)
const PLAYER_EFFECTS := ["push", "pull", "set_speed", "set_area", "take_control"]
const DRAW_HOOK := "on_draw"        # it only draws, every frame
const MOVE_HOOK := "on_player_move"   # it takes control, and runs every frame

# Functions of shot types and bombs
const PLAYER_FUNCTIONS := {
	"wait": ["Frames time", "PAU {time}"],
}
const BOMB_FUNCTIONS := {
	"play_sound": [PLAY_SOUND, "SFX {sound} {volume} {pitch} {speed}"],
	"clear_bullets": ["Length radius=0", "CLR {radius}"],
	"damage_enemies": ["int damage, int boss_damage=-1, Length radius=0", "DMG {damage} {boss_damage} {radius}"],
	"protect_player": ["Frames time", "INV {time}"],
	"collect_items": ["Frames time", "COL {time}"],
}

# Methods of a Bullet class: Rice.fire_ring(8, speed=2px). They also take at=
# (a point to fire from) and any of the class's settings (color=Color.RED)
const SHOTS := {
	"fire": ["Angle angle, Length speed", "SPA $X $Y {speed} {angle}"],
	"fire_ring": ["int amount, Angle start_angle=0, Length speed", "SPR {amount} {start_angle} {speed}"],
	"fire_fan": ["int amount, Angle angle, Angle spread, Length speed", "SPF {amount} {angle} {spread} {speed}"],
	"fire_layers": ["int amount, int layers, Angle start_angle=0, Length slowest, Length fastest", "SPL {amount} {layers} {start_angle} {slowest} {fastest}"],
	"fire_along": ["Curve curve, int amount, Length speed, Along direction=ACROSS, Angle angle=0, Frames every=0",
			"BEZ {curve}\nSPC {amount} {speed} {direction} {angle} {every}",
			"SPC {amount} {speed} {direction} {angle} {every}"],
	"fire_polygon": ["int sides, int per_side, Angle start_angle=0, Length speed", "SPG {sides} {per_side} {start_angle} {speed}"],
	"fire_star": ["int points, int per_side, Angle start_angle=0, Length speed, Scale inner=98", "SPS {points} {per_side} {start_angle} {speed} {inner}"],
	"fire_wall": ["int amount, Angle angle=1024, Length width=98304, Length gap=0, Point gap_at=$X $Y, Length speed", "SPW {amount} {angle} {width} {speed} {gap} {gap_at}"],
	"fire_beam": ["Angle angle, Length length, Length width, Frames warning, Frames duration, Angle spin=0, Frames grow_time=8, Frames fade_time=8",
			"LFX {angle} {length} {width} {warning} {duration} {spin} {grow_time} {fade_time}"],
	"fire_laser": ["Angle angle, Length speed, Length length, Length width", "LSH {angle} {speed} {length} {width}"],
	"fire_curved_laser": ["Angle angle, Length speed, Frames length, Angle curve, Length width=0", "LCV {angle} {speed} {length} {curve} {width}"],
}

# The one method of a PlayerShot class. It also takes at= (a place: Player,
# Player + (6px, -16px), an option...) and the class's settings
const PLAYER_FIRE := "Angle angle, Length speed"

# Functions usable in expressions: name -> [parameters, result type, ECL].
# "T" is any type, the same everywhere in the line. Points: offset (StgCompiler)
const MATH := {
	"abs": ["T value", "T", "abs({value})"],
	"min": ["T a, T b", "T", "min({a}, {b})"],
	"max": ["T a, T b", "T", "max({a}, {b})"],
	"clamp": ["T value, T low, T high", "T", "clamp({value}, {low}, {high})"],
	"random": ["T low, T high", "T", "rand({low}, {high})"],
	"random_angle": ["", "Angle", "$RANG"],
	"sin": ["Angle angle, Length length", "Length", "sin({angle}, {length})"],
	"cos": ["Angle angle, Length length", "Length", "cos({angle}, {length})"],
	"Player.is_pressed": ["Key key", "int", "is_pressed({key})"],
	"Player.is_held": ["Key key", "int", "is_held({key})"],
	"sqrt": ["int value", "int", "sqrt({value})"],
	"lerp": ["T from, T to, Scale amount", "T", "lerp({from}, {to}, {amount})"],
	"ease": ["Scale amount, Easing easing", "Scale", "ease({amount}, {easing})"],
	"choose_by_difficulty": ["T easy, T normal, T hard, T lunatic", "T",
			"pick($LVL <= 0, {easy}, pick($LVL == 1, {normal}, pick($LVL == 2, {hard}, {lunatic})))"],
}
# Not in shot types and bombs (a player's shots are the same every time)
const ENEMY_MATH := ["Player.is_pressed", "Player.is_held", "get_kept_value", "sqrt", "lerp", "ease", "random", "random_angle", "choose_by_difficulty", "angle_to", "distance_to", "level_point", "find_nearest", "find_all", "count_enemies", "count_bullets"]

# ---------------------------------------------------------------------------
# Bullets
# ---------------------------------------------------------------------------

const LASERS := ["fire_beam", "fire_laser", "fire_curved_laser"]   # of SHOTS
const NOT_FOR_LASERS := {   # the movement settings each kind can't have
	"fire_beam": ["acceleration", "turn", "gravity", "bounces", "wraps"], "fire_laser": ["gravity", "wraps"], "fire_curved_laser": [],
}

# Settings of a Bullet class
const BULLET_SETTINGS := "Shape shape, Color color, " \
	+ "Rotation rotation=AIMED, Angle rotation_angle=0, Length hitbox=0, " \
	+ "Length start_distance=0, Frames start_delay=0, " \
	+ "Length acceleration=0, Frames acceleration_time=0, Angle turn=0, Frames turn_time=0, " \
	+ "Length gravity=0, Angle gravity_angle=1024, " \
	+ "int bounces=0, BounceFrom bounce_from=BOUNCE, int wraps=0, Wall walls=ALL, " \
	+ "Angle random_turn=0, Length random_speed=0, " \
	+ "Angle orbit_spin=0, Around orbit_around=0, " \
	+ "Touch touch=0, class touch_class=0, Reaction reaction=0, int touch_value=0, " \
	+ "Scale size=256, Scale final_size=256, Frames size_time=0, " \
	+ "Scale opacity=256, Scale final_opacity=256, Frames opacity_time=0, " \
	+ "bool ghost=0, Frames spawn_time=0, Length burst_near_player=0, int hp=0, Group group=, " \
	+ "Bullet trail=, Frames trail_every=6, Angle trail_angle=0, Length trail_speed=0"

# Written for every style
const STYLE_LOOK := "BST {shape} {color} {rotation} {rotation_angle}"

# Reset by BRS, so only written by the styles that set them
const STYLE_BEHAVIORS := [
	[["hitbox"], "BHB {hitbox}"],
	[["start_distance"], "BOF {start_distance}"],
	[["start_delay"], "BDL {start_delay}"],
	[["acceleration", "acceleration_time"], "BAC {acceleration} {acceleration_time}"],
	[["turn", "turn_time"], "BCV {turn} {turn_time}"],
	[["gravity", "gravity_angle"], "BGR {gravity} {gravity_angle}"],
	[["bounces"], "BWL {bounce_from} {walls} {bounces}"],
	[["wraps"], "BWL WRAP {walls} {wraps}"],
	[["random_turn", "random_speed"], "BRN {random_turn} {random_speed}"],
	[["burst_near_player"], "BNP {burst_near_player}"],
	[["hp"], "BHP {hp}"],
	[["trail"], "BTR {trail} {trail_every} {trail_angle} {trail_speed}{trail_varies}"],
	[["orbit_spin"], "BOR {orbit_spin} {orbit_around}"],
	[["reaction"], "BRC {touch} {touch_class} {reaction} {touch_value}"],
]

# Kept by BRS: as soon as one class of the script sets one of them, every
# shot writes it, so nothing leaks from one into the next (the group: StgCompiler)
const STYLE_KEPT := [
	[["size", "final_size", "size_time"], "BSZ {size} {final_size} {size_time}"],
	[["opacity", "final_opacity", "opacity_time"], "BAL ({opacity} * 255 / 256) ({final_opacity} * 255 / 256) {opacity_time}"],
	[["spawn_time"], "BSP {spawn_time}"],
	[["ghost"], "BGH {ghost} {spawn_time}"],
]

# Bullet steps, in a Bullet's main(): what follows BSQ (or XSQ GROUP, for the
# bullets of a class already fired: Knife.all.aim_at_player(speed=3px))
const STEPS := {
	"wait": ["Frames time", "HOLD {time} 0 0"],
	"accelerate": ["Length by, Frames time", "ACCEL {time} {by} 0"],
	"curve": ["Angle turn, Frames time", "CURVE {time} {turn} 0"],
	"set_speed": ["Length speed, Frames wait=0", "SPEED {wait} {speed} 0"],
	"turn": ["Angle by, Frames wait=0", "TURN {wait} {by} 0"],
	"set_angle": ["Angle angle, Frames wait=0", "ANGLE {wait} {angle} 0"],
	"aim_at_player": ["Length speed=0, Frames wait=0", "AIM {wait} {speed} 0"],
	"set_look": ["Shape shape, Color color, Frames wait=0", "LOOK {wait} {shape} {color}"],
	"burst": ["int value=0", "POP 0 {value} 0"],
	"vanish": ["", "POP 0 0 0"],
	"burst_repeatedly": ["Frames time, Frames every, int value=0", "EMIT {time} {every} {value}"],
	"home": ["Angle turn, Frames time", "HOME {time} {turn} 0"],
	"resize": ["Scale size, Frames time", "SIZE {time} {size} 0"],
	"fade": ["Scale opacity, Frames time", "FADE {time} ({opacity} * 255 / 256) 0"],
	"set_ghost": ["bool on=1, Frames over=0", "GHOST {over} {on} 0"],
	"move_along": ["Curve curve, Frames time", ""],   # StgCalls.follow_ecl
}

# Methods of Knife.all and of a Group, besides the steps. {group}: its number in ECL
const GROUP_METHODS := {
	"clear": [CLEAR, "XCL {group} {fade}"],
	"freeze": ["Frames time", "XFZ {group} {time}"],
	"attract": ["Length strength, Length radius=0, Frames time=0, Point at=" + AREA_HERE, "XAT {group} {strength} {radius} {time} {at}"],
	"place_zone": [ZONE, "XZN {group} " + ZONE_ECL],
}

# What an event of a Bullet class can do to its bullet (this.) and, in
# on_touch, to the other one (other.). {which}: 0 or 1
const EVENT_METHODS := {
	"disappear": ["Frames fade=8", "BVA {which} {fade}"],
	"set_angle": ["Angle angle", "BTA {which} {angle}"],
	"set_speed": ["Length speed", "BSS {which} {speed}"],
}
# What on_touch can read of the other bullet, besides the fields of its class
const OTHER_VALUES := {
	"x": ["Length", "other_bullet(0)"], "y": ["Length", "other_bullet(1)"],
	"angle": ["Angle", "other_bullet(2)"], "speed": ["Length", "other_bullet(3)"], "color": ["Color", "other_bullet(4)"],
}

# Methods of a laser kept in a variable. {laser}: its number in ECL
const LASER_METHODS := {
	"turn": ["Angle by, Frames over=0", "LTU {laser} {by} {over}"],
	"set_angle": ["Angle angle, Frames over=0", "LTT {laser} {angle} {over}"],
	"aim_at": ["Point target, Frames over=0", "LAM {laser} {target} {over}"],
	"move_to": ["Point to, Frames over=0", "LMV {laser} {to} {over}"],
	"set_spin": ["Angle spin", "LSP {laser} {spin}"],
	"set_speed": ["Length speed", "LSQ {laser} SPEED 0 {speed} 0"],
	"set_color": ["Color color", "LSQ {laser} LOOK 0 0 {color}"],
	"resize": ["Scale size, Frames over=0", "LSQ {laser} SIZE {over} {size} 0"],
	"fade": ["Scale opacity, Frames over=0", "LSQ {laser} FADE {over} ({opacity} * 255 / 256) 0"],
	"set_ghost": ["bool on=1, Frames over=0", "LSQ {laser} GHOST {over} {on} 0"],
	"freeze": ["Frames time", "LFZ {laser} {time}"],
	"burst": ["int value=0", "LSQ {laser} POP 0 {value} 0"],
	"end": ["", "LEN {laser}"],
}

# What can be read on it: [type, ECL, ECL y]
const LASER_VALUES := {
	"x": ["Length", "laser_x({laser})"],
	"y": ["Length", "laser_y({laser})"],
	"tip": ["Point", "laser_tip_x({laser})", "laser_tip_y({laser})"],
	"angle": ["Angle", "laser_angle({laser})"],
	"is_alive": ["int", "laser_alive({laser})"],
	"is_on": ["int", "laser_on({laser})"],
}

# What adds something to the background and gives it back: its type, and its number in ECL
const SCENERY_MAKERS := {
	"Background.add_floor": ["Plane", "$PLANE"], "Background.add_ceiling": ["Plane", "$PLANE"],
	"Background.add_wall": ["Plane", "$PLANE"], "Background.add_plane": ["Plane", "$PLANE"],
	"Background.add_object": ["Decoration", "$DECORATION"], "Background.add_object_row": ["Decoration", "$DECORATION"],
	"Background.add_box": ["Decoration", "$DECORATION"], "Background.add_box_row": ["Decoration", "$DECORATION"],
	"Background.scatter": ["Decoration", "$DECORATION"],
	"Background.add_effect": ["StageEffect", "$WEATHER"],
}
const GET_SIDE := ["Side side", "Plane"]   # Background.get_side

# Methods of a plane of the background kept in a variable. {plane}: its number in ECL
const PLANE_METHODS := {
	"move_to": ["Point to, Frames over=0, Easing ease=LINEAR", "GPS {plane} PLANE_POSITION {over} {ease} {to}"],
	"set_angle": ["Angle angle, Frames over=0, Easing ease=LINEAR", "GPS {plane} PLANE_ANGLE {over} {ease} {angle}"],
	"set_width": ["Length width, Frames over=0, Easing ease=LINEAR", "GPS {plane} PLANE_WIDTH {over} {ease} {width}"],
	"set_texture": ["Surface surface, Frames over=0, Length size=81920", "GPT {plane} {surface} {size} {over}"],
	"set_texture_size": ["Length size, Frames over=0, Easing ease=LINEAR", "GPS {plane} PLANE_SIZE {over} {ease} {size}"],
	"set_opacity": ["Scale opacity, Frames over=0", "GPS {plane} PLANE_OPACITY {over} LINEAR {opacity}"],
	"set_tint": ["int red, int green, int blue, Frames over=0", "GPS {plane} PLANE_TINT {over} LINEAR {red} {green} {blue}"],
	"set_scroll": ["Point speed, Frames over=0", "GPS {plane} PLANE_SCROLL {over} LINEAR {speed}"],
	"set_glow": ["Scale amount, Frames over=0", "GPS {plane} PLANE_GLOW {over} LINEAR {amount}"],
	"remove": ["Frames over=0", "GPX {plane} {over}"],
}

# Methods of an object, a box, a row or a scatter kept in a variable. {decoration}: its number in ECL
const DECORATION_METHODS := {
	"move_to": ["Point to, Frames over=0, Easing ease=LINEAR", "GDS {decoration} OBJECT_POSITION {over} {ease} {to}"],
	"set_size": ["Scale size, Frames over=0, Easing ease=LINEAR", "GDS {decoration} OBJECT_SIZE {over} {ease} {size}"],
	"set_angle": ["Angle angle, Frames over=0, Easing ease=LINEAR", "GDS {decoration} OBJECT_ANGLE {over} {ease} {angle}"],
	"set_facing": ["Angle facing, Frames over=0, Easing ease=LINEAR", "GDS {decoration} OBJECT_FACING {over} {ease} {facing}"],
	"set_opacity": ["Scale opacity, Frames over=0", "GDS {decoration} OBJECT_OPACITY {over} LINEAR {opacity}"],
	"set_tint": ["int red, int green, int blue, Frames over=0", "GDS {decoration} OBJECT_TINT {over} LINEAR {red} {green} {blue}"],
	"set_glow": ["Scale amount, Frames over=0", "GDS {decoration} OBJECT_GLOW {over} LINEAR {amount}"],
	"set_speed": ["Length speed, Frames over=0", "GDS {decoration} OBJECT_SPEED {over} LINEAR {speed}"],
	"stop": ["", "GDE {decoration}"],
	"remove": ["Frames over=0", "GDX {decoration} {over}"],
}

# Methods of an effect of the background kept in a variable. {stageeffect}: its number in ECL
const STAGE_EFFECT_METHODS := {
	"set_amount": ["Scale amount, Frames over=0, Easing ease=LINEAR", "GES {stageeffect} WEATHER_AMOUNT {over} {ease} {amount}"],
	"set_height": ["Length height, Frames over=0, Easing ease=LINEAR", "GES {stageeffect} WEATHER_HEIGHT {over} {ease} {height}"],
	"set_wind": ["Point speed, Frames over=0", "GES {stageeffect} WEATHER_WIND {over} LINEAR {speed}"],
	"set_tint": ["int red, int green, int blue, Frames over=0", "GES {stageeffect} WEATHER_TINT {over} LINEAR {red} {green} {blue}"],
	"remove": ["Frames over=0", "GEX {stageeffect} {over}"],
}

# Types that are a number kept in a variable, to give orders with
const HANDLES := ["Task", "Laser", "Plane", "Decoration", "StageEffect"]
# ...and what they can do. A Task: write_call
const HANDLE_METHODS := { "Laser": LASER_METHODS, "Plane": PLANE_METHODS, "Decoration": DECORATION_METHODS, "StageEffect": STAGE_EFFECT_METHODS }

# ---------------------------------------------------------------------------
# The player's shots
# ---------------------------------------------------------------------------

# Settings of a PlayerShot class. Homing (once homing_delay is over): each
# frame it turns 1/homing_ease of the way, homing_turn at most; every
# homing_ramp_time frames the ease falls by 1, and the turn grows by homing_growth a frame
const SHOT_SETTINGS := "Sprite sprite, int damage=1, Length hitbox=0, Scale size=256, " \
	+ "Frames homing_delay=-1, int homing_ease=6, Angle homing_turn=64, Angle homing_growth=16, Frames homing_ramp_time=6, " \
	+ "Length acceleration=0, Frames acceleration_time=0, Length max_speed=0, Angle turn=0, Frames turn_time=0, " \
	+ "Length gravity=0, Angle gravity_angle=1024, int bounces=0, int wraps=0, Wall walls=ALL, Frames pierce_interval=0, " \
	+ "Length clear_radius=0, Length explosion_radius=0, Length explosion_distance=2048, Frames beam_time=0"

# As STYLE_KEPT: written as soon as one shot of the script sets one of them
const SHOT_TOOLS := [
	[["size"], "SSZ {size}"],
	[["homing_delay"], "HOM {homing_delay} {homing_ease} {homing_turn} {homing_growth} {homing_ramp_time}"],
	[["acceleration"], "ACC {acceleration} {max_speed} {acceleration_time}"],
	[["turn"], "TRN {turn} {turn_time}"],
	[["gravity"], "GRV {gravity} {gravity_angle}"],
	[["bounces", "wraps"], "WLL {walls} {bounces} {wraps}"],
	[["pierce_interval"], "PRC {pierce_interval}"],
	[["clear_radius"], "SCL {clear_radius}"],
	[["explosion_radius"], "EXP {explosion_radius} {explosion_distance}"],
	[["beam_time"], "BEM {beam_time}"],
]
const BOMB_SETTINGS := ["clear_radius"]   # shots of bombs only

# ---------------------------------------------------------------------------

# Parameters of a signature: [{ type, name, default (ECL, "" = required) }]
static var _signatures := {}
static func signature(text: String) -> Array:
	if not _signatures.has(text):
		var list := []
		for part in text.split(",", false):
			var words := part.strip_edges().split(" ", true, 1)
			var equal := words[1].find("=")
			list.append({
				"type": words[0],
				"name": words[1] if equal == -1 else words[1].left(equal),
				"default": "" if equal == -1 else words[1].substr(equal + 1),
			})
		_signatures[text] = list
	return _signatures[text]
