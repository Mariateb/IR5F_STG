extends Node2D
class_name EndScreen

# The end of a game, over the field: how it ended, what the player did
# (RunRecord), and a list of what to do next, which comes after a moment.

const SHADE := Color(0, 0, 0, 0.55)
const TITLE_Y := 90.0
const ABOUT_Y := 110.0
const FIRST_LINE_Y := 135.0
const LINE_STEP := 20.0
const FIRST_ROW_Y := 275.0
const SIDE := 60.0            # px from the field's sides to the lines
const CLEAR := Color("a8ffb0")
const LOST := Color("ff6f6f")

var title := ""
var about := ""         # under the title
var color := MenuList.TEXT
var record: RunRecord   # null = nothing was played
var list := MenuList.new()

func _init() -> void:
	visible = false
	list.top = FIRST_ROW_Y
	list.visible = false
	add_child(list)

func open(p_title: String, p_color: Color, p_record: RunRecord, p_about := "") -> void:
	title = p_title
	color = p_color
	record = p_record
	about = p_about
	visible = true
	queue_redraw()

# The lines: [what, how much]
func lines() -> Array:
	if record == null:
		return []
	var shown := [
		["Score", GameScreen.with_commas(record.score)],
		["Cards captured", "%d / %d" % [record.count_captured(), record.cards.size()]],
		["Lives lost", str(record.lives_lost)],
		["Bombs used", str(record.bombs)],
		["Graze", GameScreen.with_commas(record.graze)],
	]
	if record.continues > 0:
		shown.append(["Continues", str(record.continues)])
	return shown

func _draw() -> void:
	var width := float(ScreenLayout.FIELD_SIZE.x)
	draw_rect(Rect2(Vector2.ZERO, Vector2(ScreenLayout.FIELD_SIZE)), SHADE)
	MenuList.draw_centered(self, title, TITLE_Y, UiFont.HUGE, color)
	MenuList.draw_centered(self, about, ABOUT_Y, UiFont.SMALL, MenuList.TEXT)
	var y := FIRST_LINE_Y
	for line in lines():
		MenuList.draw_line_at(self, line[0], SIDE, y, UiFont.SMALL, MenuList.TEXT)
		MenuList.draw_line_at(self, line[1], width - SIDE - MenuList.text_width(line[1], UiFont.SMALL), y, UiFont.SMALL, MenuList.TEXT)
		y += LINE_STEP
