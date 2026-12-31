extends EclVM
class_name EclActions

# ---------------------------------------------------------------------------
# What every instruction does, except control flow (EclVM.run_thread):
# movement, bullet setup, shots, lasers, fired bullets, enemies, variables,
# spell cards, the screen, sound, and the stage background (run_scenery). Grouped like the reference (opcodes.md).
# Each case reads its arguments with arg() / next_value(), in order.
# ---------------------------------------------------------------------------

# Runs one instruction that isn't control flow
# Every op_ method returns false to stop the thread this frame
func run_action(enemy: int, opcode: int, mask: int) -> bool:
	if actions.is_empty():
		build_actions()
	if opcode < 0 or opcode >= actions.size() or not actions[opcode].is_valid():
		ScriptReport.error("invalid opcode %d" % opcode)
		t_active[cur] = 0
		return false
	return actions[opcode].call(enemy, opcode, mask)

# What EOR can order another enemy to do
static var ORDERS: Array = ["MOV", "MRN", "MBD", "MVS", "MVT", "MVC", "MVP", "MBZ", "MCR", "MSO", "MSP", "MAN", "MTU", "MAC", "MCV", "MHO", "MAI", "MGR", "MWL", "MHW", "ELK", "EIT", "EHP", "EHS", "EDL", "SET", "EWA", "EAN"].map(
		func(name): return ECLInstructions.Opcodes[name])

# The ones the player takes too (EOR -2)
static var PLAYER_ORDERS: Array = ["MOV", "MRN", "MVS", "MVT", "MVC", "MBZ", "MCR", "MSO", "MSP", "MAN", "MTU", "MAC", "MCV", "MGR", "MWL"].map(
		func(name): return ECLInstructions.Opcodes[name])

# What describes an enemy at the start of its script (run_setup)
static var SETUP: Array = ["SET", "EKI", "ECN", "MST", "MGR", "MWL", "MHW", "MBE", "ERO", "ETC", "ESH", "EWA", "EAN", "ELK", "EPO", "EHB", "EIT", "EDT", "EHP"].map(
		func(name): return ECLInstructions.Opcodes[name])

const PRINT_VALUES := 4   # in one PRT

# What a stage doesn't do while it skips to a section: enemies, shots, sounds,
# dialogues. The rest (background, music, variables) is done as usual
static var SKIPPED: Array = ["ENM", "ESP", "EBS", "SPA", "SPR", "SPF", "SPL", "SPC", "SPG", "SPS", "SPW", "LFX", "LSH", "LCV", "SFX", "STP", "DLG", "DSY", "DPO", "PRT", "ENA", "WAR", "WLN", "XZN", "XAT", "DCH", "PMB", "PHI", "PIN", "RST", "NXT", "STT", "STS"].map(
		func(name): return ECLInstructions.Opcodes[name])
# How many words follow each opcode (its arguments, or the text of the rest of the line)
static var ARG_WORDS := {}   # filled on first use

# Opcode to method table
var actions: Array[Callable] = []

# Fills the opcode to method table
func build_actions() -> void:
	actions.resize(ECLInstructions.Opcodes.size())
	var O := ECLInstructions.Opcodes
	actions[O.MOV] = op_mov
	actions[O.MRN] = op_mrn
	actions[O.MVS] = op_mvs
	actions[O.MVT] = op_mvt
	actions[O.MVC] = op_mvc
	actions[O.MVP] = op_mvp
	actions[O.MBZ] = op_mbz
	actions[O.MBD] = op_mbd
	actions[O.BST] = op_bst
	actions[O.BHB] = op_bhb
	actions[O.BOF] = op_bof
	actions[O.BDL] = op_bdl
	actions[O.BAC] = op_bac
	actions[O.BCV] = op_bcv
	actions[O.BGR] = op_bgr
	actions[O.BWL] = op_bwl
	actions[O.BRC] = op_brc
	actions[O.BSP] = op_bsp
	actions[O.BGH] = op_bgh
	actions[O.BRN] = op_brn
	actions[O.BSQ] = op_bsq
	actions[O.BRS] = op_brs
	actions[O.BGP] = op_bgp
	actions[O.BEV] = op_bev
	actions[O.BWE] = op_bwe
	actions[O.BNP] = op_bnp
	actions[O.BVL] = op_bvl
	actions[O.BVS] = op_bvs
	actions[O.BTR] = op_btr
	actions[O.BHP] = op_bhp
	actions[O.BDE] = op_bde
	actions[O.BTC] = op_btc
	actions[O.BVA] = op_bva
	actions[O.BTA] = op_bta
	actions[O.BSS] = op_bss
	actions[O.PPU] = op_ppu
	actions[O.DLG] = op_dlg
	actions[O.DSY] = op_dsy
	actions[O.DCH] = op_dch
	actions[O.DPO] = op_dpo
	actions[O.EPO] = op_epo
	actions[O.PPL] = op_ppl
	actions[O.PSP] = op_psp
	actions[O.PAR] = op_par
	actions[O.PCT] = op_pct
	actions[O.PCL] = op_pcl
	actions[O.PMB] = op_pmb
	actions[O.PHI] = op_phi
	actions[O.PIN] = op_pin
	actions[O.PRL] = op_prl
	actions[O.TMP] = op_tmp
	actions[O.TLW] = op_tlw
	actions[O.TLE] = op_tle
	actions[O.TEX] = op_tex
	actions[O.TWA] = op_twa
	actions[O.TWX] = op_twx
	actions[O.TCM] = op_tcm
	actions[O.TCS] = op_tcs
	actions[O.TCF] = op_tcf
	actions[O.DRL] = op_drl
	actions[O.DRC] = op_drc
	actions[O.DRB] = op_drb
	actions[O.DTB] = op_drb
	actions[O.DRS] = op_drs
	actions[O.DRT] = op_drt
	actions[O.BFL] = op_bfl
	actions[O.BFZ] = op_bfz
	actions[O.BOR] = op_bor
	actions[O.BSZ] = op_bsz_bal
	actions[O.BAL] = op_bsz_bal
	actions[O.SFR] = op_sfr
	actions[O.MIR] = op_mir
	actions[O.STP] = op_stp
	actions[O.SLO] = op_slo
	actions[O.LFX] = op_lfx
	actions[O.LSH] = op_lsh
	actions[O.LCV] = op_lcv
	actions[O.LSQ] = op_lsq
	actions[O.LTU] = op_ltu
	actions[O.LTT] = op_ltt
	actions[O.LAM] = op_lam
	actions[O.LMV] = op_lmv
	actions[O.LSP] = op_lsp
	actions[O.LFZ] = op_lfz
	actions[O.LEN] = op_len
	actions[O.XCL] = op_xcl
	actions[O.XFZ] = op_xfz
	actions[O.XSQ] = op_xsq
	actions[O.XAT] = op_xat
	actions[O.XZN] = op_xzn
	actions[O.XAR] = op_xar
	actions[O.WAR] = op_war
	actions[O.WLN] = op_wln
	actions[O.SPA] = op_spa
	actions[O.SPR] = op_spr
	actions[O.SPF] = op_spf
	actions[O.SPL] = op_spl
	actions[O.SPC] = op_spc
	actions[O.SPG] = op_spg
	actions[O.SPS] = op_sps
	actions[O.SPW] = op_spw
	actions[O.BEZ] = op_bez
	actions[O.CRV] = op_crv
	actions[O.MCR] = op_mcr
	actions[O.ENM] = op_enm
	actions[O.EDL] = op_edl
	actions[O.ESP] = op_esp_ebs
	actions[O.EBS] = op_esp_ebs
	actions[O.SEC] = op_sec
	actions[O.RST] = op_rst
	actions[O.STT] = op_stt
	actions[O.STS] = op_sts
	actions[O.NXT] = op_nxt
	actions[O.KEP] = op_kep
	actions[O.ELK] = op_elk
	actions[O.EDT] = op_edt
	actions[O.EHP] = op_ehp
	actions[O.EHS] = op_ehs
	actions[O.ETH] = op_eth
	actions[O.EPS] = op_eps
	actions[O.EIT] = op_eit
	actions[O.EOR] = op_eor
	actions[O.ETG] = op_etg
	actions[O.SET] = op_set
	actions[O.ARA] = op_ara
	actions[O.ARR] = op_arr
	actions[O.ARD] = op_ard
	actions[O.ARS] = op_ars
	actions[O.ARC] = op_arc
	actions[O.ARP] = op_arp
	actions[O.CRD] = op_crd
	actions[O.CTY] = op_cty
	actions[O.CGO] = op_cgo
	actions[O.CGD] = op_cgd
	actions[O.CFL] = op_cfl
	actions[O.CEN] = op_cen
	actions[O.ENA] = op_ena
	actions[O.ECR] = op_ecr
	actions[O.ETB] = op_etb
	actions[O.ETJ] = op_etj
	actions[O.ETS] = op_ets
	actions[O.ETD] = op_etd
	actions[O.ETW] = op_etw
	actions[O.ETA] = op_eta
	actions[O.TMR] = op_tmr
	actions[O.ETT] = op_ett
	actions[O.EPL] = op_epl
	actions[O.EMS] = op_ems
	actions[O.MSG] = op_msg
	actions[O.EKI] = op_eki
	actions[O.ERO] = op_ero
	actions[O.ETC] = op_etc
	actions[O.ESH] = op_esh
	actions[O.EDW] = op_edw
	actions[O.EWA] = op_ewa
	actions[O.EAN] = op_ean
	actions[O.ECN] = op_ecn
	actions[O.EHB] = op_ehb
	actions[O.MSO] = op_mso
	actions[O.MSP] = op_msp
	actions[O.MAN] = op_man
	actions[O.MTU] = op_mtu
	actions[O.MAC] = op_mac
	actions[O.MCV] = op_mcv
	actions[O.MHO] = op_mho
	actions[O.MAI] = op_mai
	actions[O.MST] = op_mst
	actions[O.MGR] = op_mgr
	actions[O.MWL] = op_mwl
	actions[O.MHW] = op_mhw
	actions[O.MBE] = op_mbe
	actions[O.SCR] = op_scr
	actions[O.SLE] = op_sle
	actions[O.SFX] = op_sfx
	actions[O.MUS] = op_mus
	actions[O.BPM] = op_bpm
	actions[O.PRT] = op_prt
	actions[O.PNL] = op_pnl
	actions[O.GSP] = op_scenery
	actions[O.GCA] = op_scenery
	actions[O.GCP] = op_scenery
	actions[O.GFV] = op_scenery
	actions[O.GSZ] = op_scenery
	actions[O.GTX] = op_scenery
	actions[O.GPL] = op_scenery
	actions[O.GPS] = op_scenery
	actions[O.GPT] = op_scenery
	actions[O.GPX] = op_scenery
	actions[O.GSK] = op_scenery
	actions[O.GKC] = op_scenery
	actions[O.GBE] = op_scenery
	actions[O.GKF] = op_scenery
	actions[O.GKS] = op_scenery
	actions[O.GKX] = op_scenery
	actions[O.GSR] = op_scenery
	actions[O.GDS] = op_scenery
	actions[O.GDE] = op_scenery
	actions[O.GDX] = op_scenery
	actions[O.GEF] = op_scenery
	actions[O.GES] = op_scenery
	actions[O.GEX] = op_scenery
	actions[O.GFG] = op_scenery
	actions[O.GFC] = op_scenery
	actions[O.GFO] = op_scenery
	actions[O.GFS] = op_scenery
	actions[O.GLT] = op_scenery
	actions[O.GOB] = op_scenery
	actions[O.GOR] = op_scenery
	actions[O.GBX] = op_scenery
	actions[O.GBR] = op_scenery
	actions[O.GBS] = op_scenery
	actions[O.GOX] = op_scenery
	actions[O.GIM] = op_scenery
	actions[O.GSC] = op_scenery
	actions[O.GFX] = op_scenery
	actions[O.GVC] = op_scenery
	actions[O.GHC] = op_scenery
	actions[O.GGA] = op_scenery

# ---------------- M: movement ----------------
@warning_ignore("integer_division", "unused_parameter")
# MOV: moves to a spot
func op_mov(enemy: int, opcode: int, mask: int) -> bool:
	var target_x := arg(enemy, mask, 0)
	var target_y := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	var easing := arg(enemy, mask, 3)
	start_move(target(enemy), target_x, target_y, frames, easing)
	return true

@warning_ignore("unused_parameter")
# MBZ: moves along a Bezier curve, with easing
func op_mbz(enemy: int, opcode: int, mask: int) -> bool:
	start_curve_move(target(enemy), arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3),
			arg(enemy, mask, 4), arg(enemy, mask, 5), arg(enemy, mask, 6), arg(enemy, mask, 7))
	return true

@warning_ignore("unused_parameter")
# MCR: moves along the thread's CRV curve, with easing
func op_mcr(enemy: int, opcode: int, mask: int) -> bool:
	var frames := arg(enemy, mask, 0)
	var easing := arg(enemy, mask, 1)
	if t_is_shape[cur] == 0:
		ScriptReport.error("MCR needs a CRV before it")
		return true
	start_shape_move(target(enemy), t_curve.slice(cur * CURVE_SIZE, (cur + 1) * CURVE_SIZE), frames, easing)
	return true

@warning_ignore("integer_division", "unused_parameter")
# MRN: moves to a random spot nearby
func op_mrn(enemy: int, opcode: int, mask: int) -> bool:
	var range_x := arg(enemy, mask, 0)
	var range_y := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	var easing := arg(enemy, mask, 3)
	var who := target(enemy)
	var target_x := clampi(x_pos[who] + random_range(-range_x, range_x), bound_x1[who], bound_x2[who])
	var target_y := clampi(y_pos[who] + random_range(-range_y, range_y), bound_y1[who], bound_y2[who])
	start_move(who, target_x, target_y, frames, easing)
	return true

@warning_ignore("integer_division", "unused_parameter")
# MVS: moves at an angle and speed
func op_mvs(enemy: int, opcode: int, mask: int) -> bool:
	var move_angle := arg(enemy, mask, 0)
	var move_speed := arg(enemy, mask, 1)
	set_velocity(target(enemy), move_angle, move_speed)
	start_from_settings(target(enemy))
	return true

@warning_ignore("integer_division", "unused_parameter")
# MVT: turns and accelerates
func op_mvt(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	turn[who] = arg(enemy, mask, 0)
	accel[who] = arg(enemy, mask, 1)
	turn_frames[who] = -1
	accel_frames[who] = -1
	return true

# A time given by a script: 0 = forever, which is -1 in the arrays
func frames_or_forever(frames: int) -> int:
	return frames if frames > 0 else -1

@warning_ignore("unused_parameter")
# MSO: stops, gravity too
func op_mso(enemy: int, opcode: int, mask: int) -> bool:
	stop_moving(target(enemy))
	return true

@warning_ignore("unused_parameter")
# MSP: changes the speed
func op_msp(enemy: int, opcode: int, mask: int) -> bool:
	back_to_free_flight(target(enemy))
	speed[target(enemy)] = maxi(arg(enemy, mask, 0), 0)
	return true

@warning_ignore("unused_parameter")
# MAN: changes the direction
func op_man(enemy: int, opcode: int, mask: int) -> bool:
	back_to_free_flight(target(enemy))
	angle[target(enemy)] = arg(enemy, mask, 0) & GameBoard.ANGLE_MASK
	return true

@warning_ignore("unused_parameter")
# MTU: turns at once
func op_mtu(enemy: int, opcode: int, mask: int) -> bool:
	back_to_free_flight(target(enemy))
	angle[target(enemy)] = (angle[target(enemy)] + arg(enemy, mask, 0)) & GameBoard.ANGLE_MASK
	return true

@warning_ignore("unused_parameter")
# MAC: accelerates every frame
func op_mac(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	has_gravity[who] = 1
	accel[who] = arg(enemy, mask, 0)
	accel_frames[who] = frames_or_forever(arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# MCV: turns every frame
func op_mcv(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	has_gravity[who] = 1
	turn[who] = arg(enemy, mask, 0)
	turn_frames[who] = frames_or_forever(arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# MHO: turns toward the player every frame
func op_mho(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	back_to_free_flight(who)
	home_turn[who] = absi(arg(enemy, mask, 0))
	home_frames[who] = frames_or_forever(arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# MAI: goes toward the player
func op_mai(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	back_to_free_flight(who)
	angle[who] = Math.iatan2(player.x_pos - x_pos[who], player.y_pos - y_pos[who])
	var new_speed := arg(enemy, mask, 0)   # (arg moves on to the next one: once each)
	if new_speed > 0:
		speed[who] = new_speed
	return true

@warning_ignore("unused_parameter")
# MST: what its class says about its movement
func op_mst(enemy: int, opcode: int, mask: int) -> bool:
	own_accel[enemy] = arg(enemy, mask, 0)
	own_accel_frames[enemy] = frames_or_forever(arg(enemy, mask, 1))
	own_turn[enemy] = arg(enemy, mask, 2)
	own_turn_frames[enemy] = frames_or_forever(arg(enemy, mask, 3))
	top_speed[enemy] = maxi(arg(enemy, mask, 4), 0)
	return true

@warning_ignore("unused_parameter")
# MGR: gravity
func op_mgr(enemy: int, opcode: int, mask: int) -> bool:
	set_gravity(target(enemy), arg(enemy, mask, 0), arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# MWL: bounces or wraps on the edges of the field
func op_mwl(enemy: int, opcode: int, mask: int) -> bool:
	set_edges(target(enemy), arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2))
	return true

@warning_ignore("unused_parameter")
# MHW: walls stop it
func op_mhw(enemy: int, opcode: int, mask: int) -> bool:
	hits_walls[target(enemy)] = int(arg(enemy, mask, 0) != 0)
	return true

@warning_ignore("unused_parameter")
# MBE: what runs when it bounces
func op_mbe(enemy: int, opcode: int, mask: int) -> bool:
	bounce_label[enemy] = next_value(enemy)
	return true

@warning_ignore("integer_division", "unused_parameter")
# MVC: orbits a point
func op_mvc(enemy: int, opcode: int, mask: int) -> bool:
	var cx := arg(enemy, mask, 0)
	var cy := arg(enemy, mask, 1)
	var orbit_r := arg(enemy, mask, 2)
	var start_angle := arg(enemy, mask, 3)
	var spin := arg(enemy, mask, 4)
	var radius_speed := arg(enemy, mask, 5)
	start_orbit(target(enemy), Move.ORBIT, cx, cy, orbit_r, start_angle, spin, radius_speed)
	return true

@warning_ignore("integer_division", "unused_parameter")
# MVP: orbits the parent
func op_mvp(enemy: int, opcode: int, mask: int) -> bool:
	var orbit_r := arg(enemy, mask, 0)
	var start_angle := arg(enemy, mask, 1)
	var spin := arg(enemy, mask, 2)
	var radius_speed := arg(enemy, mask, 3)
	var who := target(enemy)
	start_orbit(who, Move.ORBIT_PARENT, x_pos[who], y_pos[who], orbit_r, start_angle, spin, radius_speed)
	return true

@warning_ignore("integer_division", "unused_parameter")
# MBD: bounds for MRN
func op_mbd(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	bound_x1[who] = arg(enemy, mask, 0)
	bound_y1[who] = arg(enemy, mask, 1)
	bound_x2[who] = arg(enemy, mask, 2)
	bound_y2[who] = arg(enemy, mask, 3)
	return true

# ---------------- B: bullet setup ----------------
@warning_ignore("integer_division", "unused_parameter")
# BST: bullet look
func op_bst(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_TYPE, arg(enemy, mask, 0))
	set_cfg(BulletManager.CFG_COLOR, arg(enemy, mask, 1))
	set_cfg(BulletManager.CFG_ROT_MODE, arg(enemy, mask, 2))
	set_cfg(BulletManager.CFG_ROT_VALUE, arg(enemy, mask, 3))
	# A new look takes its type's own hitbox: a BHB applies to the look
	# it follows, it doesn't leak onto later types
	set_cfg(BulletManager.CFG_RADIUS, 0)
	return true

@warning_ignore("integer_division", "unused_parameter")
# BHB: hitbox radius
func op_bhb(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_RADIUS, arg(enemy, mask, 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BOF: spawn distance
func op_bof(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_OFFSET, arg(enemy, mask, 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BDL: delay before moving
func op_bdl(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_DELAY, arg(enemy, mask, 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BAC: acceleration
func op_bac(enemy: int, opcode: int, mask: int) -> bool:
	var value := arg(enemy, mask, 0)
	var frames := arg(enemy, mask, 1)
	set_cfg(BulletManager.CFG_ACCEL, value)
	set_cfg(BulletManager.CFG_ACCEL_FRAMES, frames if frames > 0 else (-1 if value != 0 else 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BCV: curve
func op_bcv(enemy: int, opcode: int, mask: int) -> bool:
	var value := arg(enemy, mask, 0)
	var frames := arg(enemy, mask, 1)
	set_cfg(BulletManager.CFG_TURN, value)
	set_cfg(BulletManager.CFG_TURN_FRAMES, frames if frames > 0 else (-1 if value != 0 else 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BGR: gravity
func op_bgr(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_GRAVITY, arg(enemy, mask, 0))
	set_cfg(BulletManager.CFG_GRAVITY_ANGLE, arg(enemy, mask, 1))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BWL: bounce or wrap on walls
func op_bwl(enemy: int, opcode: int, mask: int) -> bool:
	var mode := arg(enemy, mask, 0)
	var wall_set := arg(enemy, mask, 1)
	var count := arg(enemy, mask, 2)
	set_cfg(BulletManager.CFG_WALL_MODE, mode if count > 0 else BulletManager.WallMode.NONE)
	set_cfg(BulletManager.CFG_WALLS, wall_set)
	set_cfg(BulletManager.CFG_WALL_COUNT, maxi(count, 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BRC: reaction to lasers or bullets
func op_brc(enemy: int, opcode: int, mask: int) -> bool:
	var target := clampi(arg(enemy, mask, 0), 0, ECLNames.Targets.size() - 1)
	var g := clampi(arg(enemy, mask, 1), -1, BulletManager.MAX_GROUPS - 1)
	var reaction := clampi(arg(enemy, mask, 2), 0, ECLNames.Reactions.size() - 1)
	var value := arg(enemy, mask, 3)
	set_cfg(BulletManager.CFG_REACT_TARGET, target)
	set_cfg(BulletManager.CFG_REACT_GROUP, g)
	set_cfg(BulletManager.CFG_REACT_KIND, reaction + 1)
	set_cfg(BulletManager.CFG_REACT_VALUE, value)
	return true

@warning_ignore("integer_division", "unused_parameter")
# BSP: spawn effect
func op_bsp(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_SPAWN, clampi(arg(enemy, mask, 0), 0, Ghosts.GHOST - 1))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BGH: a ghost, or the spawn effect
func op_bgh(enemy: int, opcode: int, mask: int) -> bool:
	var on := arg(enemy, mask, 0)
	var frames := arg(enemy, mask, 1)
	set_cfg(BulletManager.CFG_SPAWN, Ghosts.GHOST if on != 0 else clampi(frames, 0, Ghosts.GHOST - 1))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BRN: random angle and speed
func op_brn(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_RANDOM_ANGLE, maxi(arg(enemy, mask, 0), 0))
	set_cfg(BulletManager.CFG_RANDOM_SPEED, maxi(arg(enemy, mask, 1), 0))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BSQ: adds a step
func op_bsq(enemy: int, opcode: int, mask: int) -> bool:
	var kind := arg(enemy, mask, 0)
	var frames := arg(enemy, mask, 1)
	var value_a := arg(enemy, mask, 2)
	var value_b := arg(enemy, mask, 3)
	if kind == ECLNames.Steps.FOLLOW:
		ScriptReport.error("the step FOLLOW is written BFL or BFZ")
		return true
	add_step(kind, maxi(frames, 0), value_a, value_b)
	return true

@warning_ignore("unused_parameter")
# BFL: bullets follow a curve that a label computes
func op_bfl(enemy: int, opcode: int, mask: int) -> bool:
	var frames := arg(enemy, mask, 0)
	var shape := PackedInt32Array()
	shape.resize(CURVE_SIZE)
	shape[Shape.SCRIPT] = scripts[enemy]
	shape[Shape.ADDRESS] = next_value(enemy)
	for k in range(Shape.START, CURVE_SIZE):
		shape[k] = arg(enemy, mask, k)
	add_path_step(measure_shape(enemy, shape), frames)
	return true

@warning_ignore("unused_parameter")
# BFZ: bullets follow a Bezier curve
func op_bfz(enemy: int, opcode: int, mask: int) -> bool:
	var frames := arg(enemy, mask, 0)
	var points := PackedInt32Array()
	for k in 8:
		points.append(arg(enemy, mask, k + 1))
	add_path_step(sample_bezier(points), frames)
	return true

@warning_ignore("integer_division", "unused_parameter")
# BRS: resets behaviors and steps
func op_brs(enemy: int, opcode: int, mask: int) -> bool:
	reset_behavior()
	return true

@warning_ignore("integer_division", "unused_parameter")
# BGP: group
func op_bgp(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_GROUP, clampi(arg(enemy, mask, 0), 0, BulletManager.MAX_GROUPS - 1))
	return true

@warning_ignore("integer_division", "unused_parameter")
# BEV: event label
func op_bev(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_EVENT, next_value(enemy) + 1)
	return true

@warning_ignore("integer_division", "unused_parameter")
# BWE: bounce event label
func op_bwe(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_BOUNCE_EVENT, next_value(enemy) + 1)
	return true

@warning_ignore("integer_division", "unused_parameter")
# BNP: bursts near the player
func op_bnp(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_NEAR, maxi(arg(enemy, mask, 0), 0))
	return true

@warning_ignore("unused_parameter")
# BVL: the values the bullet carries
func op_bvl(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_VALUES, 1)
	for k in BulletManager.VALUE_COUNT:
		set_cfg(BulletManager.CFG_VALUES + 1 + k, arg(enemy, mask, k))
	return true

@warning_ignore("unused_parameter")
# BTR: trail
func op_btr(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_TRAIL, next_value(enemy) + 1)
	set_cfg(BulletManager.CFG_TRAIL_EVERY, maxi(arg(enemy, mask, 1), 1))
	set_cfg(BulletManager.CFG_TRAIL_ANGLE, arg(enemy, mask, 2))
	set_cfg(BulletManager.CFG_TRAIL_SPEED, arg(enemy, mask, 3))
	set_cfg(BulletManager.CFG_TRAIL_VARIES, int(arg(enemy, mask, 4) != 0))
	return true

@warning_ignore("unused_parameter")
# BHP: the shots can hit the bullet
func op_bhp(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_HP, maxi(arg(enemy, mask, 0), 0))
	return true

@warning_ignore("unused_parameter")
# BDE: shot down event label
func op_bde(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_DEATH_EVENT, next_value(enemy) + 1)
	return true

@warning_ignore("unused_parameter")
# BVS: changes a value of the bullet whose event this is
func op_bvs(enemy: int, opcode: int, mask: int) -> bool:
	var number := clampi(arg(enemy, mask, 0), 0, BulletManager.VALUE_COUNT - 1)
	var value := arg(enemy, mask, 1)
	var bullet := source_bullet(cur)
	if bullet != -1:
		bullet_manager.values[bullet * BulletManager.VALUE_COUNT + number] = value
	return true

@warning_ignore("integer_division", "unused_parameter")
# BOR: orbit
func op_bor(enemy: int, opcode: int, mask: int) -> bool:
	var spin := arg(enemy, mask, 0)
	var follow := arg(enemy, mask, 1)
	# 0: the firing point, 1: this enemy, 2: the bullet that started this event
	var mode := BulletManager.OrbitMode.FIXED
	if follow == 1:
		mode = BulletManager.OrbitMode.FOLLOW
	elif follow == 2:
		mode = BulletManager.OrbitMode.FOLLOW_BULLET
	set_cfg(BulletManager.CFG_ORBIT_MODE, mode)
	set_cfg(BulletManager.CFG_ORBIT_SPIN, spin)
	return true

@warning_ignore("integer_division", "unused_parameter")
# BSZ / BAL: size or opacity
func op_bsz_bal(enemy: int, opcode: int, mask: int) -> bool:
	var start := arg(enemy, mask, 0)
	var target := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	if opcode == ECLInstructions.Opcodes.BSZ:
		set_cfg(BulletManager.CFG_SCALE, maxi(start, 0))
		set_cfg(BulletManager.CFG_SCALE_TARGET, maxi(target, 0))
		set_cfg(BulletManager.CFG_SCALE_FRAMES, maxi(frames, 0))
	else:
		set_cfg(BulletManager.CFG_ALPHA, clampi(start, 0, BulletManager.OPAQUE))
		set_cfg(BulletManager.CFG_ALPHA_TARGET, clampi(target, 0, BulletManager.OPAQUE))
		set_cfg(BulletManager.CFG_ALPHA_FRAMES, maxi(frames, 0))
	return true

# ---------------- L: lasers ----------------
@warning_ignore("integer_division", "unused_parameter")
# LFX: beam
func op_lfx(enemy: int, opcode: int, mask: int) -> bool:
	var laser_angle := arg(enemy, mask, 0)
	var laser_length := arg(enemy, mask, 1)
	var laser_width := arg(enemy, mask, 2)
	var warn := arg(enemy, mask, 3)
	var active := arg(enemy, mask, 4)
	var spin := arg(enemy, mask, 5)
	var grow := arg(enemy, mask, 6)
	var fade := arg(enemy, mask, 7)
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	var follows := not t_has_origin[cur] and not t_from[cur]
	last_laser = lasers.laser_number(lasers.spawn_fixed(from, laser_angle, laser_length, laser_width, warn, active, spin,
			bullet_cfg, cur * CFG, enemy, generation[enemy], follows, grow, fade))
	if t_mirror[cur] > 0:
		lasers.spawn_fixed(mirror_point(enemy, from), mirror_angle(laser_angle), laser_length, laser_width, warn, active, -spin,
				mirror_cfg(), 0, enemy, generation[enemy], follows, grow, fade)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LSH: straight laser
func op_lsh(enemy: int, opcode: int, mask: int) -> bool:
	var laser_angle := arg(enemy, mask, 0)
	var laser_speed := arg(enemy, mask, 1)
	var laser_length := arg(enemy, mask, 2)
	var laser_width := arg(enemy, mask, 3)
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	last_laser = lasers.laser_number(lasers.spawn_shot(from, laser_angle, laser_speed, laser_length, laser_width,
			bullet_cfg, cur * CFG, enemy, generation[enemy]))
	if t_mirror[cur] > 0:
		lasers.spawn_shot(mirror_point(enemy, from), mirror_angle(laser_angle), laser_speed, laser_length, laser_width,
				mirror_cfg(), 0, enemy, generation[enemy])
	return true

@warning_ignore("integer_division", "unused_parameter")
# LCV: curvy laser
func op_lcv(enemy: int, opcode: int, mask: int) -> bool:
	var laser_angle := arg(enemy, mask, 0)
	var laser_speed := arg(enemy, mask, 1)
	var points := arg(enemy, mask, 2)
	var laser_turn := arg(enemy, mask, 3)
	var laser_width := arg(enemy, mask, 4)
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	last_laser = lasers.laser_number(lasers.spawn_curve(from, laser_angle, laser_speed, points, laser_turn, laser_width,
			bullet_cfg, cur * CFG, enemy, generation[enemy]))
	if t_mirror[cur] > 0:
		lasers.spawn_curve(mirror_point(enemy, from), mirror_angle(laser_angle), laser_speed, points, -laser_turn, laser_width,
				mirror_cfg(), 0, enemy, generation[enemy])
	return true

# One laser, by its number (nothing happens if it's gone)
@warning_ignore("integer_division", "unused_parameter")
# LSQ: applies a step
func op_lsq(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var step_kind := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	var value_a := arg(enemy, mask, 3)
	var value_b := arg(enemy, mask, 4)
	if laser != -1:
		lasers.apply_step(laser, step_kind, frames, value_a, value_b)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LTU: turns it by an angle
func op_ltu(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var by := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	if laser != -1:
		lasers.turn_laser(laser, by, frames)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LTT: turns it to an angle
func op_ltt(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var to := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	if laser != -1:
		lasers.turn_laser_to(laser, to, frames)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LAM: turns it toward a point
func op_lam(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var x := arg(enemy, mask, 1)
	var y := arg(enemy, mask, 2)
	var frames := arg(enemy, mask, 3)
	if laser != -1:
		lasers.turn_laser_to(laser, Math.iatan2(x - lasers.x_pos[laser], y - lasers.y_pos[laser]), frames)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LMV: moves a beam
func op_lmv(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var x := arg(enemy, mask, 1)
	var y := arg(enemy, mask, 2)
	var frames := arg(enemy, mask, 3)
	if laser != -1:
		lasers.move_laser(laser, x, y, frames)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LSP: changes its spin
func op_lsp(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var spin := arg(enemy, mask, 1)
	if laser != -1:
		lasers.spin[laser] = spin
	return true

@warning_ignore("integer_division", "unused_parameter")
# LFZ: freezes it
func op_lfz(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	var frames := arg(enemy, mask, 1)
	if laser != -1:
		lasers.freeze[laser] = maxi(frames, 0)
	return true

@warning_ignore("integer_division", "unused_parameter")
# LEN: ends it
func op_len(enemy: int, opcode: int, mask: int) -> bool:
	var laser := lasers.find_laser(arg(enemy, mask, 0))
	if laser != -1:
		lasers.end_laser(laser)
	return true

# ---------------- X: fired bullets (groups) ----------------
@warning_ignore("integer_division", "unused_parameter")
# XCL: deletes a group
func op_xcl(enemy: int, opcode: int, mask: int) -> bool:
	var g := arg(enemy, mask, 0)
	bullet_manager.group_cancel(g, maxi(arg(enemy, mask, 1), 0))
	lasers.group_clear(g)
	return true

@warning_ignore("integer_division", "unused_parameter")
# XFZ: freezes a group
func op_xfz(enemy: int, opcode: int, mask: int) -> bool:
	var g := arg(enemy, mask, 0)
	var frames := arg(enemy, mask, 1)
	bullet_manager.group_freeze(g, frames)
	lasers.group_freeze(g, frames)
	return true

@warning_ignore("integer_division", "unused_parameter")
# XSQ: applies a step to a group
func op_xsq(enemy: int, opcode: int, mask: int) -> bool:
	var g := arg(enemy, mask, 0)
	var step_kind := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	var value_a := arg(enemy, mask, 3)
	var value_b := arg(enemy, mask, 4)
	bullet_manager.group_step(g, step_kind, frames, value_a, value_b)
	lasers.group_step(g, step_kind, frames, value_a, value_b)
	return true

# ---------------- S: shots ----------------
@warning_ignore("unused_parameter")
# SFR: fires from another spot
func op_sfr(enemy: int, opcode: int, mask: int) -> bool:
	var on := arg(enemy, mask, 0)
	var x := arg(enemy, mask, 1)
	var y := arg(enemy, mask, 2)
	t_from[cur] = int(on != 0)
	t_from_x[cur] = x
	t_from_y[cur] = y
	return true

@warning_ignore("unused_parameter")
# MIR: mirrored shots, on or off (counted: a block inside another)
func op_mir(enemy: int, opcode: int, mask: int) -> bool:
	t_mirror[cur] = clampi(t_mirror[cur] + (1 if arg(enemy, mask, 0) != 0 else -1), 0, 255)
	return true

@warning_ignore("unused_parameter")
# STP: stops time, or lets it go on
func op_stp(enemy: int, opcode: int, mask: int) -> bool:
	var on := arg(enemy, mask, 0)
	var player_too := arg(enemy, mask, 1)
	if on != 0:
		if not is_time_stopped():
			play_sound(TIME_STOP_SOUND)
		stop_time(enemy, player_too != 0)
	elif time_enemy == enemy:
		resume_time()
	return true

@warning_ignore("unused_parameter")
# SLO: slow motion
func op_slo(enemy: int, opcode: int, mask: int) -> bool:
	var to := arg(enemy, mask, 0)
	var frames := arg(enemy, mask, 1)
	var player_too := arg(enemy, mask, 2)
	if game_speed == null:   # enemies without a game (tests)
		return true
	if to == 0:
		if game_speed.owner == enemy and game_speed.owner_gen == generation[enemy]:
			game_speed.reset()
		return true
	if to < GameSpeed.SLOWEST or to > GameSpeed.NORMAL:
		ScriptReport.error("SLO: the speed of the game goes from %d to %d, not %d" % [GameSpeed.SLOWEST, GameSpeed.NORMAL, to], "the speed of the game goes from 0.1x to 1x, not %s" % EclActions.print_value(to, "Scale"))
	game_speed.change(to, frames, player_too == 0, enemy, generation[enemy], player.input)
	return true

@warning_ignore("integer_division", "unused_parameter")
# SPA: one bullet
func op_spa(enemy: int, opcode: int, mask: int) -> bool:
	var bullet_x := arg(enemy, mask, 0)
	var bullet_y := arg(enemy, mask, 1)
	var bullet_speed := arg(enemy, mask, 2)
	var bullet_angle := arg(enemy, mask, 3)
	fire(enemy, Vector2i(bullet_x, bullet_y), bullet_angle, bullet_speed)
	return true

@warning_ignore("integer_division", "unused_parameter")
# SPR: ring
func op_spr(enemy: int, opcode: int, mask: int) -> bool:
	var amount := arg(enemy, mask, 0)
	var offset := arg(enemy, mask, 1)
	var bullet_speed := arg(enemy, mask, 2)
	fire_ring(enemy, amount, offset, bullet_speed)
	return true

@warning_ignore("integer_division", "unused_parameter")
# SPF: fan
func op_spf(enemy: int, opcode: int, mask: int) -> bool:
	var amount := arg(enemy, mask, 0)
	var center := arg(enemy, mask, 1)
	var spread := arg(enemy, mask, 2)
	var bullet_speed := arg(enemy, mask, 3)
	fire_fan(enemy, amount, center, spread, bullet_speed)
	return true

@warning_ignore("integer_division", "unused_parameter")
# SPL: layered rings
func op_spl(enemy: int, opcode: int, mask: int) -> bool:
	var amount := arg(enemy, mask, 0)
	var layers := arg(enemy, mask, 1)
	var offset := arg(enemy, mask, 2)
	var speed_min := arg(enemy, mask, 3)
	var speed_max := arg(enemy, mask, 4)
	if layers == 1:
		fire_ring(enemy, amount, offset, speed_min)
	elif layers > 1:
		for l in volley_size(layers):
			if l * amount >= GameBoard.MAX_BULLETS:
				break
			fire_ring(enemy, amount, offset, speed_min + (speed_max - speed_min) * l / (layers - 1))
	return true

@warning_ignore("unused_parameter")
# SPG: polygon
func op_spg(enemy: int, opcode: int, mask: int) -> bool:
	fire_outline(enemy, arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3), BulletManager.NORMAL_SCALE, 1)
	return true

@warning_ignore("unused_parameter")
# SPS: star
func op_sps(enemy: int, opcode: int, mask: int) -> bool:
	fire_outline(enemy, arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3), arg(enemy, mask, 4), 2)
	return true

@warning_ignore("unused_parameter")
# SPW: wall
func op_spw(enemy: int, opcode: int, mask: int) -> bool:
	fire_wall(enemy, arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3), arg(enemy, mask, 4),
			Vector2i(arg(enemy, mask, 5), arg(enemy, mask, 6)))
	return true

@warning_ignore("unused_parameter")
# BEZ: the thread's curve for SPC
func op_bez(enemy: int, opcode: int, mask: int) -> bool:
	for k in CURVE_SIZE:
		t_curve[cur * CURVE_SIZE + k] = arg(enemy, mask, k)
	t_is_shape[cur] = 0
	return true

@warning_ignore("unused_parameter")
# CRV: the thread's curve for SPC and MCR, its points computed by a label
func op_crv(enemy: int, opcode: int, mask: int) -> bool:
	var c := cur * CURVE_SIZE
	t_curve[c + Shape.SCRIPT] = scripts[enemy]
	t_curve[c + Shape.ADDRESS] = next_value(enemy)
	for k in range(Shape.START, CURVE_SIZE):
		t_curve[c + k] = arg(enemy, mask, k - Shape.ADDRESS)
	t_is_shape[cur] = 1
	return true

@warning_ignore("unused_parameter")
# SPC: bullets along the curve, all at once or one every INTERVAL frames (the
# thread waits: the instruction runs again for each bullet, reading its
# arguments again)
func op_spc(enemy: int, opcode: int, mask: int) -> bool:
	var start := t_pointer[cur]
	var amount := arg(enemy, mask, 0)
	var bullet_speed := arg(enemy, mask, 1)
	var direction := arg(enemy, mask, 2)
	var turn := arg(enemy, mask, 3)
	var interval := arg(enemy, mask, 4)
	if amount <= 0:
		t_curve_next[cur] = 0
		return true
	var curve := sample_curve(enemy) if t_is_shape[cur] == 0 else sample_shape(enemy)
	if interval <= 0:
		for n in volley_size(amount):
			fire_on_curve(enemy, curve, n, amount, bullet_speed, direction, turn)
		return true
	var n := t_curve_next[cur]
	if n < amount:
		fire_on_curve(enemy, curve, n, amount, bullet_speed, direction, turn)
	if n + 1 >= amount:
		t_curve_next[cur] = 0
		return true
	t_curve_next[cur] = n + 1
	t_pointer[cur] = start          # run this instruction again for the next bullet
	t_counter[cur] = interval - 1
	return false

# ---------------- E: enemies ----------------
@warning_ignore("integer_division", "unused_parameter")
# ENM: spawns a slave
func op_enm(enemy: int, opcode: int, mask: int) -> bool:
	var child_x := arg(enemy, mask, 0)
	var child_y := arg(enemy, mask, 1)
	var child_hp := arg(enemy, mask, 2)
	var address := next_value(enemy)
	var params: Array[int] = []
	for p in CHILD_PARAMS:
		params.append(arg(enemy, mask, 4 + p))
	var child := spawn(Vector2i(child_x, child_y), child_hp, 0, CHILD_RADIUS, 0)
	last_spawned = enemy_number(child)
	if child == -1:
		report_no_room()
	else:
		set_ecl_script(child, scripts[enemy], address, cur)
		parent[child] = enemy
		card_slot[child] = card_slot[enemy]
		parent_gen[child] = generation[enemy]
		for p in CHILD_PARAMS:
			variables[child * SHARED_VARS + p] = params[p]
		var saved := cur
		run_setup(child)
		cur = saved
	return true

@warning_ignore("integer_division", "unused_parameter")
# EDL: deletes this enemy
func op_edl(enemy: int, opcode: int, mask: int) -> bool:
	delete_enemy(target(enemy))
	return is_used[enemy] == 1   # ordering another one: go on

@warning_ignore("integer_division", "unused_parameter")
# ESP / EBS: spawns an enemy running another script
func op_esp_ebs(enemy: int, opcode: int, mask: int) -> bool:
	var packed := next_value(enemy)
	var spawn_x := arg(enemy, mask, 1)
	var spawn_y := arg(enemy, mask, 2)
	var spawn_hp := arg(enemy, mask, 3)
	var params: Array[int] = []
	for p in CHILD_PARAMS:
		params.append(arg(enemy, mask, 4 + p))
	var saved := cur   # the new enemy's script must not disturb this thread
	var child := spawn_scripted(packed, Vector2i(spawn_x, spawn_y), spawn_hp, params, opcode == ECLInstructions.Opcodes.EBS)
	if child != -1:
		card_slot[child] = card_slot[enemy]
		run_setup(child)
	last_spawned = enemy_number(child)
	cur = saved
	return true

# Runs the first instructions of a new enemy's script that only describe it
# (its variables, look, drops...) right away: the one who spawned it can read
# and change them. (Moves `cur`: the caller puts it back)
func run_setup(enemy: int) -> void:
	cur = enemy * MAX_THREADS
	var before := cur_code
	var vm_before := ScriptReport.vm
	ScriptReport.vm = self
	cur_code = ECLScripts.scripts[scripts[enemy]]
	while t_pointer[cur] < cur_code.size():
		var word := cur_code[t_pointer[cur]]
		if not word & 0xFF in SETUP:
			break
		run_action(enemy, word & 0xFF, word >> 8)
		t_pointer[cur] += 1
	cur_code = before
	ScriptReport.vm = vm_before

@warning_ignore("integer_division", "unused_parameter")
# ELK: sprite and hitbox
func op_elk(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	sprite[who] = arg(enemy, mask, 0)
	var new_radius := arg(enemy, mask, 1)
	if new_radius >= 0:
		radius[who] = new_radius
	return true

@warning_ignore("integer_division", "unused_parameter")
# EDT: death code
func op_edt(enemy: int, opcode: int, mask: int) -> bool:
	death_label[enemy] = next_value(enemy)
	return true

@warning_ignore("integer_division", "unused_parameter")
# EHP: sets HP and starts a new bar
func op_ehp(enemy: int, opcode: int, mask: int) -> bool:
	# HP > 0: back to life (next boss phase), mortal from now on.
	# HP 0 on a mortal enemy: it dies at the end of the frame (EDT runs).
	var new_hp := arg(enemy, mask, 0)
	var stops := arg(enemy, mask, 1) != 0
	var who := bar_owner(target(enemy))
	hp[who] = new_hp
	clear_thresholds(who)   # a new bar: set its thresholds (ETH) after
	bar_cards[who] = 0
	if new_hp > 0:
		hp_max[who] = new_hp
		mortal[who] = 1
		dying[who] = 0
	elif stops and ordered == -1 and mortal[enemy] and dying[enemy] == 0:
		t_active[cur] = 0   # die(): nothing after it runs
		return false
	return true

@warning_ignore("integer_division", "unused_parameter")
# EHS: sets HP only
func op_ehs(enemy: int, opcode: int, mask: int) -> bool:
	# HP only: the bar keeps its full length (a non-spell timing out drops
	# to its threshold; 0 kills)
	hp[bar_owner(target(enemy))] = arg(enemy, mask, 0)
	return true

@warning_ignore("integer_division", "unused_parameter")
# ETH: HP threshold
func op_eth(enemy: int, opcode: int, mask: int) -> bool:
	var at_hp := arg(enemy, mask, 0)
	var label := next_value(enemy)
	add_threshold(enemy, at_hp, label, clampi(arg(enemy, mask, 2), 0, Threshold.PHASE) as Threshold)
	return true

@warning_ignore("unused_parameter")
# EPS: the phase it fell to (ETH ... 2) starts
func op_eps(enemy: int, opcode: int, mask: int) -> bool:
	start_phase(enemy)
	return true

@warning_ignore("integer_division", "unused_parameter")
# EIT: item drops
func op_eit(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	drop_power[who] = maxi(arg(enemy, mask, 0), 0)
	drop_points[who] = maxi(arg(enemy, mask, 1), 0)
	drop_pieces[who] = maxi(arg(enemy, mask, 2), 0)
	return true

# ---------------- E: orders to another enemy ----------------
# Who the running instruction acts on: this enemy, or the one EOR names
func target(enemy: int) -> int:
	return enemy if ordered == -1 else ordered

@warning_ignore("unused_parameter")
# EOR: the next instruction acts on another enemy (skipped if it's gone)
func op_eor(enemy: int, opcode: int, mask: int) -> bool:
	var number := arg(enemy, mask, 0)
	var other := PLAYER_SLOT if number == PLAYER_NUMBER else find_enemy(number)
	t_pointer[cur] += 1
	var word := cur_code[t_pointer[cur]]
	var next := word & 0xFF
	if not next in ORDERS:
		ScriptReport.error("EOR only works with %s" % " ".join(ORDERS.map(func(o): return OPCODE_NAMES[o])))
		t_active[cur] = 0
		return false
	if other == PLAYER_SLOT:
		if not next in PLAYER_ORDERS:
			ScriptReport.error("the player only takes %s" % " ".join(PLAYER_ORDERS.map(func(o): return OPCODE_NAMES[o])))
			t_active[cur] = 0
			return false
		lead_player(enemy)
	if other == -1 or (other != PLAYER_SLOT and dying[other] != 0):
		t_pointer[cur] += ECLInstructions.ARG_COUNT[OPCODE_NAMES[next]][1]   # over its arguments
		return true
	ordered = other
	var goes_on := run_action(enemy, next, word >> 8)
	ordered = -1
	if other == PLAYER_SLOT:
		player.is_led = move_mode[PLAYER_SLOT] != Move.VELOCITY
	return goes_on

@warning_ignore("unused_parameter")
# ETG: starts a thread of another enemy
func op_etg(enemy: int, opcode: int, mask: int) -> bool:
	var other := find_enemy(arg(enemy, mask, 0))
	var address := next_value(enemy)
	var params: Array[int] = []
	for p in THREAD_PARAMS:
		params.append(arg(enemy, mask, 2 + p))
	if other == -1 or dying[other] != 0:
		return true
	if scripts[other] != scripts[enemy]:
		ScriptReport.error("ETG: the enemy runs another file")
		return true
	var thread := start_thread(other, address)
	if thread != -1:
		for p in THREAD_PARAMS:
			t_vars[thread * LOCAL_VARS + p] = params[p]
	return true

# ---------------- V: variables ----------------
@warning_ignore("integer_division", "unused_parameter")
# SET: sets a variable
func op_set(enemy: int, opcode: int, mask: int) -> bool:
	var slot := next_value(enemy)
	set_var(target(enemy), slot, arg(enemy, mask, 1))
	return true

# ---------------- Spell cards ----------------
@warning_ignore("integer_division", "unused_parameter")
# CRD: declares a spell card
func op_crd(enemy: int, opcode: int, mask: int) -> bool:
	var frames := arg(enemy, mask, 0)
	var name_index := next_value(enemy)
	var card := card_slot[enemy]
	spell_active[card] = 1
	spell_type[card] = ECLNames.CardTypes.REGULAR   # CTY, right after, changes it
	spell_serial[card] += 1
	bar_cards[enemy] += 1
	spell_name[card] = ECLScripts.strings[name_index]
	spell_frames[card] = maxi(frames, 0)
	spell_timer[card] = spell_frames[card]
	spell_delay[card] = 0
	spell_timed_out[card] = 0
	spell_goal[card] = ""
	goal_reached[card] = 0
	is_bonus_lost[card] = 0
	is_card_cut[card] = 0
	clear_alarms(card)
	return true

@warning_ignore("integer_division", "unused_parameter")
# CTY: timeout card or Last Word
func op_cty(enemy: int, opcode: int, mask: int) -> bool:
	var type := arg(enemy, mask, 0)
	var card := card_slot[enemy]
	if not spell_active[card]:
		ScriptReport.error("CTY goes right after a spell card (CRD)")
		return true
	if type == ECLNames.CardTypes.TIMEOUT and spell_frames[card] <= 0:
		ScriptReport.error("a timeout card needs a time")
		return true
	if type == ECLNames.CardTypes.LAST_WORD and spell_frames[card] > 0:
		ScriptReport.error("a Last Word has no timer: its time is ignored")
		spell_frames[card] = 0
		spell_timer[card] = 0
	spell_type[card] = clampi(type, 0, ECLNames.CardTypes.size() - 1)
	return true

@warning_ignore("integer_division", "unused_parameter")
# CEN: ends the spell card
func op_cen(enemy: int, opcode: int, mask: int) -> bool:
	end_spell(card_slot[enemy])
	return true

@warning_ignore("integer_division", "unused_parameter")
# ENA: boss name
func op_ena(enemy: int, opcode: int, mask: int) -> bool:
	boss_name[card_slot[enemy]] = ECLScripts.strings[next_value(enemy)]
	return true

@warning_ignore("integer_division", "unused_parameter")
# ECR: HP bars left
func op_ecr(enemy: int, opcode: int, mask: int) -> bool:
	boss_bars[card_slot[enemy]] = maxi(arg(enemy, mask, 0), 0)
	return true

@warning_ignore("integer_division", "unused_parameter")
# ETB: begins a team of bosses. Its leader isn't on the field
func op_etb(enemy: int, opcode: int, mask: int) -> bool:
	var rule := clampi(arg(enemy, mask, 0), 0, ECLNames.TeamRules.size() - 1)
	if team_size > 0 or count_team() > 0:
		ScriptReport.error("ETB: there's already a team, only one can fight at a time", "there's already a BossTeam: only one can fight at a time")
		delete_enemy(enemy)
		return false
	team_rule = rule
	team_leader = enemy_number(enemy)
	is_team_started = false
	is_round_on = false
	team_round = 0
	is_boss[enemy] = 0
	mortal[enemy] = 0
	radius[enemy] = 0
	sprite[enemy] = -1
	role[enemy] = Role.OBJECT
	health_bar[enemy] = ECLNames.HealthBars.BAR_HIDDEN
	x_pos[enemy] = GameBoard.FIELD_WIDTH / 2   # inside: it would leave otherwise
	y_pos[enemy] = GameBoard.FIELD_HEIGHT / 2
	return true

@warning_ignore("unused_parameter")
# ETJ: a boss joins the team, with the next card
func op_etj(enemy: int, opcode: int, mask: int) -> bool:
	var boss := find_enemy(arg(enemy, mask, 0))
	if boss == -1:
		return true
	if team_size >= MAX_CARDS:
		ScriptReport.error("ETJ: a team has %d bosses at most" % MAX_CARDS)
		return true
	card_slot[boss] = team_size
	in_team[boss] = 1
	is_waiting[boss] = 1
	boss_name[team_size] = ""
	boss_bars[team_size] = 0
	team_state[team_size] = TeamState.DOWN
	team_size += 1
	return true

@warning_ignore("unused_parameter")
# ETS: the team's leader is ready
func op_ets(enemy: int, opcode: int, mask: int) -> bool:
	is_team_started = true
	return true

@warning_ignore("unused_parameter")
# ETD: a boss's attack is over
func op_etd(enemy: int, opcode: int, mask: int) -> bool:
	var was_last := arg(enemy, mask, 0) != 0
	if in_team[enemy]:
		put_down(enemy, was_last)
	return true

@warning_ignore("unused_parameter")
# ETW: a boss is ready for its next attack
func op_etw(enemy: int, opcode: int, mask: int) -> bool:
	if in_team[enemy] and team_state[card_slot[enemy]] == TeamState.DOWN:
		team_state[card_slot[enemy]] = TeamState.READY
	return true

@warning_ignore("unused_parameter")
# ETA: the team's bosses share an attack
func op_eta(enemy: int, opcode: int, mask: int) -> bool:
	share_attack(enemy, next_value(enemy))
	return true

@warning_ignore("integer_division", "unused_parameter")
# TMR: timer without a spell card, or that waits first
func op_tmr(enemy: int, opcode: int, mask: int) -> bool:
	# A non-spell's timer: counts down and times out like CRD's, no card
	var card := card_slot[enemy]
	spell_frames[card] = maxi(arg(enemy, mask, 0), 0)
	spell_timer[card] = spell_frames[card]
	spell_delay[card] = maxi(arg(enemy, mask, 1), 0)
	spell_timed_out[card] = 0
	clear_alarms(card)
	return true

@warning_ignore("unused_parameter")
# ETT: code to run when the timer falls to a time
func op_ett(enemy: int, opcode: int, mask: int) -> bool:
	var time := arg(enemy, mask, 0)
	add_alarm(enemy, time, next_value(enemy))
	return true

@warning_ignore("unused_parameter")
# EPL: code to run when something happens to the player
func op_epl(enemy: int, opcode: int, mask: int) -> bool:
	var what := clampi(arg(enemy, mask, 0), 0, PLAYER_EVENTS - 1)
	player_label[enemy * PLAYER_EVENTS + what] = next_value(enemy)
	player_task[enemy * PLAYER_EVENTS + what] = 0
	return true

@warning_ignore("integer_division", "unused_parameter")
# SCR: screen effect
func op_scr(enemy: int, opcode: int, mask: int) -> bool:
	var effect := arg(enemy, mask, 0)
	var value := arg(enemy, mask, 1)
	var frames := arg(enemy, mask, 2)
	set_screen(effect, value, frames)
	return true

# ---------------- The player ----------------
@warning_ignore("unused_parameter")
# PPU: pushes the player
func op_ppu(enemy: int, opcode: int, mask: int) -> bool:
	player.push_angle = arg(enemy, mask, 0) & GameBoard.ANGLE_MASK
	player.push_speed = arg(enemy, mask, 1)
	player.start_effect(PlayerState.Effect.PUSH, arg(enemy, mask, 2), enemy, generation[enemy])
	return true

@warning_ignore("unused_parameter")
# PPL: pulls the player toward a point
func op_ppl(enemy: int, opcode: int, mask: int) -> bool:
	player.pull_x = arg(enemy, mask, 0)
	player.pull_y = arg(enemy, mask, 1)
	player.pull_speed = arg(enemy, mask, 2)
	player.start_effect(PlayerState.Effect.PULL, arg(enemy, mask, 3), enemy, generation[enemy])
	return true

@warning_ignore("unused_parameter")
# PSP: the player's speed
func op_psp(enemy: int, opcode: int, mask: int) -> bool:
	player.speed_share = maxi(arg(enemy, mask, 0), 0)
	player.start_effect(PlayerState.Effect.SPEED, arg(enemy, mask, 1), enemy, generation[enemy])
	return true

@warning_ignore("unused_parameter")
# PAR: where the player can go
func op_par(enemy: int, opcode: int, mask: int) -> bool:
	var x1 := arg(enemy, mask, 0)
	var y1 := arg(enemy, mask, 1)
	var x2 := arg(enemy, mask, 2)
	var y2 := arg(enemy, mask, 3)
	player.set_area(x1, y1, x2, y2, arg(enemy, mask, 4))
	player.start_effect(PlayerState.Effect.AREA, 0, enemy, generation[enemy])
	return true

@warning_ignore("unused_parameter")
# PCL: stops every effect on the player
func op_pcl(enemy: int, opcode: int, mask: int) -> bool:
	stop_all_player_effects()
	return true

# ---------------- Dialogue ----------------
# The speaker a script means by WHO (see DialogueState): the player, an
# enemy's number, or NOBODY if it isn't there
func find_speaker(enemy: int, who: int) -> int:
	match who:
		DialogueState.PLAYER:
			return who
		DialogueState.SELF:
			return enemy_number(enemy) if is_stage[enemy] == 0 else DialogueState.NOBODY
		DialogueState.BOSS:
			return enemy_number(find_boss(enemy))
		DialogueState.PARENT:
			var above := parent[enemy]
			return enemy_number(above) if above != -1 and is_used[above] == 1 and generation[above] == parent_gen[enemy] else DialogueState.NOBODY
	return who if find_enemy(who) != -1 else DialogueState.NOBODY

@warning_ignore("unused_parameter")
# DLG: starts or ends a dialogue
func op_dlg(enemy: int, opcode: int, mask: int) -> bool:
	var mode := clampi(arg(enemy, mask, 0), 0, DialogueState.Mode.size() - 1)
	if mode == DialogueState.Mode.OFF:
		if dialogue.owner_task == task_number(cur):   # not someone else's
			dialogue.end()
		return true
	dialogue.start(mode, enemy, task_number(cur))
	if mode != DialogueState.Mode.INTERACTIVE:
		return true
	bullet_manager.fades.cancel(bullet_manager, -1, BulletFades.DESPAWN_NORMAL)
	lasers.group_clear(-1)
	return true

@warning_ignore("unused_parameter")
# DSY: says a line
func op_dsy(enemy: int, opcode: int, mask: int) -> bool:
	var who := find_speaker(enemy, arg(enemy, mask, 0))
	var face := arg(enemy, mask, 1)
	var time := arg(enemy, mask, 2)
	var dx := arg(enemy, mask, 3)
	var dy := arg(enemy, mask, 4)
	dialogue.say(who, read_text(enemy), face, time, Vector2i(dx, dy), task_number(cur), player, self)
	return true

@warning_ignore("unused_parameter")
# DPO: shows or hides a portrait
func op_dpo(enemy: int, opcode: int, mask: int) -> bool:
	var who := find_speaker(enemy, arg(enemy, mask, 0))
	var on := arg(enemy, mask, 1) != 0
	var face := arg(enemy, mask, 2)
	if not on:
		dialogue.hide_portrait(who)
	elif who == DialogueState.PLAYER:
		dialogue.show_portrait(who, AssetList.portraits.get(player.character.portrait, -1), face)
	elif who != DialogueState.NOBODY:
		dialogue.show_portrait(who, portrait[find_enemy(who)], face)
	return true

@warning_ignore("unused_parameter")
# EPO: an enemy's portrait
func op_epo(enemy: int, opcode: int, mask: int) -> bool:
	portrait[target(enemy)] = arg(enemy, mask, 0)
	return true

@warning_ignore("unused_parameter")
# EHB: where its health bar is, and its style
func op_ehb(enemy: int, opcode: int, mask: int) -> bool:
	health_bar[enemy] = clampi(arg(enemy, mask, 0), 0, ECLNames.HealthBars.size() - 1)
	bar_style[enemy] = clampi(arg(enemy, mask, 1), 0, ECLNames.BarStyles.size() - 1)
	return true

# ---------------- Sound ----------------
@warning_ignore("integer_division", "unused_parameter")
# SFX: sound, volume, pitch, speed
func op_sfx(enemy: int, opcode: int, mask: int) -> bool:
	play_sound(arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3))
	return true

@warning_ignore("unused_parameter")
# MUS: music
func op_mus(enemy: int, opcode: int, mask: int) -> bool:
	var track := arg(enemy, mask, 0)
	play_music(track, arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# PNL: shows, changes or removes a row of the info panel, by its name
func op_pnl(enemy: int, opcode: int, mask: int) -> bool:
	var is_shown := arg(enemy, mask, 0) != 0
	var value := arg(enemy, mask, 1)
	var out_of := maxi(arg(enemy, mask, 2), 0)
	var label := read_text(enemy)
	var row := panel_labels.find(label)
	if not is_shown:
		if row >= 0:
			panel_labels.remove_at(row)
			panel_values.remove_at(row)
			panel_out_of.remove_at(row)
		return true
	if row < 0:
		if panel_labels.size() >= MAX_PANEL_ROWS:
			return true   # the panel is full: not shown
		panel_labels.append(label)
		panel_values.append(value)
		panel_out_of.append(out_of)
		return true
	panel_values[row] = value
	panel_out_of[row] = out_of
	return true

@warning_ignore("unused_parameter")
# PRT: shows values in the card tester (FOR TESTING). In the text, {0:length}
# is value number 0, shown as a length
func op_prt(enemy: int, opcode: int, mask: int) -> bool:
	var values := []
	for k in PRINT_VALUES:
		values.append(arg(enemy, mask, k))
	var number := next_value(enemy)
	var text := ECLScripts.strings[number]
	for k in PRINT_VALUES:
		var start := text.find("{%d:" % k)
		if start != -1:
			var type := text.substr(start + 3, text.find("}", start) - start - 3)
			text = text.replace("{%d:%s}" % [k, type], print_value(values[k], type))
	prints.append([number, text])
	return true

# The text of an instruction. "{$32}": the one kept in that variable
func read_text(enemy: int) -> String:
	var text := ECLScripts.strings[next_value(enemy)]
	if text.begins_with("{$") and text.ends_with("}"):
		return ECLScripts.texts.get(get_var(enemy, text.substr(2, text.length() - 3).to_int()), "")
	return text

# A value as it's written in an .ir5f script
static func print_value(v: int, type: String) -> String:
	match type:
		"Length": return "%spx" % String.num(v / float(GameBoard.UNIT), 2).trim_suffix(".0")
		"Angle": return "%sdeg" % String.num(v * 360.0 / GameBoard.ANGLE_UNIT, 1).trim_suffix(".0")
		"Frames": return "%df" % v
		"Scale": return "%sx" % String.num(v / 256.0, 2).trim_suffix(".0")
		"Text": return ECLScripts.texts.get(v, "")
	if type.contains("="):   # an enum of the script: Phase=CALM,ANGRY
		var names := type.get_slice("=", 1).split(",")
		return "%s.%s" % [type.get_slice("=", 0).replace("__", "."), names[v]] if v >= 0 and v < names.size() else str(v)
	if StgLibrary.NAMES.has(type):   # Color: RED
		for name in StgCompiler.names_of(type):
			if StgLibrary.NAMES[type][0].get(StgLibrary.NAMES[type][1].get(name, name)) == v:
				return "%s.%s" % [type, name]
	return str(v)

# ---------------- G: stage background ----------------
@warning_ignore("integer_division", "unused_parameter")
# Every G instruction (stage background)
func op_scenery(enemy: int, opcode: int, mask: int) -> bool:
	run_scenery(enemy, opcode, mask)
	return true

static var OPCODE_NAMES: Array = ECLInstructions.Opcodes.keys()

# Runs a G instruction
func run_scenery(enemy: int, opcode: int, mask: int) -> void:
	var a := []
	for k in ECLInstructions.ARG_COUNT[OPCODE_NAMES[opcode]][1]:
		a.append(arg(enemy, mask, k))
	if scenery == null:
		return   # an EnemyManager without a GameState around it: no background to change
	var P := SceneryState.Param
	match opcode:
		ECLInstructions.Opcodes.GSP:
			scenery.set_param(P.SPEED, a[0], a[1], a[2])
		ECLInstructions.Opcodes.GCA:
			scenery.set_param(P.PITCH, a[0], a[3], a[4])
			scenery.set_param(P.YAW, a[1], a[3], a[4])
			scenery.set_param(P.ROLL, a[2], a[3], a[4])
		ECLInstructions.Opcodes.GCP:
			scenery.set_param(P.CAM_X, a[0], a[2], a[3])
			scenery.set_param(P.CAM_Y, a[1], a[2], a[3])
		ECLInstructions.Opcodes.GFV:
			scenery.set_param(P.FOV, clampi(a[0], 1, GameBoard.ANGLE_UNIT / 2 - 1), a[1], a[2])
		ECLInstructions.Opcodes.GSZ:
			scenery.set_param(P.WIDTH, maxi(a[0], 1), a[2], a[3])
			scenery.set_param(P.HEIGHT, maxi(a[1], 1), a[2], a[3])
		ECLInstructions.Opcodes.GBE:
			scenery.set_bend(a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GTX:
			if a[0] < 0 or a[0] >= ECLNames.Sides.size():
				ScriptReport.error("GTX: unknown side %d" % a[0])
				return
			scenery.planes.set_surface("GTX", a[0] + 1, a[1], a[3], a[2])
		ECLInstructions.Opcodes.GPL:
			scenery.planes.add(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8] != 0)
		ECLInstructions.Opcodes.GPS:
			scenery.planes.change(a[0], a[1], [a[4], a[5], a[6]], a[2], a[3])
		ECLInstructions.Opcodes.GPT:
			scenery.planes.set_surface("GPT", a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GPX:
			scenery.planes.remove(a[0], a[1])
		ECLInstructions.Opcodes.GFG:
			scenery.set_param(P.FOG_NEAR, a[0], a[2], a[3])
			scenery.set_param(P.FOG_FAR, maxi(a[1], a[0] + 1), a[2], a[3])
		ECLInstructions.Opcodes.GFC:
			scenery.set_param(P.FOG_R, clampi(a[0], 0, 255), a[3])
			scenery.set_param(P.FOG_G, clampi(a[1], 0, 255), a[3])
			scenery.set_param(P.FOG_B, clampi(a[2], 0, 255), a[3])
		ECLInstructions.Opcodes.GFO:
			scenery.set_param(P.FOG_OPACITY, clampi(a[0], 0, SceneryState.FULL), a[1], a[2])
		ECLInstructions.Opcodes.GFS:
			scenery.set_param(P.FOG_SCREEN, clampi(a[0], 0, SceneryState.FULL), a[1], a[2])
		ECLInstructions.Opcodes.GLT:
			scenery.set_param(P.LIGHT, maxi(a[0], 0), a[1])
		ECLInstructions.Opcodes.GOB:
			scenery.add_object(a[0], a[1], a[2], a[3], a[4], a[5])
		ECLInstructions.Opcodes.GOR:
			scenery.add_row(a[0], a[1], a[2], a[3], a[4], a[5], a[6])
		ECLInstructions.Opcodes.GBX:
			scenery.add_box(a[0], a[1], a[2], Vector3i(a[3], a[4], a[5]), a[6], a[7])
		ECLInstructions.Opcodes.GBR:
			scenery.add_box_row(a[0], a[1], a[2], a[3], Vector3i(a[4], a[5], a[6]), a[7], a[8])
		ECLInstructions.Opcodes.GBS:
			var smallest := Vector3i(maxi(a[0], 0), maxi(a[1], 0), maxi(a[2], 0))
			if smallest != Vector3i.ZERO:
				scenery.objects.vary_boxes(smallest, next_random())
			scenery.objects.set_image_size(a[3])
		ECLInstructions.Opcodes.GSR:
			scenery.add_scatter(a[0], a[1], a[2], a[3], a[4], a[5], Vector2i(a[6], a[7]), a[8], a[9], next_random())
		ECLInstructions.Opcodes.GDS:
			scenery.objects.change(a[0], a[1], [a[4], a[5], a[6]], a[2], a[3])
		ECLInstructions.Opcodes.GDE:
			scenery.stop_objects(a[0])
		ECLInstructions.Opcodes.GDX:
			scenery.objects.remove(a[0], a[1])
		ECLInstructions.Opcodes.GEF:
			scenery.weather.add(a[0], a[1], a[2], a[3], a[4])
		ECLInstructions.Opcodes.GES:
			scenery.weather.change(a[0], a[1], [a[4], a[5], a[6]], a[2], a[3])
		ECLInstructions.Opcodes.GEX:
			scenery.weather.remove(a[0], a[1])
		ECLInstructions.Opcodes.GSK:
			scenery.set_sky(a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GKC:
			scenery.set_sky_color(a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GKF:
			scenery.set_param(P.SKY_FOG, clampi(a[0], 0, GameBoard.QUARTER_TURN), a[1], a[2])
		ECLInstructions.Opcodes.GKS:
			scenery.set_param(P.SKY_SPEED, clampi(a[0], -SceneryState.MAX_SKY_SPEED, SceneryState.MAX_SKY_SPEED), a[1])
		ECLInstructions.Opcodes.GKX:
			scenery.hide_sky(a[0])
		ECLInstructions.Opcodes.GOX:
			scenery.clear_objects(a[0] != 0)
		ECLInstructions.Opcodes.GIM:
			scenery.set_image(a[0], a[1])
		ECLInstructions.Opcodes.GSC:
			scenery.set_spell(a[0], a[1])
		ECLInstructions.Opcodes.GFX:
			scenery.set_effect(a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GVC:
			scenery.set_color(P.FX_VIGNETTE_R, a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GHC:
			scenery.set_color(P.FX_HAZE_R, a[0], a[1], a[2], a[3])
		ECLInstructions.Opcodes.GGA:
			scenery.set_glow_area(a[0], a[1], a[2], a[3], a[4])

# ---------------------------------------------------------------------------
# Areas: attraction, zones, warnings (BulletAreas)
# ---------------------------------------------------------------------------

# Adds an area of this enemy. x: ON_ENEMY stays on it (in an event: where the
# bullet was). values: Param -> value
func add_area(enemy: int, values: Dictionary, x: int, y: int, time: int, line_angle := 0, shown := true) -> void:
	var on_enemy := x == BulletAreas.ON_ENEMY
	var row := PackedInt32Array()
	row.resize(BulletAreas.Param.COUNT)
	for key in values:
		row[key] = values[key]
	row[BulletAreas.Param.X] = origin_x(enemy) if on_enemy else x
	row[BulletAreas.Param.Y] = origin_y(enemy) if on_enemy else y
	areas.add(row, line_angle, time, shown, enemy, generation[enemy], on_enemy and t_has_origin[cur] == 0)

@warning_ignore("unused_parameter")
# XAT: pulls bullets toward a point
func op_xat(enemy: int, opcode: int, mask: int) -> bool:
	var values := { BulletAreas.Param.KIND: BulletAreas.Kind.ATTRACT, BulletAreas.Param.GROUP: arg(enemy, mask, 0), BulletAreas.Param.STRENGTH: arg(enemy, mask, 1), BulletAreas.Param.RADIUS: arg(enemy, mask, 2) }
	var time := arg(enemy, mask, 3)
	var x := arg(enemy, mask, 4)
	add_area(enemy, values, x, arg(enemy, mask, 5), time)
	return true

@warning_ignore("unused_parameter")
# XZN: a zone that changes the bullets in it
func op_xzn(enemy: int, opcode: int, mask: int) -> bool:
	var values := { BulletAreas.Param.KIND: BulletAreas.Kind.ZONE, BulletAreas.Param.GROUP: arg(enemy, mask, 0), BulletAreas.Param.RADIUS: arg(enemy, mask, 1),
			BulletAreas.Param.WIDTH: arg(enemy, mask, 2), BulletAreas.Param.HEIGHT: arg(enemy, mask, 3) }
	var time := arg(enemy, mask, 4)
	values[BulletAreas.Param.SPEED] = arg(enemy, mask, 5)
	values[BulletAreas.Param.COLOR] = arg(enemy, mask, 6)
	values[BulletAreas.Param.BURST] = arg(enemy, mask, 7)
	var shown := arg(enemy, mask, 8) != 0
	var x := arg(enemy, mask, 9)
	add_area(enemy, values, x, arg(enemy, mask, 10), time, 0, shown)
	return true

@warning_ignore("unused_parameter")
# XAR: removes every area
func op_xar(enemy: int, opcode: int, mask: int) -> bool:
	areas.clear()
	return true

@warning_ignore("unused_parameter")
# WAR: a circle or a box that warns
func op_war(enemy: int, opcode: int, mask: int) -> bool:
	var values := { BulletAreas.Param.KIND: BulletAreas.Kind.WARNING, BulletAreas.Param.RADIUS: arg(enemy, mask, 0), BulletAreas.Param.WIDTH: arg(enemy, mask, 1), BulletAreas.Param.HEIGHT: arg(enemy, mask, 2) }
	var time := arg(enemy, mask, 3)
	var x := arg(enemy, mask, 4)
	add_area(enemy, values, x, arg(enemy, mask, 5), time)
	return true

@warning_ignore("unused_parameter")
# WLN: a line that warns
func op_wln(enemy: int, opcode: int, mask: int) -> bool:
	var line_angle := arg(enemy, mask, 0)
	var values := { BulletAreas.Param.KIND: BulletAreas.Kind.WARNING_LINE, BulletAreas.Param.HEIGHT: arg(enemy, mask, 1), BulletAreas.Param.WIDTH: arg(enemy, mask, 2) }
	var time := arg(enemy, mask, 3)
	var x := arg(enemy, mask, 4)
	add_area(enemy, values, x, arg(enemy, mask, 5), time, line_angle)
	return true

# ---------------------------------------------------------------------------
# Lists (see EnemyState.lists)
# ---------------------------------------------------------------------------

@warning_ignore("unused_parameter")
# ARA: adds a value
func op_ara(enemy: int, opcode: int, mask: int) -> bool:
	var key := find_list(enemy, arg(enemy, mask, 0))
	var value := arg(enemy, mask, 1)
	if not lists.has(key):
		lists[key] = []
	if lists[key].size() >= MAX_LIST:
		ScriptReport.error("a list holds %d values at most" % MAX_LIST, "a list holds %d values at most: this one isn't added" % MAX_LIST)
	else:
		lists[key].append(value)
	return true

@warning_ignore("unused_parameter")
# ARR: removes a value
func op_arr(enemy: int, opcode: int, mask: int) -> bool:
	var list := read_list(enemy, arg(enemy, mask, 0))
	list.erase(arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# ARD: removes value number N
func op_ard(enemy: int, opcode: int, mask: int) -> bool:
	var list := read_list(enemy, arg(enemy, mask, 0))
	var n := arg(enemy, mask, 1)
	if n >= 0 and n < list.size():
		list.remove_at(n)
	return true

@warning_ignore("unused_parameter")
# ARS: changes value number N
func op_ars(enemy: int, opcode: int, mask: int) -> bool:
	var list := read_list(enemy, arg(enemy, mask, 0))
	var n := arg(enemy, mask, 1)
	var value := arg(enemy, mask, 2)
	if not list.is_empty():
		list[posmod(n, list.size())] = value
	return true

@warning_ignore("unused_parameter")
# ARC: empties a list
func op_arc(enemy: int, opcode: int, mask: int) -> bool:
	lists.erase(find_list(enemy, arg(enemy, mask, 0)))
	return true

@warning_ignore("unused_parameter")
# ARP: takes out what's gone
func op_arp(enemy: int, opcode: int, mask: int) -> bool:
	var number := arg(enemy, mask, 0)
	prune_list(enemy, number, arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# EMS: code to run when a message is sent
func op_ems(enemy: int, opcode: int, mask: int) -> bool:
	var message := arg(enemy, mask, 0)
	var label := next_value(enemy)
	for k in range(enemy * MAX_MESSAGES, (enemy + 1) * MAX_MESSAGES):
		if message_label[k] < 0:
			message_wanted[k] = message
			message_label[k] = label
			return true
	ScriptReport.error("EMS: an enemy waits for %d messages at most" % MAX_MESSAGES, "an enemy has %d on_message at most: this one is ignored" % MAX_MESSAGES)
	return true

@warning_ignore("unused_parameter")
# MSG: sends a message
func op_msg(enemy: int, opcode: int, mask: int) -> bool:
	next_messages.append(arg(enemy, mask, 0))
	return true

@warning_ignore("unused_parameter")
# EKI: what kinds of enemy it is
func op_eki(enemy: int, opcode: int, mask: int) -> bool:
	kinds[enemy] = arg(enemy, mask, 0)
	return true

@warning_ignore("unused_parameter")
# ECN: its class in the script
func op_ecn(enemy: int, opcode: int, mask: int) -> bool:
	class_number[enemy] = arg(enemy, mask, 0)
	return true

@warning_ignore("unused_parameter")
# CGO: a card's goal
func op_cgo(enemy: int, opcode: int, mask: int) -> bool:
	spell_goal[card_slot[enemy]] = ECLScripts.strings[next_value(enemy)]
	goal_reached[card_slot[enemy]] = 0
	return true

@warning_ignore("unused_parameter")
# CGD: the card's goal is reached
func op_cgd(enemy: int, opcode: int, mask: int) -> bool:
	goal_reached[card_slot[enemy]] = 1
	return true

@warning_ignore("unused_parameter")
# CFL: the bonus is lost
func op_cfl(enemy: int, opcode: int, mask: int) -> bool:
	is_bonus_lost[card_slot[enemy]] = 1
	return true

@warning_ignore("unused_parameter")
# BPM: the beat of the music
func op_bpm(enemy: int, opcode: int, mask: int) -> bool:
	bpm = clampi(arg(enemy, mask, 0), 1, 999)
	first_beat = arg(enemy, mask, 1)
	return true

@warning_ignore("unused_parameter")
# SEC: a section of the stage
func op_sec(enemy: int, opcode: int, mask: int) -> bool:
	section = ECLScripts.strings[next_value(enemy)]
	if section == skip_to:
		stop_skipping()
	return true

# ---------------------------------------------------------------------------
# Skipping to a section of the stage
# ---------------------------------------------------------------------------

# From now on, the stage only does what doesn't show: see SKIPPED
func start_skipping(to: String) -> void:
	skip_to = to
	build_actions()
	for opcode in SKIPPED:
		actions[opcode] = op_skipped

# The section is there: everything counts again
func stop_skipping() -> void:
	skip_to = ""
	build_actions()

# An instruction that's skipped: nobody came
@warning_ignore("unused_parameter")
func op_skipped(enemy: int, opcode: int, mask: int) -> bool:
	if not ARG_WORDS.has(opcode):
		var name: String = ECLInstructions.Opcodes.find_key(opcode)
		ARG_WORDS[opcode] = 1 if name in ECLParser.REST_IS_TEXT else ECLInstructions.ARG_COUNT[name][1]
	t_pointer[cur] += ARG_WORDS[opcode]   # past its arguments, unread
	last_spawned = 0
	last_laser = 0
	return true

# One frame of the stage alone, in fast forward
func skip_frame() -> void:
	sounds.clear()
	sound_settings.clear()
	music_time += 1
	messages = next_messages
	next_messages = PackedInt32Array()
	step_scripts(stage_enemy)
	age[stage_enemy] += 1

@warning_ignore("unused_parameter")
# ERO: what it is
func op_ero(enemy: int, opcode: int, mask: int) -> bool:
	role[enemy] = clampi(arg(enemy, mask, 0), 0, Role.size() - 1)
	if role[enemy] == Role.ITEM:
		set_velocity(enemy, 0, 0)
		move_mode[enemy] = Move.ITEM
		speed[enemy] = Items.POP_SPEED
	return true

@warning_ignore("unused_parameter")
# ETC: code run when the player touches it
func op_etc(enemy: int, opcode: int, mask: int) -> bool:
	touch_label[enemy] = next_value(enemy)
	return true

@warning_ignore("unused_parameter")
# ESH: code run when it's shot
func op_esh(enemy: int, opcode: int, mask: int) -> bool:
	shot_label[enemy] = next_value(enemy)
	return true

@warning_ignore("unused_parameter")
# EWA: it's a wall
func op_ewa(enemy: int, opcode: int, mask: int) -> bool:
	var who := target(enemy)
	wall_width[who] = maxi(arg(enemy, mask, 0), 0)
	wall_height[who] = maxi(arg(enemy, mask, 1), 0)
	return true

@warning_ignore("unused_parameter")
# EAN: carried by the camera
func op_ean(enemy: int, opcode: int, mask: int) -> bool:
	is_anchored[target(enemy)] = int(arg(enemy, mask, 0) != 0)
	return true

# Something from the map: the start of its script
func prepare(enemy: int) -> void:
	var saved := cur
	run_setup(enemy)
	cur = saved

@warning_ignore("unused_parameter")
# TMP: a map
func op_tmp(enemy: int, opcode: int, mask: int) -> bool:
	var tile_size := arg(enemy, mask, 0)
	var bullets_do := arg(enemy, mask, 1)
	var at_x := arg(enemy, mask, 2)
	var at_y := arg(enemy, mask, 3)
	clear_level(enemy)
	terrain.load_map(next_value(enemy), tile_size, bullets_do, at_x, at_y)
	return is_used[enemy] == 1

@warning_ignore("unused_parameter")
# TLW: a letter of the map is a wall
func op_tlw(enemy: int, opcode: int, mask: int) -> bool:
	var letter := clampi(arg(enemy, mask, 0), 0, TerrainState.MAX_LETTERS - 1)   # on its own line: values are read in order
	terrain.letter_wall[letter] = maxi(arg(enemy, mask, 1), -1)
	return true

@warning_ignore("unused_parameter")
# TLE: a letter of the map is an enemy
func op_tle(enemy: int, opcode: int, mask: int) -> bool:
	var packed := next_value(enemy)
	var letter := clampi(arg(enemy, mask, 1), 0, TerrainState.MAX_LETTERS - 1)
	terrain.letter_script[letter] = packed
	terrain.letter_hp[letter] = arg(enemy, mask, 2)
	return true

@warning_ignore("unused_parameter")
# TEX: forgets the map, and what belongs to it
func op_tex(enemy: int, opcode: int, mask: int) -> bool:
	clear_level(enemy)
	terrain.clear_map()
	return is_used[enemy] == 1

@warning_ignore("unused_parameter")
# TWA: places a wall
func op_twa(enemy: int, opcode: int, mask: int) -> bool:
	terrain.place_wall(arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3), arg(enemy, mask, 4),
			arg(enemy, mask, 5), arg(enemy, mask, 6), arg(enemy, mask, 7) != 0, enemy, generation[enemy])
	return true

@warning_ignore("unused_parameter")
# TWX: removes the walls
func op_twx(enemy: int, opcode: int, mask: int) -> bool:
	terrain.clear_walls()
	return true

@warning_ignore("unused_parameter")
# TCM: moves the camera
func op_tcm(enemy: int, opcode: int, mask: int) -> bool:
	terrain.move_camera(arg(enemy, mask, 0), arg(enemy, mask, 1), arg(enemy, mask, 2), arg(enemy, mask, 3))
	return true

@warning_ignore("unused_parameter")
# TCS: the camera scrolls
func op_tcs(enemy: int, opcode: int, mask: int) -> bool:
	terrain.scroll(arg(enemy, mask, 0), arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# TCF: the camera follows the player
func op_tcf(enemy: int, opcode: int, mask: int) -> bool:
	terrain.follow(arg(enemy, mask, 0), arg(enemy, mask, 1))
	return true

@warning_ignore("unused_parameter")
# PCT: the script moves the player
func op_pct(enemy: int, opcode: int, mask: int) -> bool:
	player.start_effect(PlayerState.Effect.CONTROL, arg(enemy, mask, 0), enemy, generation[enemy])
	return true

@warning_ignore("unused_parameter")
# PMB: moves the player
func op_pmb(enemy: int, opcode: int, mask: int) -> bool:
	player.x_pos += arg(enemy, mask, 0)
	player.y_pos += arg(enemy, mask, 1)
	player.stay_in_area()
	if terrain.has_solid(self):
		terrain.push_player(player, self)
	return true

@warning_ignore("unused_parameter")
# PHI: hits the player
func op_phi(enemy: int, opcode: int, mask: int) -> bool:
	player.is_struck = true
	return true

@warning_ignore("unused_parameter")
# PIN: protects the player
func op_pin(enemy: int, opcode: int, mask: int) -> bool:
	player.invincible = maxi(player.invincible, arg(enemy, mask, 0))
	return true

@warning_ignore("unused_parameter")
# PRL: changes a rule
func op_prl(enemy: int, opcode: int, mask: int) -> bool:
	var what := arg(enemy, mask, 0)
	var value := arg(enemy, mask, 1)
	match what:
		ECLNames.Rules.SET_LIVES:
			player.lives = clampi(value, 0, PlayerState.MAX_LIVES)
		ECLNames.Rules.SET_BOMBS:
			player.bombs = clampi(value, 0, PlayerState.MAX_BOMBS)
		ECLNames.Rules.SET_POWER:
			player.power = clampi(value, 0, PlayerState.MAX_POWER)
		ECLNames.Rules.SET_SCORE:
			player.score = maxi(value, 0)
		_:
			if what >= 0 and what < player.rule.size():
				player.rule[what] = value
	return true

# STT: a line of the stage's title
func op_stt(enemy: int, opcode: int, mask: int) -> bool:
	var line := arg(enemy, mask, 0)
	var text := read_text(enemy)
	if line >= 0 and line < title_lines.size():
		title_lines[line] = text
	return true

# STS: shows the title, from its start
func op_sts(enemy: int, opcode: int, mask: int) -> bool:
	title_time = maxi(arg(enemy, mask, 0), 1)
	title_age = 0
	return true

@warning_ignore("unused_parameter")
# RST: starts the stage again
func op_rst(enemy: int, opcode: int, mask: int) -> bool:
	var wanted := ECLScripts.strings[next_value(enemy)]
	if stage_script == -1:
		ScriptReport.error("RST: there's no stage to start again", "restart_from: there's no stage to start again")
		return true
	next_stage = stage_script
	next_section = wanted if wanted != "" else section
	return true

@warning_ignore("unused_parameter")
# NXT: goes to another stage
func op_nxt(enemy: int, opcode: int, mask: int) -> bool:
	next_stage = next_value(enemy)
	next_section = ""
	return true

@warning_ignore("unused_parameter")
# KEP: keeps a value
func op_kep(enemy: int, opcode: int, mask: int) -> bool:
	var key := arg(enemy, mask, 0)
	kept[key] = arg(enemy, mask, 1)
	return true

@warning_ignore("unused_parameter")
# DCH: adds an answer to a question
func op_dch(enemy: int, opcode: int, mask: int) -> bool:
	dialogue.add_choice(read_text(enemy), task_number(cur))
	return true

@warning_ignore("unused_parameter")
# EDW: code that draws
func op_edw(enemy: int, opcode: int, mask: int) -> bool:
	draw_label[enemy] = next_value(enemy)
	return true

@warning_ignore("unused_parameter")
# SLE: an effect on a layer
func op_sle(enemy: int, opcode: int, mask: int) -> bool:
	var layer := arg(enemy, mask, 0)
	var effect := arg(enemy, mask, 1)
	var value := arg(enemy, mask, 2)
	set_layer_effect(layer, effect, value, arg(enemy, mask, 3))
	return true

@warning_ignore("unused_parameter")
# DRL: draws
func op_drl(enemy: int, opcode: int, mask: int) -> bool:
	var v: Array[int] = []
	for k in 5:
		v.append(arg(enemy, mask, k))
	var color := arg(enemy, mask, 5)
	var opacity := arg(enemy, mask, 6)
	add_drawing(Drawing.LINE, v, color, opacity, arg(enemy, mask, 7) != 0)
	return true

@warning_ignore("unused_parameter")
# DRC: draws
func op_drc(enemy: int, opcode: int, mask: int) -> bool:
	var v: Array[int] = []
	for k in 4:
		v.append(arg(enemy, mask, k))
	var color := arg(enemy, mask, 4)
	var opacity := arg(enemy, mask, 5)
	add_drawing(Drawing.CIRCLE, v, color, opacity, arg(enemy, mask, 6) != 0)
	return true

@warning_ignore("unused_parameter")
# DRB, DTB: draws
func op_drb(enemy: int, opcode: int, mask: int) -> bool:
	var v: Array[int] = []
	for k in 5:
		v.append(arg(enemy, mask, k))
	var color := arg(enemy, mask, 5)
	var opacity := arg(enemy, mask, 6)
	var is_over := arg(enemy, mask, 7) != 0
	var turned := arg(enemy, mask, 8) if opcode == ECLInstructions.Opcodes.DTB else 0
	v.append(roundi(turned * TAU * GameBoard.UNIT / GameBoard.ANGLE_UNIT))   # in radians once divided by UNIT
	add_drawing(Drawing.BOX, v, color, opacity, is_over)
	return true

@warning_ignore("unused_parameter")
# DRS: draws an image
func op_drs(enemy: int, opcode: int, mask: int) -> bool:
	var look := arg(enemy, mask, 0)
	var v: Array[int] = []
	for k in 4:
		v.append(arg(enemy, mask, k + 1))
	v[3] = roundi(v[3] * TAU * GameBoard.UNIT / GameBoard.ANGLE_UNIT)   # in radians once divided by UNIT
	var opacity := arg(enemy, mask, 5)
	add_drawing(Drawing.SPRITE, v, 0, opacity, arg(enemy, mask, 6) != 0, look)
	return true

@warning_ignore("unused_parameter")
# DRT: draws a text
func op_drt(enemy: int, opcode: int, mask: int) -> bool:
	var v: Array[int] = []
	for k in 3:
		v.append(arg(enemy, mask, k))
	var color := arg(enemy, mask, 3)
	var opacity := arg(enemy, mask, 4)
	var is_over := arg(enemy, mask, 5) != 0
	var value := arg(enemy, mask, 6)
	add_drawing(Drawing.TEXT, v, color, opacity, is_over, 0, read_text(enemy).replace("{}", str(value)))
	return true

@warning_ignore("unused_parameter")
# BTC: touching bullets event label
func op_btc(enemy: int, opcode: int, mask: int) -> bool:
	set_cfg(BulletManager.CFG_TOUCH_GROUPS, arg(enemy, mask, 0))
	set_cfg(BulletManager.CFG_TOUCH_EVENT, next_value(enemy) + 1)
	return true

@warning_ignore("unused_parameter")
# BVA: one bullet disappears
func op_bva(enemy: int, opcode: int, mask: int) -> bool:
	var bullet := event_bullet(arg(enemy, mask, 0))
	var frames := arg(enemy, mask, 1)
	if bullet != -1:
		bullet_manager.remove(bullet, frames)
	return true

@warning_ignore("unused_parameter")
# BTA: direction of one bullet
func op_bta(enemy: int, opcode: int, mask: int) -> bool:
	var which := arg(enemy, mask, 0)
	var value := arg(enemy, mask, 1)
	var bullet := event_bullet(which)
	if bullet != -1:
		bullet_manager.angle[bullet] = value & GameBoard.ANGLE_MASK
		bullet_manager.calc_velocity(bullet)
	return true

@warning_ignore("unused_parameter")
# BSS: speed of one bullet
func op_bss(enemy: int, opcode: int, mask: int) -> bool:
	var which := arg(enemy, mask, 0)
	var value := arg(enemy, mask, 1)
	var bullet := event_bullet(which)
	if bullet != -1:
		bullet_manager.speed[bullet] = value
		bullet_manager.calc_velocity(bullet)
	return true
