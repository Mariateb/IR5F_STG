extends RefCounted
class_name StgVisibility

# ---------------------------------------------------------------------------
# Who can use a field, a constant or a method of a class:
#   public, or no word   everyone
#   protected            its class, and the classes that extend it
#   private              its class alone
#   pack_private         the scripts of its pack
# What counts is the class or the pack the code is written in, known from its
# line, not the object that runs it.
#
# A private member has an inner name with its class in it (anger becomes
# anger__private_Guardian, see StgThis), so a class that extends Guardian can
# have an anger of its own. plain_name gives back what the script says.
# ---------------------------------------------------------------------------

const MEMBER_WORDS := ["public", "protected", "private", "pack_private"]
const OUTSIDE_WORDS := ["public", "pack_private"]   # for what's outside the classes
const RANKS := { "public": 3, "protected": 2, "pack_private": 2, "private": 1 }

static var inner_part := RegEx.create_from_string("__private_\\w+")

var classes: Dictionary     # name -> its node (StgCompiler.classes)
var pack_at: Callable       # line -> the pack it's in, "" for none

func _init(p_classes: Dictionary, p_pack_at: Callable) -> void:
	classes = p_classes
	pack_at = p_pack_at

# The word of a member, public if it has none
static func word_of(member: Dictionary) -> String:
	var word: String = member.get("visibility", "")
	return word if word != "" else "public"

# The name a private member has in the compiler
static func inner_name(name: String, cls: String) -> String:
	return "%s__private_%s" % [name, cls]

# A name (or a message) as the script writes it
static func plain_name(name: String) -> String:
	return inner_part.sub(name, "", true) if name.contains("__private_") else name

# A class and the ones it extends, itself first
func parents(cls: String) -> Array:
	var list := []
	while classes.has(cls) and not cls in list:
		list.append(cls)
		cls = classes[cls].parent
	return list

# Test for a line written in a class
func is_in_class(line: int, cls: String) -> bool:
	return classes.has(cls) and line >= classes[cls].line and line <= classes[cls].get("last_line", classes[cls].line)

# Why the code of a line can't use a member, "" if it can
func refusal(member: Dictionary, line: int) -> String:
	var name := plain_name(member.name).get_slice(".", 0)
	var cls: String = member.get("cls", "")
	match word_of(member):
		"private":
			if not is_in_class(line, cls):
				return "%s is private to %s: only its own methods can use it" % [name, cls]
		"protected":
			if not classes.keys().any(func(c): return is_in_class(line, c) and cls in parents(c)):
				return "%s is protected in %s: only this class and the ones that extend it can use it" % [name, cls]
		"pack_private":
			if pack_at.call(line) != pack_at.call(member.line):
				return "%s is pack_private in %s: only the scripts of its pack can use it" % [name, cls]
	return ""

# The member a name means for the code of a line, the closest one it can use:
# { name (the inner one), hidden (why it can't, "" if it can) }, {} if there's
# none. table: "fields" (constants too) or "methods"
func find(cls: String, name: String, table: String, line: int) -> Dictionary:
	var hidden := {}
	for c in parents(cls):
		for member in (classes[c].fields if table == "fields" else classes[c].methods.values()):
			var plain := plain_name(member.name)
			if plain != name and not plain.begins_with(name + "."):   # wave.count: a struct's
				continue
			var why := refusal(member, line)
			if why == "":
				var is_named: bool = word_of(member) != "private" or plain != member.name   # StgThis asks before they are
				return { "name": member.name if is_named else inner_name(plain, c), "hidden": "" }
			if hidden.is_empty():
				hidden = { "name": member.name, "hidden": why }
	return hidden

# Why a method can't replace the one of a parent with the same name, "" if it can
static func override_problem(member: Dictionary, above: Dictionary) -> String:
	var word := word_of(member)
	var before := word_of(above)
	if RANKS[word] > RANKS[before] or word == before:
		return ""
	return "%s is %s in %s: here it can't be %s" % [member.name, before, above.cls, word]
