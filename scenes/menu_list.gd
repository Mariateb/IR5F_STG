extends Node2D
class_name MenuList

# A list to choose from: up / down to choose, shoot (Z) or Enter to pick, bomb
# (X) or Esc to go back. It draws its rows across the field, and scrolls if
# they don't all fit. Whoever shows it calls read_keys() each frame, and does
# what was pressed:
#
#   list.show_rows(names.size(), func(k): return [names[k], ""])
#   ...
#   if list.read_keys() == MenuList.Pressed.PICK: start(names[list.chosen])

enum Pressed { NOTHING, PICK, BACK, LEFT, RIGHT }

const MORE := "..."          # above or below the list: it goes on
const MARKER := "> "        # before the chosen one
const TEXT := Color("f4e8ff")
const CHOSEN := Color("fff2c0")
const DIM := Color(0.75, 0.7, 0.85)
const OUTLINE := 4   # px of black around the text

var top := 120.0      # px, the first row (its baseline)
var step := 28.0      # px from a row to the next one
var shown := 9        # how many rows at once
var side := 14.0      # px from the field's sides, for a row in two parts

var count := 0
var chosen := 0
var row := Callable()   # row(k) -> [text, value]: in two parts, on both sides, if there's a value

# Shows other rows
func show_rows(p_count: int, p_row: Callable, at := 0) -> void:
	count = p_count
	row = p_row
	choose(at)

# Chooses a row, around from the last one to the first
func choose(index: int) -> void:
	chosen = posmod(index, maxi(count, 1))
	queue_redraw()

# What was just pressed. Up and down are done here
func read_keys() -> Pressed:
	if Input.is_action_just_pressed("p1_up"):
		choose(chosen - 1)
	elif Input.is_action_just_pressed("p1_down"):
		choose(chosen + 1)
	elif Input.is_action_just_pressed("p1_shoot"):
		return Pressed.PICK
	elif Input.is_action_just_pressed("p1_bomb"):
		return Pressed.BACK
	elif Input.is_action_just_pressed("ui_accept"):   # after: the player may have put a bomb on Space
		return Pressed.PICK
	elif Input.is_action_just_pressed("ui_cancel"):
		return Pressed.BACK
	elif Input.is_action_just_pressed("p1_left"):
		return Pressed.LEFT
	elif Input.is_action_just_pressed("p1_right"):
		return Pressed.RIGHT
	return Pressed.NOTHING

# Draws the rows, the chosen one kept in the middle when it scrolls
@warning_ignore("integer_division")
func _draw() -> void:
	var width := float(ScreenLayout.FIELD_SIZE.x)
	var first := clampi(chosen - shown / 2, 0, maxi(count - shown, 0))
	var last := mini(first + shown, count)
	for k in range(first, last):
		var parts: Array = row.call(k)
		var text: String = (MARKER if k == chosen else "") + parts[0]
		var color := CHOSEN if k == chosen else DIM
		var y := top + (k - first) * step
		if parts[1] == "":
			draw_centered(self, text, y, UiFont.LARGE, color)
			continue
		draw_line_at(self, text, side, y, UiFont.SMALL, color)
		draw_line_at(self, parts[1], width - side - text_width(parts[1], UiFont.SMALL), y, UiFont.SMALL, color)
	if first > 0:
		draw_centered(self, MORE, top - step, UiFont.SMALL, DIM)
	if last < count:
		draw_centered(self, MORE, top + shown * step - UiFont.SMALL, UiFont.SMALL, DIM)

# Draws a line of text centered across the field, outlined
static func draw_centered(item: CanvasItem, text: String, y: float, size: int, color: Color) -> void:
	var width := float(ScreenLayout.FIELD_SIZE.x)
	if text_width(text, size) > width:
		size = UiFont.SMALL   # too long for the field
	draw_line_at(item, text, (width - text_width(text, size)) / 2.0, y, size, color)

static func text_width(text: String, size: int) -> float:
	return UiFont.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

# Draws a line of text from x, outlined
static func draw_line_at(item: CanvasItem, text: String, x: float, y: float, size: int, color: Color) -> void:
	var font := UiFont.font()
	item.draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE, Color.BLACK)
	item.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

# The start of a text that's too long
static func cut(text: String, letters: int) -> String:
	return text if text.length() <= letters else text.left(letters - MORE.length()) + MORE
