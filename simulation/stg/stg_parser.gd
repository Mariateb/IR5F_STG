extends RefCounted
class_name StgParser

# ---------------------------------------------------------------------------
# Reads .ir5f text into a tree: text -> tokens -> declarations, statements and
# expressions, as dictionaries with their kind in "n" and their line in "line".
# Only the shape of the code is checked here; names and types: StgCompiler.
# ---------------------------------------------------------------------------

const UNITS := ["px", "deg", "f", "s", "x", "beat", "beats"]
const OPERATORS_2 := ["==", "!=", "<=", ">=", "&&", "||", "+=", "-=", "*=", "/=", "%=", "++", "--"]
const OPERATORS_1 := "+-*/%<>=!?:;,.(){}[]|"
const ASSIGNS := ["=", "+=", "-=", "*=", "/=", "%="]
# Binary operators and their priority
const PRIORITY := {
	"||": 1, "&&": 2, "==": 3, "!=": 3, "<": 4, "<=": 4, ">": 4, ">=": 4,
	"+": 5, "-": 5, "*": 6, "/": 6, "%": 6,
}
# Words that can't be names
const KEYWORDS := ["class", "enum", "struct", "void", "const", "use", "if", "else", "for", "in", "while", "repeat", "forever",
	"switch", "case", "default", "stop_time", "break", "continue", "return", "this", "super", "true", "false",
	"public", "protected", "private", "pack_private", "abstract", "interface", "is"]
# Words of other languages, and what to write here
const NOT_HERE := {
	"func": "a function is a method of a class, and starts with void: void spiral() { }",
	"event": "what a bullet does when it bursts is a method of its class: void on_burst() { }",
	"shared": "an enemy's variable is a field of its class: int count = 0;",
	"new": "new isn't needed: spawn(Fairy(), at=...)",
	"none": "nobody is null: Enemy left = null;",
	"var": "a variable starts with its type: int count = 0;",
}

var tokens := []        # { k: num name str op end, t: text, v: number, unit, line }
var pos := 0
var error := ""         # the first error ("" = none) and its line
var error_line := 0
var first_line := 1     # number of the text's first line (StgCompiler: tells the files apart)
var silenced := {}      # line -> the warnings its // ok: comment names (see StgWarnings)
var silenced_in_file := {}   # the ones of // ok in this file: -> the comment's line
static var ok_comment := RegEx.create_from_string("^//\\s*ok( in this file)?\\s*:(.*)$")

# Records the first error and jumps to the end, so every loop stops
func fail(line: int, message: String) -> void:
	if error == "":
		error = message
		error_line = line
	pos = tokens.size() - 1

# ---------------------------------------------------------------------------
# Tokens
# ---------------------------------------------------------------------------

# Test for a letter or _
static func is_letter(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z")

# Test for a digit
static func is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"

# Splits the text into tokens
func tokenize(text: String) -> void:
	var i := 0
	var line := first_line
	var size := text.length()
	while i < size and error == "":
		var c := text[i]
		if c == "\n":
			line += 1
			i += 1
		elif c == " " or c == "\t" or c == "\r":
			i += 1
		elif text.substr(i, 2) == "//":
			var stop := text.find("\n", i)
			stop = size if stop == -1 else stop
			read_ok_comment(text.substr(i, stop - i).strip_edges(), line)
			i = stop
		elif text.substr(i, 2) == "/*":
			var stop := text.find("*/", i + 2)
			if stop == -1:
				fail(line, "this /* comment is never closed with */")
				break
			line += text.substr(i, stop - i).count("\n")
			i = stop + 2
		elif is_digit(c):
			var start := i
			while i < size and is_digit(text[i]):
				i += 1
			if i + 1 < size and text[i] == "." and is_digit(text[i + 1]):
				i += 1
				while i < size and is_digit(text[i]):
					i += 1
			var number := text.substr(start, i - start)
			start = i
			while i < size and (is_letter(text[i]) or is_digit(text[i])):
				i += 1
			var unit := text.substr(start, i - start)
			if unit != "" and not unit in UNITS:
				fail(line, "unknown unit '%s' in %s%s (units: px, deg, f, s, x, beats)" % [unit, number, unit])
				break
			tokens.append({ "k": "num", "t": number + unit, "v": number.to_float(), "unit": unit, "line": line })
		elif is_letter(c):
			var start := i
			while i < size and (is_letter(text[i]) or is_digit(text[i])):
				i += 1
			var word := text.substr(start, i - start)
			if word == "this":
				fail(line, "This is written with a capital T: This.hp, This.x, move_to(This + (0px, 20px), 30f)")
			tokens.append({ "k": "name", "t": "this" if word == "This" else word, "line": line })   # the compiler reads it as this
		elif c == "\"" or c == "'":
			var value := ""
			i += 1
			while i < size and text[i] != c and text[i] != "\n":
				if text[i] == "\\" and i + 1 < size:
					i += 1
				value += text[i]
				i += 1
			if i >= size or text[i] == "\n":
				fail(line, "this text is never closed with %s" % c)
				break
			i += 1
			tokens.append({ "k": "str", "t": value, "line": line })
		elif text.substr(i, 2) in OPERATORS_2:
			tokens.append({ "k": "op", "t": text.substr(i, 2), "line": line })
			i += 2
		elif OPERATORS_1.contains(c):
			tokens.append({ "k": "op", "t": c, "line": line })
			i += 1
		else:
			fail(line, "comments start with //, not #" if c == "#" else "unexpected '%s'" % c)
	tokens.append({ "k": "end", "t": "the end of the file", "line": line })

# // ok: unused, shadow   and   // ok in this file: shadow
func read_ok_comment(comment: String, line: int) -> void:
	var found := ok_comment.search(comment)
	if found == null:
		return
	var names := Array(found.get_string(2).split(",")).map(func(n): return n.strip_edges())
	if found.get_string(1) == "":
		silenced[line] = names
	else:
		for name in names:
			silenced_in_file[name] = line

# Current token
func tok() -> Dictionary:
	return tokens[pos]

# The token after the current one
func next_tok() -> Dictionary:
	return tokens[mini(pos + 1, tokens.size() - 1)]

# The token n places further
func ahead(n: int) -> Dictionary:
	return tokens[mini(pos + n, tokens.size() - 1)]

# Takes the current token and moves on (the last one stays)
func take() -> Dictionary:
	var t: Dictionary = tokens[pos]
	if pos < tokens.size() - 1:
		pos += 1
	return t

# Test for an operator
func is_op(text: String) -> bool:
	return tok().k == "op" and tok().t == text

# Test for a word
func is_word(text: String) -> bool:
	return tok().k == "name" and tok().t == text

# Takes an operator if it's there
func accept(text: String) -> bool:
	if not is_op(text):
		return false
	take()
	return true

# Takes an operator that must be there
func expect(text: String, where: String) -> void:
	if is_op(text):
		take()
		return
	# A missing ; is noticed on the next line: show the line it belongs to
	var line: int = tokens[pos - 1].line if pos > 0 and text == ";" else tok().line
	fail(line, "missing %s %s (found %s)" % [text, where, tok().t])

# Takes a new name
func expect_name(what: String) -> String:
	if tok().k != "name" or tok().t in KEYWORDS:
		fail(tok().line, NOT_HERE[tok().t] if NOT_HERE.has(tok().t) else "%s needs a name (found %s)" % [what, tok().t])
		return ""
	return take().t

# ---------------------------------------------------------------------------
# Declarations
# ---------------------------------------------------------------------------

# Parses a whole text: the list of its declarations
func parse(text: String) -> Array:
	tokenize(text)
	return parse_tokens()

# The same, once it's in tokens (StgCompiler changes some, for the packs)
func parse_tokens() -> Array:
	var list := []
	if error != "":
		return list
	while tok().k != "end":
		var node := parse_declaration()
		if error != "":
			break
		list.append(node)
	return list

# Takes public, protected, private or pack_private, "" if there's none
func take_visibility() -> String:
	return take().t if tok().k == "name" and tok().t in StgVisibility.MEMBER_WORDS else ""

# Fails if one of these words is here, where it means nothing
func refuse_visibility(why: String) -> void:
	if tok().k == "name" and tok().t in StgVisibility.MEMBER_WORDS:
		fail(tok().line, "%s goes before a field, a constant or a method of a class: %s" % [tok().t, why])

# A declaration outside the classes, with who can use it
func parse_declaration() -> Dictionary:
	var line: int = tok().line
	var word := take_visibility()
	if word != "" and not word in StgVisibility.OUTSIDE_WORDS:
		fail(line, "outside the classes, only public and pack_private: %s is for the members of a class" % word)
		return {}
	if word != "" and is_word("use"):
		fail(line, "use takes no %s: it only concerns this file" % word)
		return {}
	var node := parse_plain_declaration()
	node["visibility"] = word
	return node

# use, const, enum, class, a curve, or a bullet in one line
func parse_plain_declaration() -> Dictionary:
	var line: int = tok().line
	if is_word("use"):
		take()
		var is_pack := is_word("pack")
		if is_pack:
			take()
		if tok().k != "str":
			fail(line, "use needs a file: use \"fairies.ir5f\"; (or use pack \"petals\";)")
			return {}
		var file: String = take().t
		expect(";", "after use")
		return { "n": "use", "file": file, "pack": is_pack, "line": line }
	if is_word("class"):
		return parse_class()
	if is_word("abstract"):
		take()
		if not is_word("class"):
			fail(line, "outside the classes, abstract goes before a class: abstract class Guardian : Enemy { }")
			return {}
		var node := parse_class()
		node["is_abstract"] = true
		return node
	if is_word("interface"):
		return parse_interface()
	if is_word("enum"):
		return parse_enum()
	if is_word("struct"):
		return parse_struct()
	if is_word("const"):
		return parse_const("const int ARMS = 4;")
	if tok().k == "name" and NOT_HERE.has(tok().t):
		fail(line, NOT_HERE[tok().t])
		return {}
	if next_tok().k == "name" and ahead(2).t == "(" and (is_word("void") or not tok().t in KEYWORDS):
		return parse_function(take().t, line)
	if starts_with_type() and not tok().t in KEYWORDS:
		return parse_variable()
	fail(line, "only use, const, enum, struct, class, Bullet, Bezier, Curve and methods go outside a class (found %s). Code that runs goes in a class's void main() { }" % tok().t)
	return {}

# Test for a type and a name: int count, Color[] rainbow
func starts_with_type() -> bool:
	if tok().k != "name":
		return false
	return next_tok().k == "name" or (next_tok().t == "[" and ahead(2).t == "]" and ahead(3).k == "name")

# const type name = value;
func parse_const(example: String) -> Dictionary:
	var line: int = take().line
	if not starts_with_type():
		fail(line, "const needs a type and a name: %s" % example)
		return {}
	var node := parse_variable()
	if error == "":
		node.n = "const"
	return node

# enum Phase { CALM, ANGRY }
func parse_enum() -> Dictionary:
	var line: int = take().line
	var node := { "n": "enum", "name": expect_name("enum"), "values": [], "line": line }
	expect("{", "after the name of the enum")
	while tok().k != "end" and not is_op("}"):
		var value := expect_name("a value of %s" % node.name)
		if value in node.values:
			fail(line, "%s has two values called %s" % [node.name, value])
		node.values.append(value)
		if is_op("="):
			fail(line, "the values of an enum have no number: enum %s { %s, ... }" % [node.name, value])
		if not accept(","):
			break
	expect("}", "at the end of the enum")
	accept(";")
	if error == "" and node.values.is_empty():
		fail(line, "an enum needs values: enum %s { CALM, ANGRY }" % node.name)
	return node

# struct Wave { int count; Length speed = 2px; }
func parse_struct() -> Dictionary:
	var line: int = take().line
	var node := { "n": "struct", "name": expect_name("struct"), "fields": [], "line": line }
	expect("{", "after the name of the struct")
	while tok().k != "end" and not is_op("}"):
		refuse_visibility("the values of a struct are always public")
		if not starts_with_type() or next_tok().k != "name":
			fail(tok().line, "a struct only holds values, each with its type: struct %s { int count; Length speed; }" % node.name)
			return {}
		var field := { "type": take().t, "name": expect_name("a value of %s" % node.name), "value": {} }
		if accept("="):
			field.value = parse_expr()
		expect(";", "at the end of the line")
		node.fields.append(field)
	expect("}", "at the end of the struct")
	accept(";")
	if error == "" and node.fields.is_empty():
		fail(line, "a struct needs values: struct %s { int count; Length speed; }" % node.name)
	return node

# class Name : Parent { settings, fields and methods }
func parse_class() -> Dictionary:
	var line: int = take().line
	var node := { "n": "class", "name": expect_name("class"), "parent": "", "interfaces": [], "settings": {}, "fields": [], "methods": {}, "line": line }
	if not accept(":"):
		fail(line, "%s needs a parent: class %s : Enemy { } (or Bullet, SpellCard, Boss, Stage...)" % [node.name, node.name])
		return {}
	node.parent = expect_name("the parent class")
	while accept(","):   # its interfaces
		node.interfaces.append(expect_name("an interface"))
	expect("{", "at the start of the class")
	while not is_op("}"):
		if tok().k == "end":
			fail(line, "class %s is never closed with }" % node.name)
			return {}
		parse_member(node)
	node["last_line"] = take().line
	accept(";")
	return node

# One setting, field or method of a class
func parse_member(node: Dictionary) -> void:
	var line: int = tok().line
	if tok().k != "name":
		fail(line, "expected a setting, a field or a method of %s, found %s" % [node.name, tok().t])
		return
	var word := take_visibility()
	if NOT_HERE.has(tok().t):
		fail(line, NOT_HERE[tok().t])
		return
	if is_word("abstract"):
		take()
		if word == "private":
			fail(line, "an abstract method can't be private: other classes write it")
		elif next_tok().k != "name" or ahead(2).t != "(":
			fail(line, "only a method can be abstract: abstract void attack();")
		else:
			var method := parse_signature(take().t, line)
			method["is_abstract"] = true
			expect_no_code("an abstract method has no code: the classes that extend %s write it" % node.name)
			add_method(node, method, word)
		return
	if is_word("enum") or is_word("struct"):
		fail(line, "an enum or a struct goes outside the classes")
		return
	if is_word("const"):
		add_field(node, parse_const("const int ARMS = 4;"), word)
		return
	if is_word("void"):
		take()
		parse_method(node, "void", line, word)
		return
	if next_tok().k == "op" and next_tok().t == "=":
		var setting: String = take().t
		take()
		if word != "":
			fail(line, "a setting takes no %s: %s = ...; (a new field needs its type: %s int %s = ...;)" % [word, setting, word, setting])
			return
		if node.settings.has(setting):
			fail(line, "%s is set twice in %s" % [setting, node.name])
		node.settings[setting] = { "value": parse_expr(), "line": line }
		expect(";", "at the end of the line")
		return
	if next_tok().k == "op" and next_tok().t == "(":
		fail(line, "a method starts with void, or the type it gives back: void %s() { }" % tok().t)
		return
	if not starts_with_type():
		fail(line, "expected a setting (hp = 20;), a field (int count = 0;) or a method (void main() { }), found %s" % tok().t)
		return
	if next_tok().k == "name" and ahead(2).t == "(":   # length wave_height(int i) { return ...; }
		parse_method(node, take().t, line, word)
		return
	add_field(node, parse_variable(), word)

# Adds a field or a constant to its class
func add_field(node: Dictionary, field: Dictionary, word: String) -> void:
	field["visibility"] = word
	field["cls"] = node.name
	node.fields.append(field)

# A method, from its name. type: what it gives back, or void
func parse_method(node: Dictionary, type: String, line: int, word: String) -> void:
	add_method(node, parse_function(type, line), word)

func add_method(node: Dictionary, method: Dictionary, word: String) -> void:
	method["visibility"] = word
	method["cls"] = node.name
	if error == "" and node.methods.has(method.name):
		fail(method.line, "%s has two methods called %s" % [node.name, method.name])
	node.methods[method.name] = method

# From its name: a method of a class, or one outside the classes
func parse_function(type: String, line: int) -> Dictionary:
	var method := parse_signature(type, line)
	if is_op(";"):
		fail(line, "%s needs its code, between { } (abstract class and abstract void %s(); leave it to the classes that extend this one)" % [method.name, method.name])
		return method
	method.body = parse_block()
	method["last_line"] = tokens[maxi(pos - 1, 0)].line
	return method

# What a method is called with, without its code. said: as the script writes it
func parse_signature(type: String, line: int) -> Dictionary:
	var method := expect_name("a method")
	var params := parse_params(method)
	return { "n": "function", "name": method, "type": type, "params": params, "body": [], "line": line,
			"said": "%s %s(%s)" % [type, method, ", ".join(params.map(func(p): return "%s %s" % [p.type, p.name]))] }

# The ; after a method that has no code
func expect_no_code(why: String) -> void:
	if is_op("{"):
		fail(tok().line, why)
	else:
		expect(";", "after the method")

# interface Name : Others { methods without code }
func parse_interface() -> Dictionary:
	var line: int = take().line
	var node := { "n": "interface", "name": expect_name("interface"), "interfaces": [], "methods": {}, "line": line }
	if accept(":"):
		node.interfaces.append(expect_name("an interface"))
		while accept(","):
			node.interfaces.append(expect_name("an interface"))
	expect("{", "at the start of the interface")
	while error == "" and not is_op("}"):
		var at: int = tok().line
		var word := take_visibility()
		if tok().k == "end":
			fail(line, "interface %s is never closed with }" % node.name)
		elif not word in ["", "public"]:
			fail(at, "the methods of an interface are for everyone: %s can't go here" % word)
		elif tok().k != "name" or next_tok().k != "name" or ahead(2).t != "(":
			fail(at, "an interface only has methods, without code: void switch_on(); (for settings and fields, use an abstract class)")
		elif not is_word("void"):
			fail(at, "an interface's methods are void: they're started, so nobody gets what they give back")
		else:
			var method := parse_signature(take().t, at)
			method["is_abstract"] = true
			expect_no_code("an interface has no code: the classes that have it write it (to share code, use an abstract class)")
			add_method(node, method, "")
	if error == "":
		node["last_line"] = take().line
	accept(";")
	return node

# (type name, type name = value)
func parse_params(method: String) -> Array:
	var params := []
	expect("(", "after the method's name")
	while tok().k != "end" and not is_op(")"):
		refuse_visibility("a parameter only exists in its method")
		if tok().k != "name" or next_tok().k != "name":
			fail(tok().line, "a parameter needs a type and a name: void %s(Length speed, Angle turn)" % method)
			return params
		var type: String = take().t
		var param := { "type": type, "name": expect_name("a parameter"), "default": {} }
		if accept("="):
			param.default = parse_expr()
		elif not params.is_empty() and not params[-1].default.is_empty():
			fail(tok().line, "%s needs a value too: the parameters that can be left out go last" % param.name)
		params.append(param)
		if not accept(","):
			break
	expect(")", "after the parameters")
	return params

# type name = expression; or type[] name = [values];
func parse_variable(semicolon := true) -> Dictionary:
	var line: int = tok().line
	var type: String = take().t
	var is_list := accept("[")
	if is_list:
		expect("]", "after [")
	var var_name := expect_name(type)
	if type == "Group" and not is_list:
		if is_op("="):
			fail(line, "a group has no value, bullets are fired into it: Group %s;" % var_name)
			return {}
		if semicolon:
			expect(";", "at the end of the line")
		return { "n": "var", "type": type, "list": false, "name": var_name, "value": { "n": "group", "name": var_name, "line": line }, "line": line }
	if is_list and is_op(";"):   # an empty list, to fill later
		if semicolon:
			take()
		return { "n": "var", "type": type, "list": true, "name": var_name, "value": { "n": "list", "items": [], "line": line }, "line": line }
	if not is_op("="):
		fail(line, "%s needs a starting value: %s%s %s = ...;" % [var_name, type, "[]" if is_list else "", var_name])
		return {}
	take()
	var value := parse_expr()
	if semicolon:
		expect(";", "at the end of the line")
	return { "n": "var", "type": type, "list": is_list, "name": var_name, "value": value, "line": line }

# ---------------------------------------------------------------------------
# Statements
# ---------------------------------------------------------------------------

# { statements }
func parse_block() -> Array:
	var list := []
	var line: int = tok().line
	expect("{", "at the start of the block")
	while not is_op("}"):
		if tok().k == "end":
			fail(line, "this { is never closed with }")
			return list
		list.append(parse_statement())
	take()
	return list

# A block, or a single statement
func parse_body() -> Array:
	return parse_block() if is_op("{") else [parse_statement()]

# switch (value) { case A: statements... case B, C: statements... default: statements... }
func parse_switch() -> Dictionary:
	var line: int = take().line
	expect("(", "after switch")
	var node := { "n": "switch", "value": parse_expr(), "cases": [], "line": line }
	expect(")", "after the value")
	expect("{", "at the start of the switch")
	var waiting := []       # values of cases with nothing in them: they go with the next one
	var is_default := false
	while tok().k != "end" and not is_op("}"):
		var at: int = tok().line
		if is_word("default"):
			take()
			is_default = true
		elif is_word("case"):
			take()
			waiting.append(parse_expr())
			while accept(","):
				waiting.append(parse_expr())
		else:
			fail(at, "a switch holds cases: case 1: ... (found %s)" % tok().t)
			return {}
		expect(":", "after the case")
		if is_word("case") or is_word("default"):
			continue
		var body := []
		while tok().k != "end" and not (is_op("}") or is_word("case") or is_word("default")):
			body.append(parse_statement())
		if is_default and node.cases.any(func(c): return c.is_default):
			fail(at, "this switch has two defaults")
		node.cases.append({ "values": waiting, "is_default": is_default, "body": body, "line": at })
		waiting = []
		is_default = false
	if tok().k == "end":
		fail(line, "this switch is never closed with }")
	take()
	return node

# One statement
func parse_statement() -> Dictionary:
	var line: int = tok().line
	if is_op("{"):
		return { "n": "block", "body": parse_block(), "line": line }
	if accept(";"):
		return { "n": "block", "body": [], "line": line }
	if tok().k != "name":
		fail(line, "expected a statement, found %s" % tok().t)
		return {}
	refuse_visibility("a variable only exists in its method")
	# These two are names elsewhere: every=3f
	if is_word("every") and not (next_tok().k == "op" and next_tok().t in ASSIGNS + [".", "++", "--"]):
		take()
		var beats := parse_beats()   # on the beat: it waits for it, then runs
		if beats > 0.0:
			return { "n": "forever", "body": [make_call("wait_for_beat", make_number(beats, "x", line), line)] + parse_body(), "line": line }
		var time := parse_expr()
		return { "n": "forever", "every": time, "body": parse_body(), "line": line }
	if is_word("timeline") and next_tok().t == "{":
		return parse_timeline()
	if is_word("at") and next_tok().k == "num":
		fail(line, "at goes in a timeline: timeline { at 2s { ... } at 5s { ... } }")
		return {}
	if is_word("mirrored") and next_tok().t == "{":
		take()
		return { "n": "mirrored", "body": parse_block(), "line": line }
	match tok().t:
		"if":
			take()
			expect("(", "after if")
			var test := parse_expr()
			expect(")", "after the condition")
			var node := { "n": "if", "test": test, "body": parse_body(), "other": [], "line": line }
			if is_word("else"):
				take()
				node.other = parse_body()
			return node
		"switch":
			return parse_switch()
		"case", "default":
			fail(line, "%s goes directly in a switch (value) { }" % tok().t)
			return {}
		"while":
			take()
			expect("(", "after while")
			var test := parse_expr()
			expect(")", "after the condition")
			return { "n": "while", "test": test, "body": parse_body(), "line": line }
		"forever":
			take()
			return { "n": "forever", "body": parse_body(), "line": line }
		"repeat":
			take()
			var count := parse_expr()
			return { "n": "repeat", "count": count, "body": parse_body(), "line": line }
		"for":
			take()
			expect("(", "after for")
			# for (Option option in Player.options)
			if is_word("Option") and ahead(2).t == "in":
				take()
				var option := expect_name("Option")
				take()
				if parse_path() != "Player.options":
					fail(line, "for ... in goes over Player.options")
				expect(")", "after for")
				return { "n": "options", "name": option, "body": parse_body(), "line": line }
			# for (Color c in rainbow), for (angle a in circle(60))
			if starts_with_type() and ahead(2).t == "in":
				var each := { "n": "each", "type": take().t, "name": expect_name("for"), "line": line }
				take()
				each["over"] = parse_expr()
				expect(")", "after for")
				each["body"] = parse_body()
				return each
			var first := {} if is_op(";") else parse_simple()
			expect(";", "after the first part of for")
			var test := {} if is_op(";") else parse_expr()
			expect(";", "after the condition of for")
			var step := {} if is_op(")") else parse_simple()
			expect(")", "after for")
			return { "n": "for", "first": first, "test": test, "step": step, "body": parse_body(), "line": line }
		"break", "continue", "return":
			var kind: String = take().t
			var value := parse_expr() if kind == "return" and not is_op(";") else {}
			expect(";", "after " + kind)
			return { "n": kind, "value": value, "line": line }
		"stop_time":
			take()
			var args := parse_args() if is_op("(") else []
			return { "n": "stop", "args": args, "body": parse_block(), "line": line }
		"class", "enum", "struct", "use", "void":
			fail(line, "%s goes outside the methods" % tok().t)
			return {}
		"const":
			return parse_const("const int ARMS = 4;")
	if NOT_HERE.has(tok().t):
		fail(line, NOT_HERE[tok().t])
		return {}
	var node := parse_simple()
	if node.get("n") != "hook":
		expect(";", "at the end of the line")
	return node

# every beat, every 4beats: how many, 0 if it's something else
func parse_beats() -> float:
	if is_word("beat") and next_tok().t != ".":
		take()
		return 1.0
	if tok().k == "num" and tok().unit.begins_with("beat"):
		return take().v
	return 0.0

# timeline { at 2s { } at 5s { } }: the time counts from where the timeline
# starts. Written as: int start = this.age; wait(start + 2s - this.age); { }...
func parse_timeline() -> Dictionary:
	var line: int = take().line
	var start := "(timeline)"
	var age := { "n": "name", "path": "this.age", "line": line }
	var body := [{ "n": "var", "type": "Frames", "list": false, "name": start, "value": age, "line": line }]
	var last := -1.0
	expect("{", "after timeline")
	while tok().k != "end" and not is_op("}"):
		var at: int = tok().line
		if not is_word("at"):
			fail(at, "a timeline only has at 2s { ... } blocks")
			return {}
		take()
		var time := parse_expr()
		if time.get("n") == "number":
			var frames: float = time.v * (60.0 if time.unit == "s" else 1.0)
			if time.unit in ["s", "f"]:
				if frames < last:
					fail(at, "the times of a timeline go up: %s comes after a later one" % time.t)
					return {}
				last = frames
		var then := { "n": "binary", "op": "-", "line": at, "b": age,
				"a": { "n": "binary", "op": "+", "line": at, "a": { "n": "name", "path": start, "line": at }, "b": time } }
		body.append(make_call("wait", { "n": "call", "path": "max", "line": at, "args": [{ "name": "", "value": then }, { "name": "", "value": make_number(0.0, "f", at) }] }, at))
		body.append({ "n": "block", "body": parse_block(), "line": at })
	expect("}", "at the end of the timeline")
	return { "n": "block", "body": body, "line": line }

# A call with one value, made by the parser
func make_call(path: String, value: Dictionary, line: int) -> Dictionary:
	return { "n": "call", "path": path, "args": [{ "name": "", "value": value }], "line": line }

# A number, made by the parser
func make_number(v: float, unit: String, line: int) -> Dictionary:
	return { "n": "number", "v": v, "unit": unit, "t": str(v) + unit, "line": line }

# A variable, an assignment, a call or a later block (on_hp), without its ;
func parse_simple() -> Dictionary:
	var line: int = tok().line
	if starts_with_type():
		return parse_variable(false)
	if tok().k != "name":
		fail(line, "expected a statement, found %s" % tok().t)
		return {}
	var path := parse_path()
	if accept("["):   # spots[2] = 5;
		var index := parse_expr()
		expect("]", "after the number of the list's value")
		if is_op("."):
			fail(line, "put it in a variable first: ... one = %s[...]; then one.something()" % path)
			return {}
		if tok().k == "op" and tok().t in ["++", "--"]:
			var sign: String = take().t
			return { "n": "set_item", "path": path, "index": index, "op": sign[0] + "=", "value": { "n": "number", "v": 1.0, "unit": "", "t": "1", "line": line }, "line": line }
		if tok().k == "op" and tok().t in ASSIGNS:
			var op: String = take().t
			return { "n": "set_item", "path": path, "index": index, "op": op, "value": parse_expr(), "line": line }
		fail(line, "%s[...] does nothing on its own: give it a value with =" % path)
		return {}
	if is_op("("):
		var args := parse_args()
		if is_op("{"):   # on_hp(500) { }
			return { "n": "hook", "path": path, "args": args, "body": parse_block(), "line": line }
		return { "n": "call", "path": path, "args": args, "line": line }
	if tok().k == "op" and tok().t in ["++", "--"]:
		var op: String = take().t
		return { "n": "assign", "path": path, "op": op[0] + "=", "value": { "n": "one", "line": line }, "line": line }
	if tok().k == "op" and tok().t in ASSIGNS:
		var op: String = take().t
		return { "n": "assign", "path": path, "op": op, "value": parse_expr(), "line": line }
	fail(line, "'%s' does nothing on its own: call it with %s(), or give it a value with =" % [path, path])
	return {}

# name or Object.name or Object.name.name
func parse_path() -> String:
	var path: String = take().t
	while is_op(".") and next_tok().k == "name":
		take()
		path += "." + take().t
		if path == "this.bosses" and is_op("["):   # This.bosses[1]: each one has its class, so its number is part of the name
			var line: int = take().line
			var number := take()
			if number.k != "num" or number.unit != "" or number.v != floorf(number.v) or not is_op("]"):
				fail(line, "the number of This.bosses is written there, like This.bosses[0]: each boss has a class of its own")
				return path
			take()
			path = "this.%s%d" % [StgLibrary.TEAM_BOSS, int(number.v)]
	return path

# (value, name=value, ...): [{ name ("" = by position), value }]
func parse_args() -> Array:
	var args := []
	expect("(", "before the arguments")
	while tok().k != "end" and not is_op(")"):
		var arg_name := ""
		if tok().k == "name" and next_tok().k == "op" and next_tok().t == "=":
			arg_name = take().t
			take()
		args.append({ "name": arg_name, "value": parse_expr() })
		if not accept(","):
			break
	expect(")", "after the arguments")
	return args

# ---------------------------------------------------------------------------
# Expressions
# ---------------------------------------------------------------------------

# An expression, with its condition ? a : b, or easy | normal | hard | lunatic
func parse_expr() -> Dictionary:
	var left := parse_binary(1)
	if is_op("|"):
		var at: int = tok().line
		var args := [{ "name": "", "value": left }]
		while accept("|"):
			args.append({ "name": "", "value": parse_binary(1) })
		if args.size() != 4:
			fail(at, "a value for each difficulty needs 4 of them: easy | normal | hard | lunatic (\"or\" is ||)")
		return { "n": "call", "path": "choose_by_difficulty", "args": args, "line": at }
	if is_op("?"):
		var line: int = take().line
		var a := parse_expr()
		expect(":", "between the two choices of ?")
		return { "n": "choice", "test": left, "a": a, "b": parse_expr(), "line": line }
	return left

# Binary operators by priority
func parse_binary(level: int) -> Dictionary:
	var left := parse_unary()
	while tok().k == "op" and PRIORITY.has(tok().t) and PRIORITY[tok().t] >= level:
		var op := take()
		left = { "n": "binary", "op": op.t, "a": left, "b": parse_binary(PRIORITY[op.t] + 1), "line": op.line }
	return left

# left is Door: what class it is. It goes before everything but a . or a (
func parse_is(left: Dictionary) -> Dictionary:
	if not is_word("is"):
		return left
	var line: int = take().line
	return { "n": "is", "a": left, "cls": expect_name("the class after is"), "line": line }

# - and !
func parse_unary() -> Dictionary:
	if is_op("-") or is_op("!"):
		var op := take()
		return { "n": "unary", "op": op.t, "a": parse_unary(), "line": op.line }
	return parse_is(parse_primary())

# A number, text, name, call, (value), (x, y) or [list]
func parse_primary() -> Dictionary:
	var t := tok()
	match t.k:
		"num":
			take()
			if t.unit == "" and is_op("%") and next_tok().t in [")", ","]:   # on_hp(50%)
				take()
				return { "n": "number", "v": t.v, "unit": "%", "t": t.t + "%", "line": t.line }
			return { "n": "number", "v": t.v, "unit": t.unit, "t": t.t, "line": t.line }
		"str":
			take()
			return { "n": "text", "t": t.t, "line": t.line }
		"name":
			if NOT_HERE.has(t.t):
				fail(t.line, NOT_HERE[t.t])
				return {}
			if t.t in KEYWORDS and not t.t in ["true", "false", "this"] and not (t.t == "super" and next_tok().t == "."):
				fail(t.line, "'%s' can't be used as a value" % t.t)
				return {}
			var path := parse_path()
			if is_op("("):
				return { "n": "call", "path": path, "args": parse_args(), "line": t.line }
			if accept("["):   # rainbow[i], spots[i].x
				var index := parse_expr()
				expect("]", "after the number of the list's value")
				var member := ""
				if accept("."):
					member = expect_name("what comes after the .")
				return { "n": "index", "path": path, "index": index, "member": member, "line": t.line }
			return { "n": "name", "path": path, "line": t.line }
	if accept("("):
		var a := parse_expr()
		if accept(","):
			var b := parse_expr()
			expect(")", "after the point")
			return { "n": "point", "a": a, "b": b, "line": t.line }
		expect(")", "to close the parentheses")
		return a
	if accept("["):
		var items := []
		while tok().k != "end" and not is_op("]"):
			items.append(parse_expr())
			if not accept(","):
				break
		expect("]", "at the end of the list")
		return { "n": "list", "items": items, "line": t.line }
	fail(t.line, "expected a value, found %s" % t.t)
	return {}
