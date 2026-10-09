class_name Front
extends Node
## The game's entry: boots the world paused behind the title screen, so New
## game is instant and the title shows the real city. Quit to title rebuilds
## the world fresh and pauses it again.

const SCENE := "res://src/ui/front.tscn"
const WORLD := "res://scenes/main.tscn"

var world: World
var menu: Menu
var _layer: CanvasLayer


func _ready() -> void:
	add_to_group("front")
	process_mode = Node.PROCESS_MODE_ALWAYS
	world = (load(WORLD) as PackedScene).instantiate()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	show_title()


## From anywhere in game: back to the title, starting the front end if the
## world was launched on its own.
static func to_title(tree: SceneTree) -> void:
	var f: Front = tree.get_first_node_in_group("front")
	if f:
		f.quit_to_title()
	else:
		tree.paused = false
		tree.change_scene_to_file(SCENE)


func on_title() -> bool:
	return menu != null


func show_title() -> void:
	get_tree().paused = true
	world.hud.visible = false
	menu = Menu.new()
	menu.dim = false
	_layer.add_child(menu)
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.02, 0.03, 0.92))
	grad.set_color(1, Color(0.02, 0.02, 0.03, 0.15))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	shade.texture = tex
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(shade)
	var mark := UiTheme.label("FAULTLINE", 132, UiTheme.INK, true, 0)
	mark.add_theme_font_override("font", UiTheme.display_font())
	mark.position = Vector2(96, 120)
	menu.add_child(mark)
	var crack := Line2D.new()
	crack.points = PackedVector2Array([Vector2(90, 262), Vector2(300, 250), Vector2(330, 268), Vector2(560, 254), Vector2(600, 266), Vector2(820, 252), Vector2(850, 262), Vector2(1000, 256)])
	crack.width = 5.0
	crack.default_color = UiTheme.DANGER
	menu.add_child(crack)
	var tag := UiTheme.label("Every crime has a witness.", 26, UiTheme.DIM, false, 0)
	tag.position = Vector2(100, 282)
	menu.add_child(tag)
	var has_save := FileAccess.file_exists(SaveSystem.path_for("quick"))
	var page := menu.push("", [
		{"label": "Continue", "press": continue_game, "enabled": has_save},
		{"label": "New game", "press": new_game},
		{"label": "Settings", "press": menu.push_settings},
		{"label": "Quit", "press": func(): get_tree().quit()},
	])
	page.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	page.position = Vector2(72, 330)
	page.get_child(0).add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func new_game() -> void:
	_close_title()


func continue_game() -> void:
	_close_title()
	await SaveSystem.load_slot("quick")


func quit_to_title() -> void:
	get_tree().paused = false
	await world.rebuild(world.world_seed)
	show_title()


func _close_title() -> void:
	menu.queue_free()
	menu = null
	world.hud.visible = true
	get_tree().paused = false
