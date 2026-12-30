extends RefCounted
class_name StgAttacks

# ---------------------------------------------------------------------------
# Writes the attacks of the bosses, one after the other or a whole team's
# (a part of StgCompiler).
# ---------------------------------------------------------------------------

var compiler: StgCompiler:   # weakly: it holds this part
	get:
		return compiler_ref.get_ref()
var compiler_ref: WeakRef

func _init(p_compiler: StgCompiler) -> void:
	compiler_ref = weakref(p_compiler)

# ---------------------------------------------------------------------------
# Bosses: one attack after the other
# ---------------------------------------------------------------------------

# The attacks of a boss: a list of bars, each a list of classes
func read_bars(cls: String) -> Array:
	var given := compiler.get_setting(cls, "bars")
	if given.is_empty() or given.value.get("n") != "list" or given.value.items.is_empty():
		compiler.err(compiler.classes[cls].line, "a boss needs its attacks: bars = [[Opening, FirstCard], [LastCard]];")
		return []
	var bars := []
	for item in given.value.items:
		var bar := []
		for a in (item.items if item.get("n") == "list" else [item]):
			var name: String = a.get("path", "")
			if a.get("n") != "name" or not compiler.classes.has(name) or not compiler.classes[name].kind in StgLibrary.ATTACKS:
				compiler.err(a.get("line", given.line), "bars needs attacks (classes that extend NonSpell, SpellCard, TimeoutCard, LastWord or FinalCard)%s" % StgCompiler.did_you_mean(name, compiler.classes.keys()))
				continue
			bar.append(name)
		var alone := bar.filter(func(a): return is_team_card(a) or compiler.classes[a].kind == "FinalCard")
		if not alone.is_empty() and bar.size() > 1:
			compiler.err(item.get("line", given.line), "%s needs a health bar to itself: [%s]" % [alone[0], alone[0]])
		if bar.size() > StgLibrary.MAX_BAR_ATTACKS:
			compiler.err(item.line, "a bar holds %d attacks at most" % StgLibrary.MAX_BAR_ATTACKS)
		elif not bar.is_empty():
			bars.append(bar)
	return bars

# The attacks of a boss, without what's wrong with them (read_bars says it)
func read_attacks(cls: String) -> Array:
	var list := []
	var given: Dictionary = compiler.get_setting(cls, "bars").get("value", {})
	for item in given.get("items", []):
		for a in (item.items if item.get("n") == "list" else [item]):
			if compiler.classes.has(a.get("path", "")):
				list.append(a.path)
	return list

# Writes every attack of a boss: a bar's HP is its attacks' together. An
# attack starts when the HP falls to its part (ETH), or when the last bar is
# empty (EDT). When an attack's time runs out, the HP falls to its end (__clock)
func write_bars(cls: String) -> void:
	var boss := compiler.unit_of(cls)
	var bars := read_bars(cls)
	var line: int = compiler.classes[cls].line
	if bars.is_empty():
		compiler.emit(cls + "__bar1:\nTEN", line)
		return
	if needs_team(cls) and teams_with([cls]).is_empty():
		compiler.err(line, "%s has a TeamCard, so it needs a team: class Name : BossTeam { bosses = [%s, ...]; }" % [cls, cls])
	var previous := {}
	for b in bars.size():
		var tops := ["0"]      # the HP when each attack starts, then 0
		for i in range(bars[b].size() - 1, -1, -1):
			tops.push_front(StgExpressions.join("+", tops[0], attack_hp(bars[b][i])))
		for i in bars[b].size():
			line = compiler.classes[bars[b][i]].line
			var u := compiler.make_unit(bars[b][i], "%s__%d_%d" % [cls, b + 1, i + 1], boss.slots)
			u.boss = cls
			u.bottom = tops[i + 1]
			for f in boss.fields:   # the boss's own fields: boss.name
				u.scope.names["boss." + f.name] = boss.scope.names[f.name]
			compiler.emit("%s__%d_%d:" % [cls, b + 1, i + 1] if i > 0 else "%s__bar%d:" % [cls, b + 1], line)
			if not previous.is_empty():
				write_attack_end(previous)
				write_team_wait(line)
				compiler.emit("PAU %d" % (StgLibrary.REST_SAME_BAR if i > 0 else StgLibrary.REST_NEXT_BAR), line)
			if i == 0:
				compiler.emit("ECR %d\nEHP %s" % [bars.size() - 1 - b, tops[0]], line)
				for k in range(1, bars[b].size()):
					compiler.emit("ETH %s %s__%d_%d" % [tops[k], cls, b + 1, k + 1], line)
				compiler.emit("EDT %s__bar%d" % [cls, b + 2], line)   # the next bar, or the end
			previous = u
			if is_team_card(u.cls):
				write_shared_part(u, cls)
				continue
			write_attack_start(u, cls, tops[i], i > 0)
			for name in compiler.method_names(u.cls):   # even the ones nothing calls, for their mistakes
				compiler.method_label(u, compiler.find_method(u.cls, name)[0], name)
	line = compiler.classes[cls].line
	compiler.emit("%s__bar%d:" % [cls, bars.size() + 1], line)
	write_attack_end(previous, true)
	compiler.emit("SFX DEFEATED", line)
	compiler.write_engine_call(boss, "on_defeat", line)
	compiler.emit("PAU %d\nTEN" % StgLibrary.REST_NEXT_BAR, line)

# An attack's part of the bar
func attack_hp(cls: String) -> String:
	if compiler.classes[cls].kind == "TimeoutCard":
		return str(StgLibrary.TIMEOUT_HP)
	return compiler.setting_value(cls, "hp").x

# Writes the start of an attack: the card, the boss goes to its place, then main
func write_attack_start(u: Dictionary, boss: String, top: String, set_hp: bool) -> void:
	var cls: String = u.cls
	var kind: String = compiler.classes[cls].kind
	var line: int = compiler.classes[cls].line
	compiler.begin_routine(u, cls, u.scope, "TEN")
	write_card(cls)
	var at := compiler.setting_value(boss if compiler.get_setting(cls, "position").is_empty() else cls, "position")
	if read_attacks(boss).any(compiler.sets_movement):
		compiler.write_movement([cls, boss], {}, line, true)
	compiler.emit("MOV %s %s %d OUT_SINE\nPAU %d" % [at.x, at.y, StgLibrary.ATTACK_INTRO, StgLibrary.ATTACK_INTRO], line)
	if set_hp:
		compiler.emit("EHS %s" % top, line)   # shots during the pause don't count
	write_attack_code(u, line)

# What an attack does once its boss is there
func write_attack_code(u: Dictionary, line: int) -> void:
	write_clock(line)
	compiler.write_fields(u)
	compiler.write_player_reactions(u, line)
	compiler.write_engine_call(u, "main", line)
	compiler.emit("TEN", line)

# Declares an attack: its card, its timer, and what it drops
func write_card(cls: String) -> void:
	var kind: String = compiler.classes[cls].kind
	var line: int = compiler.classes[cls].line
	if kind == "NonSpell":
		compiler.emit("TMR %s %d" % [compiler.setting_value(cls, "time").x, StgLibrary.ATTACK_INTRO], line)
	else:
		var name := compiler.text_setting(cls, "name")
		if name == "":
			compiler.err(line, "%s needs a name: name = 'Sign \"Name\"';" % cls)
		compiler.emit("CRD %s %s" % ["0" if kind in StgLibrary.UNTIMED else compiler.setting_value(cls, "time").x, name], line)
		if kind == "TimeoutCard":
			compiler.emit("CTY TIMEOUT", line)
		elif kind == "LastWord":
			compiler.emit("CTY LAST_WORD", line)
		elif kind == "FinalCard":
			compiler.emit("CTY FINAL", line)
		if not kind in StgLibrary.UNTIMED:   # its time waits for its main
			compiler.emit("TMR %s %d" % [compiler.setting_value(cls, "time").x, StgLibrary.ATTACK_INTRO], line)
		var goal := compiler.text_setting(cls, "goal")
		if goal != "":
			compiler.emit("CGO " + goal, line)
		compiler.emit("SFX SPELL_CARD", line)
	compiler.emit("EIT %s %s %s" % [compiler.setting_value(cls, "power_items").x, compiler.setting_value(cls, "point_items").x, compiler.setting_value(cls, "life_pieces").x], line)

# ---------------------------------------------------------------------------
# An attack for a whole team: class Eclipse : SpellCard, TeamCard
# ---------------------------------------------------------------------------

# Test for an attack that all the bosses of a team do together
func is_team_card(cls: String) -> bool:
	return compiler.parents(cls).any(func(c): return StgLibrary.TEAM_CARD in compiler.classes[c].get("interfaces", []))

# Test for a boss or an attack that only works in a team
func needs_team(cls: String) -> bool:
	return is_team_card(cls) or (compiler.classes[cls].kind == "Boss" and read_attacks(cls).any(is_team_card))

func check_fought_alone(cls: String, line: int) -> void:
	if is_team_card(cls):
		compiler.err(line, "%s is a TeamCard: play the team of the bosses who have it" % cls)
	elif needs_team(cls):
		compiler.err(line, "%s has a TeamCard (%s), so it can't be fought alone: spawn its team" % [cls, read_attacks(cls).filter(is_team_card)[0]])

# The bosses of a team, without what's wrong with them (read_bosses says it)
func team_list(team: String) -> Array:
	var given: Dictionary = compiler.get_setting(team, "bosses").get("value", {})
	return given.get("items", []).map(func(i): return i.get("path", "")).filter(func(b): return compiler.classes.has(b) and compiler.classes[b].kind == "Boss")

# The teams that one of these is, or is in: a team, a boss, or the attack of one
func teams_with(list: Array) -> Array:
	return compiler.classes.keys().filter(func(team): return compiler.classes[team].kind == "BossTeam" and not compiler.is_abstract(team) \
			and (team in list or team_list(team).any(func(b): return b in list or read_attacks(b).any(func(a): return a in list))))

# A team's bosses have their TeamCards at the same places: they go from one
# attack to the next together
func check_team_cards(team: String, line: int) -> void:
	var bosses := team_list(team)
	var attacks := bosses.map(read_attacks)
	for b in bosses.size():
		for k in attacks[b].size():
			var card: String = attacks[b][k]
			if not is_team_card(card):
				continue
			for other in bosses.size():
				if not card in attacks[other]:
					compiler.err(line, "%s has %s, but %s doesn't: every boss of the team needs it in its bars" % [bosses[b], card, bosses[other]])
				elif k >= attacks[other].size() or attacks[other][k] != card:
					compiler.err(line, "%s is attack number %d of %s, and number %d of %s: it has to be at the same place" % [card, k + 1, bosses[b], attacks[other].find(card) + 1, bosses[other]])

# What each boss does for it: go to its place. Another enemy runs the attack
func write_shared_part(u: Dictionary, boss: String) -> void:
	var line: int = compiler.classes[u.cls].line
	u.is_shared = true
	compiler.begin_routine(u, u.cls, u.scope, "TEN")
	if not compiler.get_setting(u.cls, "position").is_empty():
		compiler.err(compiler.get_setting(u.cls, "position").line, "a TeamCard has no position: each boss goes to its own")
	compiler.emit("EIT 0 0 0", line)
	compiler.emit("ETA " + shared_label(u.cls), line)
	if read_attacks(boss).any(compiler.sets_movement):
		compiler.write_movement([u.cls, boss], {}, line, true)
	var at := compiler.setting_value(boss, "position")
	compiler.emit("MOV %s %s %d OUT_SINE\nTEN" % [at.x, at.y, StgLibrary.ATTACK_INTRO], line)

# The label where the enemy who runs it starts
func shared_label(cls: String) -> String:
	var label := cls + "__shared"
	if not compiler.entries.has(label):
		compiler.entries[label] = label
		compiler.queue.append(write_shared_attack.bind(label, cls))
	return label

# Writes a TeamCard, once for all the bosses
func write_shared_attack(label: String, cls: String) -> void:
	var line: int = compiler.classes[cls].line
	var u := compiler.make_unit(cls, label)
	u.is_shared = true
	u.bottom = "0"
	compiler.begin_routine(u, cls, u.scope, "TEN")
	compiler.emit("%s:\nEHP %s\nEDT %s__end" % [label, attack_hp(cls), label], line)
	write_card(cls)
	compiler.emit("PAU %d" % StgLibrary.ATTACK_INTRO, line)
	write_attack_code(u, line)
	compiler.emit("%s__end:\nCEN" % label, line)
	compiler.begin_routine(u, cls, u.scope, "TEN")
	compiler.write_engine_call(u, "on_end", line)
	compiler.emit("TEN", line)
	for name in compiler.method_names(cls):
		compiler.method_label(u, compiler.find_method(cls, name)[0], name)

# This.bosses[1], written bosses__1: a boss of the team, of its own class
func team_boss(name: String, line: int) -> Dictionary:
	var number := name.trim_prefix(StgLibrary.TEAM_BOSS).to_int()
	var cls: String = compiler.unit.get("cls", "")
	var own: String = compiler.unit.get("boss", cls)
	var teams := teams_with([own])
	if teams.is_empty():
		teams = teams_with([cls])   # one of its attacks, played alone
	if teams.is_empty():
		return compiler.bad(line, "This.bosses is for a BossTeam, its bosses and their attacks%s" % (": %s is in no team" % own if compiler.classes.has(own) and compiler.classes[own].kind == "Boss" else ""))
	var found := ""
	for team in teams:
		var bosses := team_list(team)
		if number >= bosses.size():
			return compiler.bad(line, "%s has %d bosses: This.bosses[0] to This.bosses[%d]" % [team, bosses.size(), bosses.size() - 1])
		if found != "" and found != bosses[number]:
			return compiler.bad(line, "This.bosses[%d] is a %s in one team and a %s in %s: it has to be the same class" % [number, found, bosses[number], team])
		found = bosses[number]
	var is_own: bool = team_list(teams[0]).find(own) == number   # fought alone, it's the only one there
	return { "t": compiler.enemy_type(found), "x": "team_boss(%d, %d)" % [number, int(is_own)], "c": false }

# Starts the thread that ends the attack when its time is over
func write_clock(line: int) -> void:
	if compiler.unit.has("bottom") and compiler.unit.get("has_clock", not compiler.classes[compiler.unit.cls].kind in StgLibrary.UNTIMED):
		compiler.uses_clock = true
		compiler.emit("TGO __clock %s" % compiler.unit.bottom, line)

# Whether the script has a team of bosses: any Boss can be fought in it, or alone
func has_team() -> bool:
	return compiler.classes.values().any(func(c): return c.kind == "BossTeam")

# A boss of a team waits for the others before its next attack
func write_team_wait(line: int) -> void:
	if has_team():
		var wait := compiler.new_label("team_wait")
		var go := compiler.new_label("team_go")
		compiler.emit("ETW\n%s:\nJMP %s ($WAITING == 0)\nPAU 1\nJMP %s\n%s:" % [wait, go, wait, go], line)

# The bosses of a team
func read_bosses(cls: String) -> Array:
	var given := compiler.get_setting(cls, "bosses")
	var least: int = StgLibrary.TEAM_BOSSES[0]
	var most: int = StgLibrary.TEAM_BOSSES[1]
	if given.is_empty() or given.value.get("n") != "list":
		compiler.err(compiler.classes[cls].line, "a team needs its bosses: bosses = [Moon, Sun];")
		return []
	var bosses := []
	for item in given.value.items:
		var name: String = item.get("path", "")
		if item.get("n") != "name" or not compiler.classes.has(name) or compiler.classes[name].kind != "Boss":
			compiler.err(item.get("line", given.line), "bosses needs classes that extend Boss%s" % StgCompiler.did_you_mean(name, compiler.classes.keys()))
		elif compiler.is_abstract(name):
			compiler.err(item.get("line", given.line), "%s is abstract: only a class that extends it can fight" % name)
		else:
			bosses.append(name)
	if given.value.items.size() < least or given.value.items.size() > most:
		compiler.err(given.line, "a team has %d or %d bosses" % [least, most])
	return bosses

# Writes a team: an enemy nobody sees brings the bosses, and stays until
# they're all gone. They fight by themselves (write_bars)
func write_team(u: Dictionary, line: int) -> void:
	compiler.emit("ETB %s" % compiler.setting_value(u.cls, "next_attack").x, line)
	for boss in read_bosses(u.cls):
		compiler.emit("EBS %s %s -8192 1000\nETJ $NEW" % [compiler.entry_label(boss, []), compiler.setting_value(boss, "position").x], line)
	check_team_cards(u.cls, compiler.get_setting(u.cls, "bosses").get("line", line))
	compiler.write_engine_call(u, "on_start", line)
	var wait := compiler.new_label("team_fight")
	compiler.emit("ETS\n%s:\nPAU 1\nJMP %s ($TEAM > 0)" % [wait, wait], line)
	compiler.write_engine_call(u, "on_defeat", line)
	compiler.emit("EDL", line)

# Writes the end of an attack (a card's bullets: cleared by PlayerRules). In a
# team, what's left on the field stays until they're all down (step_team)
func write_attack_end(u: Dictionary, is_last := false) -> void:
	var line: int = compiler.classes[u.cls].line
	compiler.begin_routine(u, u.cls, u.scope, "TEN")
	if u.has("is_shared"):   # the one who ran it ends the card, and runs on_end
		var wait := compiler.new_label("shared_end")
		var go := compiler.new_label("shared_over")
		compiler.emit("ETD %d\n%s:\nJMP %s ($SHARED == 0)\nPAU 1\nJMP %s\n%s:" % [int(is_last), wait, go, wait, go], line)
		return
	compiler.emit("CEN", line)
	var in_team := compiler.new_label("in_team") if has_team() else ""
	if in_team != "":
		compiler.emit("ETD %d\nJMP %s ($INTEAM)" % [int(is_last), in_team], line)
	if compiler.classes[u.cls].kind == "NonSpell":
		compiler.emit("XCL -1 NORMAL", line)
	write_effects_end(line)
	if in_team != "":
		compiler.emit(in_team + ":", line)
	compiler.write_engine_call(u, "on_end", line)

# What an attack did to the field and to the player ends
func write_effects_end(line: int) -> void:
	if compiler.uses_areas:
		compiler.emit("XAR", line)
	if compiler.uses_walls:
		compiler.emit("TWX", line)
	if compiler.uses_player_effects:
		compiler.emit("PCL", line)
	if compiler.uses_slow_motion:
		compiler.emit("SLO 0", line)

# Between two phases of a FinalCard: the field is cleared, then a rest during
# which nothing hurts the boss
func write_phase_start(line: int) -> void:
	compiler.emit("XCL -1 NORMAL", line)
	write_effects_end(line)
	compiler.emit("PAU %d\nEPS" % StgLibrary.PHASE_REST, line)
