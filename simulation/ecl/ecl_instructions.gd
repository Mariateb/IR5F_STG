extends RefCounted
class_name ECLInstructions

# ---------------------------------------------------------------------------
# Every ECL instruction, defined once: its signature, what it does, and the
# values of omitted arguments. The parser (ECLParser) and the reference
# (opcodes.md, written by tools/write_opcodes.gd) both come from this table.
#
# Adding an instruction:
#   1. its name in Opcodes below (in its family)
#   2. its line in FAMILIES (signature, description); each family says which
#      part of the reference it's in (PARTS: common, enemy or stage commands)
#   2b. what its name stands for in MEANINGS (capitals = the name: "SPawn Ring"),
#      and its entry in ecl/ecl_reference.html
#   3. what it does: its case in EclActions.run_action() (control flow:
#      EclVM.run_thread()). A mistake: ScriptReport.error(), which adds the place
#
# Signatures: NAME ARG ARG [OPTIONAL] [OPT1 OPT2]. Argument names with a
# meaning for the parser:
#   LABEL    a label of this file (compiled to its address)
#   SCRIPT   a USE name, NAME.label, or a label of this file (ESP / EBS)
#   $...     a variable the instruction writes to (SET)
# Everything else is a value: a number, a name (RED, AIMED...), a variable or
# an expression.
# ---------------------------------------------------------------------------

# Opcode numbers: the compiled scripts store these, and the VM matches on them.
# Same order as FAMILIES (checked at startup).
enum Opcodes {
	MOV, MRN, MBD, MVS, MVT, MVC, MVP, MBZ, MCR,
	MSO, MSP, MAN, MTU, MAC, MCV, MHO, MAI, MST, MGR, MWL, MHW, MBE,
	JMP, CAL, CAK, RET, REP, END,
	TGO, TEN, TKA, TKI,
	BST, BHB, BOF, BDL, BAC, BCV, BGR, BWL, BRN, BSQ, BRS, BGP, BEV, BWE, BNP, BVL, BVS, BTR, BHP, BDE, BTC, BVA, BTA, BSS, BFL, BFZ, BOR, BSZ, BAL, BRC, BSP, BGH, BEZ, CRV,
	SPA, SPR, SPF, SPL, SPC, SPG, SPS, SPW, SFR, MIR,
	LFX, LSH, LCV, LSQ, LTU, LTT, LAM, LMV, LSP, LFZ, LEN,
	XCL, XFZ, XSQ, XAT, XZN, XAR, WAR, WLN,
	ENM, EDL, ELK, EDT, EHP, EIT, ETH, EPS, EHS, EOR, ETG, EPL, EMS, MSG, EKI, ERO, ETC, ESH, EDW, EWA, EAN, ECN, EHB,
	CRD, CTY, CGO, CGD, CFL, CEN, TMR, ETT, ENA, ECR,
	ETB, ETJ, ETS, ETD, ETW, ETA,
	SET, ARA, ARR, ARD, ARS, ARC, ARP,
	PPU, PPL, PSP, PAR, PCT, PCL, PMB, PHI, PIN, PRL,
	TMP, TLW, TLE, TEX, TWA, TWX, TCM, TCS, TCF,
	DRL, DRC, DRB, DTB, DRS, DRT,
	DLG, DSY, DCH, DPO, EPO,
	SCR, SLE, SFX, MUS, BPM, PRT, PNL,
	PAU, STP, SLO,
	ESP, EBS, SEC, RST, NXT, KEP, STT, STS,
	GSP, GCA, GCP, GFV,
	GSZ, GBE, GTX, GFG, GFC, GFO, GFS, GLT,
	GPL, GPS, GPT, GPX,
	GSK, GKC, GKF, GKS, GKX,
	GOB, GOR, GBX, GBR, GBS, GSR, GDS, GDE, GDX, GOX,
	GEF, GES, GEX,
	GIM, GSC,
	GFX, GVC, GHC, GGA,
}

# What each name stands for: its capitals spell the name (checked at
# startup), so the reference can show SPR as "SPawn Ring"
const MEANINGS := {
	"MOV": "MOVe",
	"MRN": "Move RaNdomly",
	"MBD": "Movement BounDs",
	"MVS": "MoVe Straight",
	"MVT": "MoVe and Turn",
	"MVC": "MoVe in a Circle",
	"MVP": "MoVe around the Parent",
	"MBZ": "Move on a BeZier curve",
	"MCR": "Move along the CuRve",
	"MSO": "Movement StOp",
	"MSP": "Movement SPeed",
	"MAN": "Movement ANgle",
	"MTU": "Movement TUrn",
	"MAC": "Movement ACceleration",
	"MCV": "Movement CurVe",
	"MHO": "Movement HOming",
	"MAI": "Movement AIm",
	"MST": "Movement SeTtings",
	"MGR": "Movement GRavity",
	"MWL": "Movement WaLls",
	"MHW": "Movement Hits Walls",
	"MBE": "Movement Bounce Event",
	"JMP": "JuMP",
	"CAL": "CALl",
	"CAK": "CAll and Keep",
	"RET": "RETurn",
	"REP": "REPeat",
	"END": "END of block",
	"TGO": "Thread GO",
	"TEN": "Thread ENd",
	"TKA": "Threads: Kill All",
	"TKI": "Thread KIll",
	"BST": "Bullet STyle",
	"BHB": "Bullet HitBox",
	"BOF": "Bullet OFfset",
	"BDL": "Bullet DeLay",
	"BAC": "Bullet ACceleration",
	"BCV": "Bullet CurVe",
	"BGR": "Bullet GRavity",
	"BWL": "Bullet WaLls",
	"BRN": "Bullet RaNdomness",
	"BSQ": "Bullet SeQuence of steps",
	"BRS": "Bullet ReSet",
	"BGP": "Bullet GrouP",
	"BEV": "Bullet EVent",
	"BWE": "Bullet Wall Event",
	"BNP": "Bullet Near Player",
	"BVL": "Bullet VaLues",
	"BTR": "Bullet TRail",
	"BHP": "Bullet Hit Points",
	"BDE": "Bullet DEath",
	"BTC": "Bullet Touch Code",
	"BVA": "Bullet VAnish",
	"BTA": "Bullet Turn to Angle",
	"BSS": "Bullet Set Speed",
	"BVS": "Bullet Value Set",
	"BFL": "Bullets FoLlow",
	"BFZ": "Bullets Follow a beZier",
	"BOR": "Bullet ORbit",
	"BSZ": "Bullet SiZe",
	"BAL": "Bullet ALpha",
	"BRC": "Bullet ReaCtion",
	"BSP": "Bullet SPawn effect",
	"BGH": "Bullet GHost",
	"BEZ": "BEZier curve",
	"CRV": "CuRVe",
	"SPA": "SPawn At",
	"SPR": "SPawn Ring",
	"SPF": "SPawn Fan",
	"SPL": "SPawn Layers",
	"SPC": "SPawn on Curve",
	"SPG": "SPawn polyGon",
	"SPS": "SPawn Star",
	"SPW": "SPawn Wall",
	"SFR": "Shots FRom",
	"MIR": "MIRrored shots",
	"LFX": "Laser FiXed",
	"LSH": "Laser SHot",
	"LCV": "Laser CurVy",
	"LSQ": "Laser SeQuence",
	"LTU": "Laser TUrn",
	"LTT": "Laser Turn To",
	"LAM": "Laser AiM",
	"LMV": "Laser MoVe",
	"LSP": "Laser SPin",
	"LFZ": "Laser FreeZe",
	"LEN": "Laser ENd",
	"XCL": "eXisting bullets: CLear",
	"XFZ": "eXisting bullets: FreeZe",
	"XSQ": "eXisting bullets: SeQuence step",
	"XAT": "eXisting bullets: ATtract",
	"XZN": "eXisting bullets: ZoNe",
	"XAR": "eXit, ARea",
	"WAR": "WARning",
	"WLN": "Warning LiNe",
	"ENM": "ENeMy slave",
	"EDL": "Enemy DeLete",
	"ELK": "Enemy LooK",
	"EDT": "Enemy DeaTh code",
	"EHP": "Enemy HP",
	"EIT": "Enemy ITems",
	"ETH": "Enemy THreshold",
	"EPS": "Enemy Phase Start",
	"EHS": "Enemy Hp Set",
	"EOR": "Enemy ORder",
	"ETG": "Enemy Thread Go",
	"CRD": "spell CaRD",
	"CTY": "Card TYpe",
	"CGO": "Card GOal",
	"CGD": "Card Goal Done",
	"CFL": "Card FaiLed",
	"CEN": "Card ENd",
	"TMR": "TiMeR",
	"ETT": "Enemy Time Threshold",
	"EPL": "Enemy PLayer code",
	"EMS": "Enemy MeSsage code",
	"MSG": "MeSsaGe",
	"EKI": "Enemy KInd",
	"ERO": "Enemy ROle",
	"ETC": "Enemy TouCh code",
	"ESH": "Enemy SHot code",
	"EDW": "Enemy DraWs",
	"EWA": "Enemy WAll",
	"EAN": "Enemy ANchored",
	"ECN": "Enemy Class Number",
	"EHB": "Enemy Health Bar",
	"ENA": "Enemy NAme",
	"ECR": "Enemy CaRds left",
	"ETB": "Enemy Team: Begin",
	"ETJ": "Enemy Team: Join",
	"ETS": "Enemy Team: Start",
	"ETD": "Enemy Team: Down",
	"ETW": "Enemy Team: Wait",
	"ETA": "Enemy Team: Attack together",
	"SET": "SET a variable",
	"ARA": "ARray: Add",
	"ARR": "ARray: Remove",
	"ARD": "ARray: Delete",
	"ARS": "ARray: Set",
	"ARC": "ARray: Clear",
	"ARP": "ARray: Prune",
	"PPU": "Player PUsh",
	"PPL": "Player PuLl",
	"PSP": "Player SPeed",
	"PAR": "Player ARea",
	"PCT": "Player ConTrol",
	"PCL": "Player CLear",
	"PMB": "Player: Move By",
	"PHI": "Player: HIt",
	"PIN": "Player: INvincible",
	"PRL": "Player: RuLes",
	"TMP": "Terrain: MaP",
	"TLW": "Terrain: Letter of a Wall",
	"TLE": "Terrain: Letter of an Enemy",
	"TEX": "Terrain: EXit",
	"TWA": "Terrain: WAll",
	"TWX": "Terrain: Walls eXit",
	"TCM": "Terrain: Camera Move",
	"TCS": "Terrain: Camera Scroll",
	"TCF": "Terrain: Camera Follows",
	"DRL": "DRaw: Line",
	"DRC": "DRaw: Circle",
	"DRB": "DRaw: Box",
	"DTB": "Draw: Turned Box",
	"DRS": "DRaw: Sprite",
	"DRT": "DRaw: Text",
	"DLG": "DiaLoGue",
	"DSY": "Dialogue: SaY",
	"DCH": "Dialogue: CHoice",
	"DPO": "Dialogue: POrtrait",
	"EPO": "Enemy's POrtrait",
	"SCR": "SCReen effect",
	"SLE": "Screen: Layer Effect",
	"SFX": "Sound FX",
	"MUS": "MUSic",
	"BPM": "Beats Per Minute",
	"PRT": "PRinT",
	"PNL": "PaNeL row",
	"PAU": "PAUse",
	"STP": "SToP time",
	"SLO": "SLOw motion",
	"ESP": "Enemy SPawn",
	"EBS": "Enemy Boss Spawn",
	"SEC": "SECtion",
	"RST": "ReSTart",
	"STT": "Stage TiTle",
	"STS": "Stage Title Show",
	"NXT": "NeXT stage",
	"KEP": "KEeP",
	"GSP": "backGround SPeed",
	"GCA": "backGround CAmera angles",
	"GCP": "backGround Camera Position",
	"GFV": "backGround Field of View",
	"GSZ": "backGround corridor SiZe",
	"GBE": "backGround BEnd",
	"GTX": "backGround TeXture",
	"GPL": "backGround PLane",
	"GPS": "backGround Plane Setting",
	"GPT": "backGround Plane Texture",
	"GPX": "backGround Plane eXit",
	"GSK": "backGround SKy",
	"GKC": "backGround sKy Color",
	"GKF": "backGround sKy Fog",
	"GKS": "backGround sKy Speed",
	"GKX": "backGround sKy eXit",
	"GFG": "backGround FoG",
	"GFC": "backGround Fog Color",
	"GFO": "backGround Fog Opacity",
	"GFS": "backGround Fog Screen",
	"GLT": "backGround LighT",
	"GOB": "backGround OBject",
	"GOR": "backGround Object Row",
	"GBX": "backGround BoX",
	"GBR": "backGround Box Row",
	"GBS": "backGround Box Sizes",
	"GSR": "backGround ScatteR",
	"GDS": "backGround Decoration Setting",
	"GDE": "backGround Decoration End",
	"GDX": "backGround Decoration eXit",
	"GOX": "backGround Objects eXit",
	"GEF": "backGround EFfect",
	"GES": "backGround Effect Setting",
	"GEX": "backGround Effect eXit",
	"GIM": "backGround IMage",
	"GSC": "backGround Spell Card",
	"GFX": "backGround FX",
	"GVC": "backGround Vignette Color",
	"GHC": "backGround Haze Color",
	"GGA": "backGround Glow Area",
}

# The reference is split in three parts, so it's clear which commands belong
# to which kind of script. Every command works in any script: this is where
# each one is meant to be used. [key, title, explanation lines]
const PARTS := [
	["common", "PART 1 - COMMON: ANY SCRIPT (enemies, bosses and the stage alike)", [
		"Jumps, loops, threads, variables, waiting, screen effects and sounds.",
	]],
	["enemy", "PART 2 - ENEMY COMMANDS: WHAT AN ENEMY DOES", [
		"For enemy, boss and spell card scripts: movement, bullets, lasers, its",
		"slaves, its life, spell cards. They act on the enemy running the script.",
	]],
	["stage", "PART 3 - STAGE COMMANDS: THE STAGE SCRIPT", [
		"For the stage script (EnemyManager.start_stage): when enemies come in, and",
		"the background. The background is a corridor the camera travels through",
		"(four sides: floor, ceiling, left and right walls), objects drawn as 2D",
		"sprites inside it, or a single still image instead; plus a spell card",
		"background on top. Bosses can use these too (e.g. GSC on their spell cards).",
		"Background units: positions and sizes in px(), angles in deg(), FRAMES 0 = at",
		"once, EASE = an easing name (LINEAR, IN_OUT_SINE...; default LINEAR).",
		"The camera looks along the corridor; X across it (right +), Y up (+), the",
		"corridor's middle is 0 0. PITCH deg(-90) looks straight down at the floor;",
		"0 looks straight along the corridor: a tunnel, or flying straight up a shaft",
		"(the corridor has no up or down of its own); deg(90) looks at the ceiling.",
	]],
]

# Every instruction: signature, description, defaults
const FAMILIES := [
	["M: MOVEMENT (each one replaces the previous movement)", [
		["MOV X Y FRAMES [EASE]", "move to a spot (relative: MOV $X+DX $Y+DY ...)"],
		["MRN RX RY FRAMES [EASE]", "move to a random nearby spot, inside the bounds"],
		["MBD X1 Y1 X2 Y2", "set the bounds for MRN"],
		["MVS ANGLE SPEED", "constant velocity"],
		["MVT TURN [ACCEL]", "turn and accelerate every frame (after MVS)"],
		["MVC CX CY RADIUS ANGLE SPIN [RSPEED]", "orbit a point"],
		["MVP RADIUS ANGLE SPIN [RSPEED]", "orbit the parent"],
		["MBZ X1 Y1 X2 Y2 X3 Y3 FRAMES [EASE]", "move along a cubic Bezier curve from here to X3 Y3, pulled toward X1 Y1 and X2 Y2 (absolute, like MOV), over FRAMES with EASE"],
		["MCR FRAMES [EASE]", "move along this thread's CRV curve, shifted to start from here, over FRAMES with EASE"],
		["MSO", "stop, gravity too, until the next M instruction"],
		["MSP SPEED", "change the speed only. On a path: leaves it, going on in the same direction (the same for MAN, MTU, MHO and MAI)"],
		["MAN ANGLE", "change the direction only"],
		["MTU ANGLE", "turn by ANGLE, once"],
		["MAC ACCEL [FRAMES]", "accelerate every frame, for FRAMES (0: forever)"],
		["MCV TURN [FRAMES]", "turn every frame, for FRAMES (0: forever)"],
		["MHO TURN [FRAMES]", "turn toward the player every frame, by TURN at most, for FRAMES (0: forever)"],
		["MAI [SPEED]", "aim at the player, at SPEED (0: the same)"],
		["MST ACCEL FRAMES TURN FRAMES MAX", "what each MVS starts with: acceleration and turn, and for how long (0: forever). MAX: acceleration stops at this speed (0: never)"],
		["MGR STRENGTH ANGLE", "constant pull (gravity), like BGR. It waits during a path"],
		["MWL MODE WALLS COUNT", "BOUNCE or WRAP on the edges of the field, like BWL. With MHW, it bounces on walls too"],
		["MHW ON", "1: what's solid (TWA, maps, EWA) stops it, or makes it bounce"],
		["MBE LABEL", "LABEL runs as one more thread each time it bounces"],
	], "enemy"],
	["J: JUMPS, SUBROUTINES AND LOOPS", [
		["JMP LABEL [CONDITION]", "jump (only if CONDITION isn't 0)", { 1: 1 }],
		["CAL LABEL [P0 P1 P2 P3]", "subroutine (params into $32-$35, locals restored after)"],
		["CAK COUNT LABEL [P0 P1 P2 P3]", "subroutine that shares the first COUNT local variables with its caller: its changes to them stay after it returns (params into the ones after them)"],
		["RET [VALUE] [VALUE2]", "return after the last CAL; the caller reads VALUE in $RES and VALUE2 in $RES2 (until its next CAL)"],
		["REP [COUNT]", "repeat until END, COUNT times (no COUNT = forever)"],
		["END", "end of the loop block"],
	], "common"],
	["T: THREADS", [
		["TGO LABEL [P0 P1 P2 P3]", "start a thread (params into its $32-$35)"],
		["TEN", "end this thread"],
		["TKA", "kill the enemy's other threads"],
		["TKI TASK", "kill one thread of this enemy: $TASK right after its TGO, kept in a variable. Nothing happens if it's over; task_running(TASK) says if it isn't"],
	], "common"],
	["B: BULLET SETUP (applies to the next shots and lasers of this thread)", [
		["BST TYPE COLOR [ROTATION VALUE]", "look (rotation defaults to AIMED); also resets BHB to the type's hitbox", { 2: ECLNames.Rotation.AIMED }],
		["BHB RADIUS", "hitbox radius, until the next BST (0 = the type's default)"],
		["BOF DISTANCE", "spawn this far from the emitter"],
		["BDL FRAMES", "stay still before moving"],
		["BAC ACCEL [FRAMES]", "speed change per frame (0 frames = forever)"],
		["BCV TURN [FRAMES]", "direction change per frame (0 frames = forever)"],
		["BGR STRENGTH ANGLE", "constant pull (gravity)"],
		["BWL MODE WALLS COUNT", "BOUNCE or WRAP on walls. BOUNCE turns when the middle of the bullet is there, BOUNCE_EDGE when the edge of its picture is"],
		["BRN ANGLE SPEED", "random +/- angle and speed per bullet"],
		["BSQ STEP FRAMES [A] [B]", "add a step: HOLD ACCEL CURVE SPEED TURN ANGLE AIM LOOK EMIT POP HOME SIZE FADE GHOST (A: 1, or 0 for solid again)"],
		["BRS", "reset behaviors and steps (keeps look, hitbox, group, size, opacity, spawn effect)"],
		["BGP GROUP", "group 0-15 for the X instructions"],
		["BEV LABEL", "event run by EMIT / POP steps (bullets and lasers)"],
		["BWE LABEL", "event run each time the bullet bounces on a wall (BWL BOUNCE): $32 its new angle, $34 the bounces it has left"],
		["BNP DISTANCE", "the bullet pops (and runs its BEV event) when it comes this close to the player; 0 = off"],
		["BVL A [B] [C] [D]", "numbers the bullet carries (not lasers): its BEV / BWE events read them in $37-$40. Reset by BRS"],
		["BVS NUMBER VALUE", "in an event: changes one of them (0-3) for the bullet's next events"],
		["BTR LABEL EVERY [ANGLE] [SPEED] [VARIES]", "a trail (not for lasers): every EVERY frames a bullet is left where this one is, flying toward its direction + ANGLE at SPEED. LABEL sets it up (B instructions, then TEN). It runs once for the bullets left together; VARIES 1: for each (random values). Reset by BRS"],
		["BHP HP", "the player's shots hit the bullet, and it takes HP of damage to shoot it down (not for lasers); 0: they go through it. Reset by BRS"],
		["BDE LABEL", "event run when the bullet is shot down (BHP). Reset by BRS"],
		["BTC GROUPS LABEL", "event run when the bullet touches one of the GROUPS (one bit each: 1 << group; -1 = any), once per contact. other_bullet() reads the other one. Reset by BRS"],
		["BVA WHICH [FRAMES]", "in an event: its bullet disappears (WHICH 0), or the one it touched (1), fading out over FRAMES", { 1: 8 }],
		["BTA WHICH ANGLE", "in an event: gives a direction to its bullet (WHICH 0), or to the one it touched (1)"],
		["BSS WHICH SPEED", "in an event: gives a speed to its bullet (WHICH 0), or to the one it touched (1)"],
		["BFL FRAMES LABEL START END [P0 P1 P2 P3]", "step: follow the curve computed by LABEL (as in CRV) over FRAMES, from where the bullet is, turned so that its right is the bullet's direction; then fly on as before. Not for lasers"],
		["BFZ FRAMES X0 Y0 X1 Y1 X2 Y2 X3 Y3", "step: the same with a cubic Bezier curve"],
		["BOR SPIN [CENTER]", "orbit: 0 firing point, 1 this enemy, 2 the event's bullet (satellites)"],
		["BSZ SIZE [TARGET FRAMES]", "size, 256 = normal (hitbox scales too)"],
		["BAL ALPHA [TARGET FRAMES]", "opacity 0-255 (invisible bullets still hit)"],
		["BRC TARGET GROUP REACTION [VALUE]", "on touching LASERS/BULLETS of GROUP: REFLECT or BURST"],
		["BSP FRAMES", "spawn effect: shrinks in from twice its size, fading in, over FAST NORMAL SLOW or FRAMES (0 = off); can't hit meanwhile"],
		["BGH ON FRAMES", "1: a ghost, see-through, that can't hit, be grazed or shot down. 0: BSP FRAMES. For lasers too"],
		["BEZ X0 Y0 X1 Y1 X2 Y2 X3 Y3", "the curve for SPC: a cubic Bezier from X0 Y0 to X3 Y3, pulled toward X1 Y1 and X2 Y2 (relative to where the thread fires from)"],
		["CRV LABEL START END [P0 P1 P2 P3]", "the curve for SPC and MCR: LABEL runs with $32 going from START to END (and P0-P3 in $33-$36), and gives each point with RET X Y, relative like BEZ. It can only compute: no waits, shots, fields or values of the game"],
	], "enemy"],
	["S: SHOTS", [
		["SPA X Y SPEED ANGLE", "one bullet from a spot"],
		["SPR AMOUNT OFFSET SPEED", "ring"],
		["SPF AMOUNT ANGLE SPREAD SPEED", "fan centered on an angle (aimed: ANGLE = $AIM)"],
		["SPL AMOUNT LAYERS OFFSET SPEED_MIN SPEED_MAX", "layered rings"],
		["SPC AMOUNT SPEED [DIRECTION] [ANGLE] [INTERVAL]", "AMOUNT bullets evenly along the BEZ curve; DIRECTION: ACROSS ALONG OUTWARD EXPAND PARALLEL AT_PLAYER (+ ANGLE); INTERVAL > 0: one bullet every INTERVAL frames, the thread waits until the curve is drawn"],
		["SPG SIDES BULLETS ANGLE SPEED", "polygon that grows: BULLETS on each side, a corner toward ANGLE; SPEED is the corners'"],
		["SPS POINTS BULLETS ANGLE SPEED INNER", "star that grows: BULLETS on each of its 2 x POINTS sides, a point toward ANGLE at SPEED; its inner corners are at INNER / 256 of it"],
		["SPW AMOUNT ANGLE WIDTH SPEED [GAP X Y]", "wall: AMOUNT bullets on a line WIDTH long, centered on the firing point, flying toward ANGLE; none within GAP / 2 of X Y (measured along the wall)"],
		["SFR ON [X] [Y]", "1: this thread fires (and aims: $X $Y $AIM) from X Y instead of from its enemy, until SFR 0"],
		["MIR ON", "1: from now on, each shot and laser of this thread (and of the threads it starts) is also fired flipped left to right around its enemy. 0: not anymore. Counted: two MIR 1 need two MIR 0"],
	], "enemy"],
	["L: LASERS (color, group, size, opacity, steps, event from the bullet setup)", [
		["LFX ANGLE LENGTH WIDTH WARN ON [SPIN] [GROW] [FADE]", "beam: warning line, widens over GROW frames, on, thins over FADE frames (both default 8); follows the enemy",
				{ 6: LaserManager.GROW_FRAMES, 7: LaserManager.FADE_FRAMES }],
		["LSH ANGLE SPEED LENGTH WIDTH", "straight moving laser"],
		["LCV ANGLE SPEED LENGTH TURN [WIDTH]", "curvy laser, LENGTH in frames (max 48)"],
		["LSQ LASER STEP FRAMES [A] [B]", "apply a step to one laser now, like XSQ. LASER is $LASER right after LFX / LSH / LCV, kept in a variable. Nothing happens if it's gone (the same for the ones below)"],
		["LTU LASER ANGLE [FRAMES]", "turn it by ANGLE, over FRAMES"],
		["LTT LASER ANGLE [FRAMES]", "turn it to ANGLE, the short way around"],
		["LAM LASER X Y [FRAMES]", "turn it toward X Y, the short way around"],
		["LMV LASER X Y [FRAMES]", "move where a beam starts; it stops following its enemy. The lasers that fly ignore it"],
		["LSP LASER ANGLE", "how much it turns every frame: the SPIN of LFX, the TURN of LCV"],
		["LFZ LASER FRAMES", "freeze it"],
		["LEN LASER", "end it: a beam thins out (and no longer hurts), a warning line or a flying laser is gone at once"],
	], "enemy"],
	["X: BULLETS AND LASERS ALREADY FIRED (GROUP -1 = all)", [
		["XCL GROUP [FRAMES]", "delete; FRAMES (FAST NORMAL SLOW): bullets fade out growing, like BSP backwards", { 1: 0 }],
		["XFZ GROUP FRAMES", "freeze (real time stop)"],
		["XSQ GROUP STEP FRAMES [A] [B]", "apply a step to all of them now (SPEED, AIM, LOOK, POP, FADE...)"],
		["XAT GROUP STRENGTH RADIUS FRAMES [X Y]", "for FRAMES (0: as long as this enemy is there), pull the group's bullets within RADIUS (0: everywhere) toward X Y, like gravity; STRENGTH < 0 pushes them away. Without X Y: toward this enemy as it moves. Not for lasers and orbiting bullets", { 4: BulletAreas.ON_ENEMY }],
		["XZN GROUP RADIUS WIDTH HEIGHT FRAMES SPEED COLOR BURST VISIBLE [X Y]", "zone, a circle (or a box if WIDTH > 0) around X Y: in it, the group's bullets fly at SPEED / 256 of their speed, take COLOR (-1: keep theirs), burst (BURST 1). FRAMES and X Y as XAT", { 9: BulletAreas.ON_ENEMY }],
		["XAR", "remove every zone, attraction and warning"],
		["WAR RADIUS WIDTH HEIGHT FRAMES [X Y]", "warning: a red circle (or box) that blinks, with no effect", { 4: BulletAreas.ON_ENEMY }],
		["WLN ANGLE LENGTH WIDTH FRAMES [X Y]", "warning: a red line from X Y", { 4: BulletAreas.ON_ENEMY }],
	], "enemy"],
	["E: THIS ENEMY AND ITS SLAVES", [
		["ENM X Y HP LABEL [P0 P1 P2 P3]", "spawn a slave (params into its $0-$3); $NEW is then its number, for EOR and enemy_x()..."],
		["EDL", "delete this enemy and all its slaves"],
		["ELK SPRITE [RADIUS]", "look (-1 invisible) and hitbox (0: can't be hit)", { 1: -1 }],
		["EDT LABEL", "death code: runs alone when HP hits 0, then the enemy goes"],
		["EHP HP [STOP]", "set HP (> 0: alive again, next boss phase; 0: die now). STOP 1: with 0, the thread stops there, unless the enemy has no HP or is dying already", { 1: 0 }],
		["EIT POWER POINTS [PIECES]", "items dropped each time its HP hits 0 or a threshold (default 1 1, bosses 6 10; life pieces 0)", { 2: 0 }],
		["ETH HP LABEL [QUIET]", "HP threshold: when HP falls to HP, LABEL runs alone (like EDT, but it lives on); up to 6 per bar, set after EHP. QUIET 1: no items dropped, the slaves stay, the HP bar shows no new part, and it never runs once the next (not quiet) one is reached. QUIET 2: a phase of the same attack: no items either, but its slaves go, the bar shows it, and no shot takes the HP further before EPS"],
		["EPS", "the phase it fell to (ETH with QUIET 2) starts: shots hurt it again"],
		["EHS HP", "set HP only, the bar keeps its length (0: die now)"],
		["EOR ENEMY", "order: the next instruction acts on ENEMY ($NEW after ENM / ESP / EBS) instead of this one; nothing happens if it's gone. For M instructions, ELK EIT EHP EHS EDL and SET. -2: the player (M instructions, but MBD MVP MHO MAI MHW), until this enemy is gone, PCL, or its death"],
		["ETG ENEMY LABEL [P0 P1 P2 P3]", "start a thread of ENEMY at LABEL (params into its $32-$35); it has to run the same file as this one"],
		["EPL WHAT LABEL", "LABEL runs as one more thread each time it happens: PLAYER_HIT (a life lost: not saved by a bomb), PLAYER_BOMB, PLAYER_GRAZE (once a frame at most), PLAYER_BOUNCE (EOR -2, MWL). Not again while it's still running. Forgotten at the next ETH (not QUIET) or EDT"],
		["EMS MESSAGE LABEL", "LABEL runs as one more thread each time MESSAGE (a number) is sent (MSG); up to 8 per enemy. Forgotten at the next ETH (not QUIET) or EDT"],
		["MSG MESSAGE", "send a message (a number) to everyone, themselves included: heard in the next frame by EMS and got_message()"],
		["EKI KINDS", "which kinds of enemy it is, one bit each, for nearest_enemy(), next_enemy() and count_enemies()"],
		["ERO ROLE", "what it is: 0 an enemy, 1 an object (it doesn't hurt, and isn't counted or aimed at), 2 an item (an object that pops up, falls and is picked up)"],
		["ETC LABEL", "LABEL runs as one more thread each time the player starts touching it. An item: when it's picked up, alone, then it's gone"],
		["ESH LABEL", "LABEL runs as one more thread after each frame it was shot, the damage in $32. It can be shot even without HP"],
		["EDW LABEL", "LABEL runs at the end of every frame, to draw (DRL DRC DRB DTB DRS DRT): it can't wait"],
		["EWA WIDTH HEIGHT", "it's a wall this big (see TWA); 0 0: not anymore"],
		["EAN ON", "1: it belongs to the level, the camera carries it (what comes from a map already does). 0: it stays where it is on the screen"],
		["ECN CLASS", "which class of the script it is (a number), for enemy_class()"],
		["EHB WHERE [STYLE]", "its health bar: BAR_TOP (over the field, as a boss has), BAR_AROUND (a ring around it), BAR_ABOVE (a small bar over it, that follows it) or BAR_HIDDEN (as the other enemies have). STYLE, for the attacks that share a bar: BAR_COLORS (default, a color each) or BAR_NOTCHES (a red bar, with a blue notch where the next one starts)"],
	], "enemy"],
	["SPELL CARDS", [
		["CRD FRAMES NAME", "name (rest of the line) and timer ($TIME)"],
		["CTY TYPE", "right after CRD: TIMEOUT (the boss can't be shot; surviving until the end captures the card) or LAST_WORD (after CRD 0: no timer and no bombs: the boss has to be shot down, and getting hit ends the card (Dissolve Spell) without losing a life) or FINAL (after CRD 0: no timer, always the same bonus). CRD alone is REGULAR"],
		["CGO TEXT", "right after CRD: what has to be done to capture it (rest of the line), shown under its name. No bonus without CGD"],
		["CGD", "the card's goal is reached"],
		["CFL", "the bonus of this card is lost; the card goes on"],
		["CEN", "end the spell card (and its timer, or TMR's)"],
		["TMR FRAMES [DELAY]", "timer without a spell card, for a non-spell ($TIME counts down; shown over the field). After CRD: the card's, set again. It stays full for DELAY frames first", { 1: 0 }],
		["ETT TIME LABEL", "when the timer ($TIME) falls to TIME, LABEL runs alone, like a quiet ETH; up to 4 at once, forgotten when the timer ends"],
		["ENA NAME", "the boss's name (rest of the line), shown over the field while a boss is there"],
		["ECR COUNT", "stars by the boss's name: the HP bars left after this one"],
	], "enemy"],
	["TEAMS OF BOSSES", [
		["ETB RULE", "this enemy leads a team of bosses, one at a time; it isn't on the field itself. RULE: their next attacks start together once ALL_DOWN are down, or as soon as ONE_DOWN is (which ends the others' attacks, without their bonus)"],
		["ETJ ENEMY", "a boss ($NEW after EBS) joins the team, 3 at most: it gets its own card, timer and bonus, and waits for ETS"],
		["ETS", "the leader is ready: the first attacks start when every boss is (ETW)"],
		["ETD LAST", "a boss's attack is over: it waits where it is and can't be shot. Its bullets stay until every boss is down. LAST 1: it was its last attack. Nothing happens outside of a team ($INTEAM)"],
		["ETW", "a boss is ready for its next attack: it starts when they all are, and $WAITING is 1 until then"],
		["ETA LABEL", "a boss of the team shares its next attack with the others: each one runs this at the same time. An enemy nobody sees runs LABEL (CRD, EHP, EDT...) midway between them; shots at any of them lower its HP, and they all go down with it. $SHARED is 1 until it is gone"],
	], "enemy"],
	["V: VARIABLES", [
		["SET $A VALUE", "same as $A = VALUE"],
		["ARA LIST VALUE", "add a value at the end of list number LIST (64 values at most). 0-63: each thread has its own; 64-127: shared by the enemy's threads. Read with list_get(), list_size()"],
		["ARR LIST VALUE", "remove the first value equal to VALUE"],
		["ARD LIST N", "remove value number N"],
		["ARS LIST N VALUE", "change value number N"],
		["ARC LIST", "empty it"],
		["ARP LIST HOLDS", "take out the ones that are gone: HOLDS 1 enemies, 2 lasers, 3 tasks"],
	], "common"],
	["P: THE PLAYER (one effect of each kind at a time; FRAMES 0: as long as this enemy is there)", [
		["PPU ANGLE SPEED FRAMES", "push: the player drifts toward ANGLE by SPEED a frame, like wind"],
		["PPL X Y SPEED FRAMES", "pull: the player drifts toward X Y"],
		["PSP SHARE FRAMES", "speed: the player moves at SHARE / 256 of the character's speed"],
		["PAR X1 Y1 X2 Y2 FRAMES", "area: the player can't leave this box, reached in FRAMES. It lasts as long as this enemy is there"],
		["PCT FRAMES", "the keys no longer move the player: the script does, with PMB and $INX $INY. FRAMES 0: as long as this enemy is there"],
		["PCL", "stop all of them"],
		["PMB X Y", "move the player by X Y, stopped by the walls and the area"],
		["PHI", "the player is hit, as if by a bullet (not while invincible)"],
		["PIN FRAMES", "nothing hits the player for that long"],
		["PRL WHAT VALUE", "change a rule until the end of the stage: CAN_BOMB, CAN_SHOOT, CAN_FOCUS (0 or 1), GRAZE_POINTS, COLLECT_LINE (its Y), DEATH_POWER_LOSS; or what the player has: SET_LIVES, SET_BOMBS, SET_POWER (100 = 1.00), SET_SCORE"],
	], "common"],
	["T: LEVELS BIGGER THAN THE SCREEN, AND WALLS (TERRAIN)", [
		["TMP TILE BULLETS X Y TEXT", "a map, written TMP TILE BULLETS X Y | AB.A/A..A: rows of letters, TILE units each; the camera starts at X Y of it. BULLETS: what its walls do to the bullets, 0 stop them, 1 bounce them, 2 nothing. Say next what the letters are (TLW, TLE)"],
		["TLW LETTER SURFACE", "that letter (0 = A) is a wall with this look, -1 = plain"],
		["TLE SCRIPT LETTER HP", "that letter is an enemy or an object, spawned when the camera comes close"],
		["TEX", "forget the map and what belongs to it (EAN), the camera goes back to 0 0"],
		["TWA X1 Y1 X2 Y2 FRAMES SURFACE BULLETS SHOTS", "a wall from a corner to the other: the player can't go through it. FRAMES 0: as long as this enemy is there. BULLETS: as in TMP; SHOTS 1: it stops the player's"],
		["TWX", "remove the walls placed by TWA"],
		["TCM X Y [FRAMES] [EASE]", "the camera goes to X Y of the level (the point at the top left of the field). What belongs to the level is carried, the player and the bullets stay"],
		["TCS ANGLE SPEED", "the camera moves all the time; 0 0: it stays"],
		["TCF X Y", "the camera follows the player, who can walk freely X from the sides and Y from the top and bottom. Everything is carried, bullets too"],
	], "common"],
	["DR: DRAWING (only in the code of EDW: nothing stays, it draws again every frame)", [
		["DRL X1 Y1 X2 Y2 WIDTH COLOR OPACITY TOP", "a line, for this frame. OPACITY 256 = opaque; TOP 1: over the bullets"],
		["DRC X Y RADIUS WIDTH COLOR OPACITY TOP", "a circle. WIDTH 0: full"],
		["DRB X1 Y1 X2 Y2 WIDTH COLOR OPACITY TOP", "a box. WIDTH 0: full"],
		["DTB X1 Y1 X2 Y2 WIDTH COLOR OPACITY TOP ANGLE", "a box turned around its middle"],
		["DRS LOOK X Y SIZE ANGLE OPACITY TOP", "the image of a look (ELK). SIZE 256 = its own"],
		["DRT X Y SIZE COLOR OPACITY TOP VALUE TEXT", "a text, written DRT ... | \"Keys: {}\": {} is VALUE"],
	], "common"],
	["D: DIALOGUE (WHO: -1 the player, -2 the boss, -3 the parent, -4 this enemy, or an enemy's number)", [
		["DLG MODE", "1: a dialogue starts: the bullets fade out, nobody can shoot or be hit, and each DSY waits for the shoot key. 2: one that plays by itself while the game goes on, its lines timed. 0: it's over (also by itself if this thread ends)"],
		["DSY WHO FACE TIME X Y TEXT", "say: a speech bubble, written DSY WHO FACE TIME X Y | \"text\". X Y: moves the bubble from its usual place. TIME: frames it stays, 0 = its own (until shoot is pressed, or a time that goes with its length). In a dialogue, $SAYING is 1 until it goes away"],
		["DCH TEXT", "add an answer to the bubble just said, written DCH | \"Yes\". The arrows choose one, the shoot key takes it: $ANSWER, 0 for the first"],
		["DPO WHO ON FACE", "show (1) or hide (0) a portrait: the player's on the left, the others' on the right"],
		["EPO PORTRAIT", "which portrait of assets/assets.json is this enemy's, -1 = none"],
	], "common"],
	["SCREEN AND SOUND", [
		["SCR EFFECT VALUE [FRAMES]", "DARK radius, ROTATE angle, FLIP_X / FLIP_Y 0 or 1, SHAKE strength"],
		["SLE LAYER EFFECT VALUE FRAMES", "an effect on a layer of the field, reached in FRAMES: FX_BLUR, FX_PIXELATE, FX_WAVE (lengths), FX_HUE (an angle), FX_SATURATION, FX_BRIGHTNESS, FX_OPACITY (256 = as usual)"],
		["SFX SOUND [VOLUME PITCH SPEED]", "play a sound, once per frame at most (names: SOUNDS above). VOLUME, PITCH and SPEED: 256 = as it is, 512 = twice (an octave higher, half as long); the pitch doesn't change how long it lasts, nor the speed its pitch", { 1: 256, 2: 256, 3: 256 }],
		["MUS TRACK [FRAMES]", "play a music of assets/assets.json, by its name; the one before fades out over FRAMES. MUS -1: silence"],
		["BPM BEATS [FIRST]", "the beat of the music, for beat_time() and to_beat(): BEATS a minute, the first one FIRST frames after its start"],
		["PRT [V0 V1 V2 V3] TEXT", "(FOR TESTING) show a text in the card tester, written PRT $32 $33 | phase {0:int} at {1:Length}: {0:Length} is value 0 shown as a length (int, Length, Angle, Frames, Scale)"],
		["PNL ON VALUE OUT_OF TEXT", "a row of the info panel under Graze, written PNL 1 $0 0 | \"Medals\": the row with that name shows VALUE (VALUE/OUT_OF when OUT_OF > 0); a new name adds a row, 2 at most. PNL 0 0 0 | \"Medals\" removes it"],
	], "common"],
	["WAITING", [
		["PAU FRAMES", "this thread waits"],
		["STP ON [PLAYER]", "1: stops time: bullets, lasers, the background and every enemy but this one; with PLAYER 1 the player, its shots and the items too. Bullets fired meanwhile hang still. 0: time goes on (also by itself if this thread ends)"],
		["SLO SPEED [FRAMES] [PLAYER]", "slow motion: the speed of the game, 26 (a tenth) to 256 (normal), reached in FRAMES real frames. PLAYER 0: the player and their shots keep their speed. Everything counts slowed frames (PAU, timers); the music goes on. Normal again when this enemy is gone, or with SLO 0, which only ends a slow motion this enemy asked for", { 1: 0, 2: 1 }],
	], "common"],
	["E: SPAWNING ENEMIES", [
		["ESP SCRIPT X Y HP [P0 P1 P2 P3]", "spawn an enemy running SCRIPT: NAME (a USE), NAME.label, or a label here"],
		["EBS SCRIPT X Y HP [P0 P1 P2 P3]", "same, as a boss"],
		["SEC NAME", "a place of the stage that can be played directly (rest of the line): GameState.skip_to()"],
		["RST TEXT", "start this stage again from one of its sections, written RST | \"boss\" (| \"\" : the last one it went past). The player keeps the lives, the score and the kept values (KEP)"],
		["NXT SCRIPT", "another stage takes the place of this one. The player goes on as they are"],
		["KEP NAME VALUE", "keep a value (NAME: a number) for the next stages: read by kept()"],
		["STT LINE TEXT", "a line of the stage's title, written STT 1 | \"Misty Lake\". LINE: 0 the small one above, 1 the title, 2 the small one under it"],
		["STS TIME", "shows the title over the field: TIME frames, and half a second to come and to go"],
	], "stage"],
	["G: BACKGROUND - CAMERA AND TRAVEL", [
		["GSP SPEED [FRAMES] [EASE]", "travel speed along the corridor, per frame (px(2): 2 px a frame; 0 stops; negative goes back)"],
		["GCA PITCH YAW [ROLL] [FRAMES] [EASE]", "camera angles (default deg(-40) 0 0): PITCH up/down, YAW turns (+ right), ROLL tilts the view (+ clockwise)"],
		["GCP X Y [FRAMES] [EASE]", "camera position across the corridor (0 0 = its middle; default 0 px(120))"],
		["GFV ANGLE [FRAMES] [EASE]", "field of view (default deg(60)): smaller zooms in, bigger is wide-angle"],
	], "stage"],
	["G: BACKGROUND - CORRIDOR", [
		["GSZ WIDTH HEIGHT [FRAMES] [EASE]", "corridor size (default px(320) px(400))"],
		["GBE X Y [FRAMES] [EASE]", "bends the corridor: how far right and up it has gone px(1000) ahead, up to px(1000) either way (0 0: straight)"],
		["GTX SIDE SURFACE [FRAMES] [SIZE]", "a side's look, crossfading over FRAMES. SIDE: FLOOR CEILING LEFT_WALL RIGHT_WALL WALLS ALL_SIDES. SIZE: how wide one repeat of the image is (0: as wide as the side)"],
		["GFG NEAR FAR [FRAMES] [EASE]", "fog: starts NEAR away, full at FAR (default px(350) px(1500))"],
		["GFC RED GREEN BLUE [FRAMES]", "fog color, also the color past the fog (0-255 each)"],
		["GFO AMOUNT [FRAMES] [EASE]", "how much the fog hides at its end: 256 everything (default), 0 no fog. Less than 256: what stops there fades into the sky"],
		["GFS AMOUNT [FRAMES] [EASE]", "fog over the whole background, near and far alike, in the fog's color: 0 none (default), 256 nothing else is seen"],
		["GLT LEVEL [FRAMES]", "brightness of the background: 256 normal, 0 black, above 256 brighter"],
	], "stage"],
	["G: BACKGROUND - PLANES (along the corridor, anywhere)", [
		["GPL SURFACE X Y [ANGLE] [WIDTH] [SIZE] [OPACITY] [GLOW] [UPRIGHT]", "adds a plane whose middle is at X Y (0 0 = the corridor's middle, Y up): $PLANE is its number. ANGLE 0: flat, like a floor; deg(90): upright, like a wall. WIDTH 0: as far as one can see. SIZE: how wide one repeat of the image is (0: as wide as the plane). UPRIGHT 1: the image stands up, as on a wall", { 6: 256 }],
		["GPS PLANE SETTING FRAMES EASE A [B] [C]", "changes a setting: PLANE_POSITION X Y, PLANE_ANGLE, PLANE_WIDTH, PLANE_SIZE, PLANE_OPACITY (0-256), PLANE_TINT RED GREEN BLUE (0-255, 255 255 255 = none), PLANE_SCROLL X Y (px a frame: across, and toward the camera), PLANE_GLOW. PLANE: $PLANE kept in a variable, or a side of the corridor: (FLOOR + 1), (WALLS + 1)... Nothing happens if it's gone"],
		["GPT PLANE SURFACE [SIZE] [FRAMES]", "another image on a plane, crossfading"],
		["GPX PLANE [FRAMES]", "fades a plane out, then removes it"],
	], "stage"],
	["G: BACKGROUND - SKY (behind the corridor, above the horizon)", [
		["GSK IMAGE [FRAMES] [WIDTH] [BOTTOM]", "an image in the sky, crossfading (OFF: none). WIDTH: how wide it looks (0: deg(60)), then it's repeated sideways, every other one mirrored. BOTTOM: how high above the horizon it starts. Only seen when the camera looks up enough (GCA)"],
		["GKC RED GREEN BLUE [FRAMES]", "the sky's color, instead of the fog's (0-255 each)"],
		["GKF HEIGHT [FRAMES] [EASE]", "how high the fog goes in the sky, thinner and thinner (default deg(20); 0: only under the horizon)"],
		["GKS SPEED [FRAMES]", "the sky's image turns by SPEED each second (+ to the right)"],
		["GKX [FRAMES]", "no more sky: the fog's color"],
	], "stage"],
	["G: BACKGROUND - OBJECTS (3D, in the corridor)", [
		["GOB OBJECT X Y [SIZE] [DISTANCE] [GLOW]", "one object centered on X Y, DISTANCE ahead (0: at the end of the fog). SIZE 256 = its image's size. PILLAR is a box, the others are flat and face the camera's way. GLOW 256: its bright parts shine (up to 512)", { 3: 256 }],
		["GOR OBJECT X Y SPACING [SIZE] [GLOW] [DISTANCE]", "a row of objects at X Y, one every SPACING along the corridor, until GOX or GDE. The first one is DISTANCE ahead (0: at the end of the fog)", { 4: 256 }],
		["GBX SURFACE X Y WIDTH HEIGHT [DEPTH] [DISTANCE] [GLOW]", "a box centered on X Y, every face covered with a SURFACE; DEPTH (along the corridor) 0: a flat rectangle. DISTANCE ahead (0: at the end of the fog)"],
		["GBR SURFACE X Y SPACING WIDTH HEIGHT [DEPTH] [GLOW] [DISTANCE]", "a row of boxes at X Y, one every SPACING along the corridor, until GOX or GDE. DISTANCE as in GOR"],
		["GBS [MIN_WIDTH] [MIN_HEIGHT] [MIN_DEPTH] [SIZE]", "the sizes of the box or row of boxes just added. With a MIN, each box of the row gets its own size at random, from it to the full one (0: no change that way); they all stand as low. SIZE: how wide one repeat of the image is, from the bottom up (0: it covers the height once)"],
		["GSR OBJECT X Y AMOUNT WIDTH [GAP] [MIN_SIZE] [MAX_SIZE] [DISTANCE] [GLOW]", "scatters objects at random, about AMOUNT of them in sight (up to 200), until GOX or GDE. They stand on Y, over a WIDTH around X, with nothing in the middle GAP. DISTANCE as in GOR", { 6: 256, 7: 256 }],
		["GDS OBJECT SETTING FRAMES EASE A [B] [C]", "changes a setting: OBJECT_POSITION X Y, OBJECT_SIZE (256: its first size for a box or a scatter), OBJECT_ANGLE (tilt, + clockwise), OBJECT_FACING (turned around itself, + to the right), OBJECT_OPACITY (0-256), OBJECT_TINT RED GREEN BLUE (0-255, 255 255 255 = none), OBJECT_GLOW, OBJECT_SPEED (goes along the corridor on its own, per frame: + away from the camera). OBJECT: $DECORATION kept in a variable, after GOB GOR GBX GBR or GSR. Nothing happens if it's gone"],
		["GDE OBJECT", "stops one row or scatter: the objects already there pass by"],
		["GDX OBJECT [FRAMES]", "fades an object, a row or a scatter out, then removes it"],
		["GOX [NOW]", "stop the rows (the objects and boxes already there pass by); NOW 1: remove every object at once"],
	], "stage"],
	["G: BACKGROUND - WEATHER (in the corridor, under enemies and bullets)", [
		["GEF WEATHER [AMOUNT] [Y] [HEIGHT] [FRAMES]", "starts MIST, RAIN, SNOW, PETALS or FIREFLIES, up to 8 at once. AMOUNT 256 = as many as usual (up to 512). They go from the ground Y (default px(-200)) up to HEIGHT above it (0: as each usually does). FRAMES: comes little by little", { 1: 256, 2: -51200 }],
		["GES EFFECT SETTING FRAMES EASE A [B] [C]", "changes a setting: WEATHER_AMOUNT, WEATHER_HEIGHT, WEATHER_WIND X Y (per frame: + to the right, + toward the camera), WEATHER_TINT RED GREEN BLUE (its color, 0-255). EFFECT: $WEATHER kept in a variable, after GEF. Nothing happens if it's gone"],
		["GEX EFFECT [FRAMES]", "less and less of an effect, then it's removed"],
	], "stage"],
	["G: BACKGROUND - STILL IMAGE AND SPELL CARD BACKGROUND", [
		["GIM IMAGE [FRAMES]", "show a still image instead of the corridor, crossfading (CORRIDOR: back to the corridor)"],
		["GSC SPELL [FRAMES]", "a spell card background over the stage background, fading in (OFF: fade it out)"],
	], "stage"],
	["G: BACKGROUND - EFFECTS (on the whole background, under enemies and bullets)", [
		["GFX EFFECT AMOUNT [FRAMES] [EASE]", "BLUR px(radius), GLOW intensity (256 = full, up to 1024), GLOW_LEVEL brightness that glows (0-256, default 160), GLOW_SIZE px(radius) (default px(10)), SATURATION / CONTRAST (256 normal), VIGNETTE shadow around the border (0-256), VIGNETTE_SIZE how far in it reaches (0-256, default 128), WOBBLE px(wave size) (max px(12)), WOBBLE_SPEED (default 32), HAZE drifting fog (0-256), HAZE_SPEED px(drift a frame) (default 64)"],
		["GVC RED GREEN BLUE [FRAMES]", "color of the VIGNETTE border shadow (0-255 each, default 0 0 0)"],
		["GHC RED GREEN BLUE [FRAMES]", "color of the HAZE (0-255 each, default 200 205 225)"],
		["GGA X Y RADIUS [FRAMES] [EASE]", "where the GLOW is: a circle around X Y (field position, like enemies), fading out from half the RADIUS to the RADIUS; RADIUS 0 = the whole background (default)"],
	], "stage"],
]

# Top of opcodes.md
const GUIDE := """# Full documentation: ecl/ecl_reference.html (open it in a browser)
# UNITS: 256 units = 1 px (write px(64)); angles 0-4095 for a full turn (write deg(90)), 0 = right, 1024 = down
# VARIABLES: $0-$31 shared by the enemy's threads, $32-$63 local to each thread
# BUILT-IN (read-only): $X $Y $PX $PY $AIM $DIST $T $HP $MAXHP $SLAVE $PARX $PARY $PHP
#                       $FW $FH $CX $CY $LVL $RANG $TIME $ENEMIES $BOSS
#                       $BOSSX $BOSSY $BOSSHP (a boss must be there), $MOVING (1 until a MOV arrives)
#                       $SELFX $SELFY (this enemy, even in an event thread)
#                       $NEW (the last enemy spawned, 0 if none), $LASER (the last laser fired, 0 if none), $RES $RES2 (what the last CAL returned),
#                       $TASK (the last thread started by TGO), $PLANE (the last plane added by GPL, 0 if none),
#                       $DECORATION (the last object, row or scatter added, 0 if none), $WEATHER (the last effect started by GEF, 0 if none)
#                       $LIVES $BOMBS $POWER (hundredths) $GRAZE $FOCUS $BOMBING (the player's)
#                       $SAYING (1 while the bubble of a DSY of this thread is there)
#                       $STAGE (the stage's number, 0 if none is running)
#                       $SKIPPING (1 while the stage is played in fast forward, up to a section)
#                       $TEAM (the bosses still in the team), $INTEAM (1 for a boss of the team), $WAITING (1 while it waits for the others), $SHARED (1 while the attack they share is there)
#                       $CAMX (where the camera is in the level)
#                       $CAMY (and its Y)
#                       $MAPW (the width of the level (TMP), the field's without a map)
#                       $MAPH (and its height)
#                       $INX (the direction the keys ask for: -1 left, 1 right)
#                       $INY (-1 up, 1 down)
#                       $PSPEED (the speed of the player, units per frame)
#                       $GROUND (1 if the player stands on a wall or on the bottom of the area)
#                       $ANSWER (the answer chosen in the last question (DCH), 0 = the first)
#                       $SCORE (the player's score)
# EVENTS: in an event thread, $X $Y $AIM $DIST are the bullet's / laser's;
#         $32 angle, $33 speed, $34 value, $35 color, $36 length (lasers)
# COMMENTS: # anywhere on a line
# USE NAME "file"   load another script (path relative to this file), for ESP / EBS
# OPT OPTION        read before a stage starts: NO_DIFFICULTY (the menu doesn't ask for one) or FULL_POWER (the player starts at full power)
# SOUNDS (SFX): {sounds}
#   The files: SoundPlayer.FILES (assets/sfx)
# NAMES for the stage commands: SIDE ({sides}),
#   SURFACE ({surfaces}),
#   IMAGE ({images}, or CORRIDOR), OBJECT ({props}),
#   SPELL ({spells}, or OFF). The art: assets/scenery, listed in SceneryCatalog
#   SETTING of a plane ({planes})
#   SETTING of an object ({objects})
#   WEATHER ({weather}), SETTING of one ({weathers})
#   EFFECT ({effects})
#
# ASSIGNMENTS:   $A = EXPR    $A += EXPR   (also -= *= /= %=)   spaces allowed
# EXPRESSIONS:   any argument; with spaces, put it in ( )
#   + - * / %  == != < <= > >=  && || !  ( )
#   px(n) deg(n) rand(a, b) sin(angle, len) cos(angle, len) angle(dx, dy) dist(dx, dy)
#   abs(v) min(a, b) max(a, b) clamp(v, low, high) pick(condition, a, b)
#   item(n, v0, v1, ...) value number n of a list of constants (past the end: from the start again)
#   enemy_x(e) enemy_y(e) enemy_hp(e) enemy_alive(e) enemy_moving(e) enemy_age(e) another enemy, by its
#   number ($NEW), enemy_var(e, n) its $n; task_running(task): a thread of this enemy ($TASK). Gone: its x and y are this enemy's, the others 0
#   laser_x(l) laser_y(l) laser_angle(l) laser_tip_x(l) laser_tip_y(l) laser_alive(l) laser_on(l) a laser, by its number ($LASER); gone: the same
#   sqrt(v) lerp(from, to, amount) ease(amount, EASE): amounts from 0 to 256
#   list_get(list, n) list_size(list) list_alive(list, holds): a list (ARA), by its number; list_alive: its size, after ARP
#   got_message(n) 1 during the frame after MSG n
#   nearest_enemy(kinds, x, y) the number of the nearest other enemy of one of these kinds (EKI; 0 = any), 0 if none
#   next_enemy(kinds, e) to go over them: the first one for e = 0, then the one after e; 0 at the end
#   count_enemies(kinds) how many there are
#   enemy_class(e) its class (ECN), 0 if it's gone
#   entity_angle(e) entity_speed(e) on_ground(e) is_moving(e) how one moves: e a number, -1 this one, -2 the player (EOR -2)
#   team_boss(n, own) the number of boss n of its team (0 the first), 0 if it's gone. Outside of a team: itself if own is 1, else 0
#   count_bullets(x, y, radius) how many bullets are there
#   clear_group(group, frames) removes a group like XCL, and gives how many bullets that was
#   clear_circle(group, frames, x, y, radius) the same in a circle; the lasers stay
#   clear_box(group, frames, x, y, width, height, angle) the same in a box turned around its middle X Y
#   beat_time(beats) how long some beats last, in frames; beats in 256ths (256 = one)
#   to_beat(beats) frames until the next beat (256), half beat (128), group of 4 (1024)...; 1 or more
#   is_pressed(key) 1 on the frame the player presses it: 16 shoot, 32 focus, 64 charge, 128 bomb, 1 2 4 8 up down left right
#   is_held(key) 1 while the player holds it
#   rule(n) a rule of the player (PRL)
#   kept(name, value) a value kept by KEP, or value if it never was
#   other_bullet(n) in a BTC event, the bullet touched: 0 x, 1 y, 2 angle, 3 speed, 4 color, 5-8 its values (BVL)
# POINTS (for X Y argument pairs, made into two arguments): (X, Y)  @ME @PLAYER @CENTER @PARENT
#   polar(angle, len)   they add up: MOV (@CENTER + polar($32, px(80))) 60
"""

# --- Read from FAMILIES at startup (by name) --------------------------------
static var ARG_COUNT := {}    # [minimum, maximum] written arguments
static var DEFAULTS := {}     # { argument index: value } for omitted arguments, when not 0
static var LABEL_ARG := {}    # which argument is a LABEL
static var SCRIPT_ARG := {}   # which argument is a SCRIPT
static var DEST_ARGS := {}    # how many leading arguments are variables written to
static var ARG_NAMES := {}    # the arguments' names, in order (where points may go: X Y pairs)

# Reads the instruction table at startup
static func _static_init() -> void:
	var order: Array[String] = []
	for family in FAMILIES:
		for entry in family[1]:
			var words: PackedStringArray = entry[0].replace("[", " [ ").replace("]", " ] ").split(" ", false)
			var name := words[0]
			order.append(name)
			var required := 0
			var total := 0
			var optional := false
			var dests := 0
			var arg_names := PackedStringArray()
			for w in words.slice(1):
				if w == "[":
					optional = true
					continue
				if w == "]":
					optional = false
					continue
				arg_names.append(w)
				if w == "LABEL":
					LABEL_ARG[name] = total
				elif w == "SCRIPT":
					SCRIPT_ARG[name] = total
				elif w.begins_with("$") and total == dests:
					dests += 1
				total += 1
				if not optional:
					required += 1
			ARG_COUNT[name] = [required, total]
			ARG_NAMES[name] = arg_names
			if entry.size() > 2:
				DEFAULTS[name] = entry[2]
			if dests > 0:
				DEST_ARGS[name] = dests
	# The enum and the table must list the same instructions, in the same order
	var enum_order: Array[String] = []
	for key in Opcodes.keys():
		enum_order.append(key)
	if order != enum_order:
		push_error("ECLInstructions: FAMILIES and Opcodes list different instructions or orders")
	for name in order:
		if not MEANINGS.has(name) or not spells(MEANINGS[name], name):
			push_error("ECLInstructions: MEANINGS needs an entry for %s whose capitals spell it" % name)
	var part_keys := PARTS.map(func(p): return p[0])
	for family in FAMILIES:
		if not family[2] in part_keys:
			push_error("ECLInstructions: family '%s' has an unknown part '%s'" % [family[0], family[2]])

# Builds the text of opcodes.md
# (The name lists in GUIDE are filled in from ECLParser's enums: they never
# go out of date)
static func reference_text() -> String:
	var guide := GUIDE.format({
		"sounds": names_text(ECLNames.Sounds),
		"sides": names_text(ECLNames.Sides),
		"planes": names_text(ECLNames.PlaneSettings),
		"objects": names_text(ECLNames.ObjectSettings),
		"weather": names_text(ECLNames.Weather),
		"weathers": names_text(ECLNames.WeatherSettings),
		"surfaces": names_text(ECLNames.Surfaces),
		"images": names_text(ECLNames.Images),
		"props": names_text(ECLNames.Props),
		"spells": names_text(ECLNames.SpellBacks),
		"effects": names_text(ECLNames.Effects),
	})
	var lines := PackedStringArray([guide])
	for part in PARTS:
		lines.append("#" + "=".repeat(79))
		lines.append("# " + part[1])
		for line in part[2]:
			lines.append("#   " + line)
		lines.append("#" + "=".repeat(79))
		lines.append("")
		for family in FAMILIES:
			if family[2] != part[0]:
				continue
			lines.append("# ----- %s -----" % family[0])
			for entry in family[1]:
				var signature: String = entry[0]
				if signature.begins_with("CRD"):
					signature = "CRD FRAMES Name of the card"
				elif signature.begins_with("ENA"):
					signature = "ENA Name of the boss"
				lines.append("%s # (%s) %s" % [signature.rpad(32), MEANINGS.get(signature.get_slice(" ", 0), ""), entry[1]])
			lines.append("")
	return "\n".join(lines)

# True if the capitals of meaning spell name ("SPawn Ring" spells SPR)
static func spells(meaning: String, name: String) -> bool:
	var capitals := ""
	for ch in meaning:
		if ch >= "A" and ch <= "Z":
			capitals += ch
	return capitals == name

# An enum's names, as text wrapped to fit the reference's comment lines
static func names_text(names: Dictionary) -> String:
	var out := ""
	var line := 0
	for name: String in names.keys():
		if line > 0 and line + name.length() > 70:
			out += "\n#   "
			line = 0
		elif line > 0:
			out += " "
			line += 1
		out += name
		line += name.length()
	return out
