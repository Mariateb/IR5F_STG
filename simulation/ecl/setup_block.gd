extends RefCounted
class_name SetupBlock

# ---------------------------------------------------------------------------
# A bullet setup prepared once: the instructions from a BRS to the last one that
# only describes the bullet (BST, BSP, BSQ...). Scripts make the same setup
# again for each volley and each on_burst: instead of running its instructions
# one by one, EclVM writes their result in one go. The instructions with a
# variable or a calculation still run, each time.
#
# It gives exactly what the instructions give. To let another instruction in, it
# must only write in the setup, and what it writes must only depend on its
# arguments: add it to WRITES.
# ---------------------------------------------------------------------------

# What each instruction writes that BRS doesn't reset (BRS: see EnemyState.reset_behavior)
static var WRITES := make_writes()

static func make_writes() -> Dictionary:
	var O := ECLInstructions.Opcodes
	var B := BulletState
	return {
		O.BST: [B.CFG_TYPE, B.CFG_COLOR, B.CFG_ROT_MODE, B.CFG_ROT_VALUE, B.CFG_RADIUS],
		O.BHB: [B.CFG_RADIUS], O.BGP: [B.CFG_GROUP], O.BSP: [B.CFG_SPAWN], O.BGH: [B.CFG_SPAWN],
		O.BSZ: [B.CFG_SCALE, B.CFG_SCALE_TARGET, B.CFG_SCALE_FRAMES],
		O.BAL: [B.CFG_ALPHA, B.CFG_ALPHA_TARGET, B.CFG_ALPHA_FRAMES],
		O.BOF: [], O.BDL: [], O.BAC: [], O.BCV: [], O.BGR: [], O.BWL: [], O.BRC: [], O.BRN: [],
		O.BEV: [], O.BWE: [], O.BNP: [], O.BOR: [], O.BSQ: [], O.BHP: [], O.BDE: [],
	}

# What BRS resets after the steps
const RESET_KEYS := [BulletState.CFG_BOUNCE_EVENT, BulletState.CFG_NEAR, BulletState.CFG_VALUES, BulletState.CFG_TRAIL,
	BulletState.CFG_HP, BulletState.CFG_DEATH_EVENT, BulletState.CFG_TOUCH_GROUPS, BulletState.CFG_TOUCH_EVENT]

var last := 0                       # address of the last word of the last instruction
var count := 0                      # how many instructions
var step_count := 0                 # how many BSQ...
var steps_end := 0                  # ...and where they end in the setup
var keys := PackedInt32Array()      # what to write in the setup...
var values := PackedInt32Array()    # ...and what
var live := PackedInt32Array()      # addresses of the instructions to run each time...
var live_steps := PackedInt32Array()   # ...and the BSQ before each one

# Which instructions from the BRS at `address` go together, and what they write.
# Their result is read once they ran: read_values
static func find(code: PackedInt32Array, address: int) -> SetupBlock:
	var O := ECLInstructions.Opcodes
	var block := SetupBlock.new()
	block.last = address
	block.count = 1
	var written := {}
	for key in RESET_KEYS:
		written[key] = true
	var seen := {}   # opcode -> does it run each time?
	var at := address + 1
	while at < code.size():
		var opcode := code[at] & 0xFF
		var mask := code[at] >> 8
		# The same one twice: only the last one counts, so they can't be sorted out
		if not WRITES.has(opcode) or (seen.has(opcode) and opcode != O.BSQ):
			break
		# These two write the hitbox: their order counts
		if (opcode == O.BHB and seen.get(O.BST, false)) or (opcode == O.BST and seen.get(O.BHB, false)):
			break
		if (opcode == O.BGH and seen.get(O.BSP, false)) or (opcode == O.BSP and seen.get(O.BGH, false)):   # so do these, the spawn effect
			break
		if opcode == O.BSQ and (block.step_count >= BulletState.MAX_STEPS or mask & 3 != ECLExpr.ARG_CONST or code[at + 1] == ECLNames.Steps.FOLLOW):
			break   # a mistake, or it could be one: BSQ says it itself
		seen[opcode] = mask != 0
		if mask != 0:
			block.live.append(at)
			block.live_steps.append(block.step_count)
		else:
			for key in WRITES[opcode]:
				written[key] = true
		if opcode == O.BSQ:
			block.step_count += 1
		block.last = at + ECLInstructions.ARG_COUNT[O.keys()[opcode]][1]
		block.count += 1
		at = block.last + 1
	block.steps_end = BulletState.CFG_STEPS + block.step_count * BulletState.STEP_SIZE
	for key in range(BulletState.CFG_OFFSET, block.steps_end):
		written[key] = true
	block.keys = PackedInt32Array(written.keys())
	block.keys.sort()
	return block

# Keeps what the instructions wrote in the setup starting at `row`
func read_values(cfg: PackedInt32Array, row: int) -> void:
	values.resize(keys.size())
	for k in keys.size():
		values[k] = cfg[row + keys[k]]
