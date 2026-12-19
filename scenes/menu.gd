extends Node2D

# The first scene: choose what to run. Up / down to choose, shoot (Z) or Enter
# to start. Drawn over the screen art (ScreenLayout.FRAME), like the other
# scenes, the menu itself where the field goes.

# [what it's called, its scene, a line about it]
const CHOICES := [
	["Stage player", "res://scenes/stage_player.tscn", "Plays the stage set by stage_path (stage_player)"],
	["Spell test", "res://scenes/spell_test.tscn", "Plays the cards of ecl/cards, F1 for its keys"],
]
const TITLE := "IR5F_STG"
const HINT := "Up/Down: choose    Z: start"

# Places, px from the field's top (baselines)
const TITLE_Y := 150.0
const FIRST_CHOICE_Y := 240.0
const CHOICE_STEP := 40.0   # px from a choice to the next one
const ABOUT_Y := 340.0      # the line about the chosen one
const HINT_Y := 420.0
const MARKER := "> "        # before the chosen one

const SHADE := Color(0, 0, 0, 0.35)   # over the field's part of the art, so the text reads
const TEXT := Color("f4e8ff")
const CHOSEN := Color("fff2c0")
const DIM := Color(0.75, 0.7, 0.85)
const OUTLINE := 4   # px of black around the text

var chosen := 0
var page: Node2D   # the menu, on the field's rectangle

# Makes the menu
func _ready() -> void:
	var frame_art := Sprite2D.new()
	frame_art.centered = false
	frame_art.texture = load(ScreenLayout.FRAME)
	frame_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # painted art: smooth when scaled
	add_child(frame_art)
	page = Node2D.new()
	page.position = ScreenLayout.field_rect().position
	page.draw.connect(draw_page)
	add_child(page)

# Reads the keys
func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("p1_up"):
		choose(chosen - 1)
	elif Input.is_action_just_pressed("p1_down"):
		choose(chosen + 1)
	elif Input.is_action_just_pressed("p1_shoot") or Input.is_action_just_pressed("ui_accept"):
		start_chosen()

# Moves the choice, around from the last one to the first
func choose(index: int) -> void:
	chosen = posmod(index, CHOICES.size())
	page.queue_redraw()

# Runs the chosen scene
func start_chosen() -> void:
	get_tree().change_scene_to_file(CHOICES[chosen][1])

# Draws the menu
func draw_page() -> void:
	var width := float(ScreenLayout.FIELD_SIZE.x)
	page.draw_rect(Rect2(Vector2.ZERO, Vector2(ScreenLayout.FIELD_SIZE)), SHADE)
	draw_centered(TITLE, TITLE_Y, UiFont.HUGE, TEXT, width)
	for k in CHOICES.size():
		var is_chosen := k == chosen
		var text: String = (MARKER if is_chosen else "") + CHOICES[k][0]
		draw_centered(text, FIRST_CHOICE_Y + k * CHOICE_STEP, UiFont.LARGE, CHOSEN if is_chosen else DIM, width)
	draw_centered(CHOICES[chosen][2], ABOUT_Y, UiFont.SMALL, TEXT, width)
	draw_centered(HINT, HINT_Y, UiFont.SMALL, DIM, width)

# Draws a line of text centered across the field, outlined
func draw_centered(text: String, y: float, size: int, color: Color, width: float) -> void:
	var font := UiFont.font()
	var x := (width - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) / 2.0
	page.draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE, Color.BLACK)
	page.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
