class_name WantedStars
extends Control
## Wanted level as drawn stars. A change flashes the row: stars gained pop
## in white then settle gold, stars lost blink out red. Empty slots stay
## faint so the ceiling reads at a glance; hidden entirely at zero.

const SLOTS := 3
const STAR := 17.0
const GAP := 6.0

var level := 0
var flash := 0.0
var _rising := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SLOTS * (STAR * 2 + GAP), STAR * 2 + 4)


func set_level(l: int) -> void:
	if l == level:
		return
	_rising = l > level
	level = l
	flash = 1.6
	var slots := maxi(SLOTS, level)
	custom_minimum_size.x = slots * (STAR * 2 + GAP)


func _process(delta: float) -> void:
	flash = maxf(flash - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if level == 0 and flash <= 0.0:
		return
	var slots := maxi(SLOTS, level)
	var blink := flash > 0.0 and fmod(flash, 0.25) < 0.125
	for i in slots:
		var c := Vector2(size.x - (slots - i - 0.5) * (STAR * 2 + GAP), size.y / 2.0)
		var filled := i < level
		var s := STAR
		var col := Color(0.96, 0.94, 0.9, 0.18)
		if filled:
			col = UiTheme.ACCENT
			if flash > 0.0 and _rising:
				s *= 1.0 + 0.35 * clampf(flash - 0.6, 0.0, 1.0)
				col = Color.WHITE if blink else UiTheme.ACCENT
		elif flash > 0.0 and not _rising and blink:
			col = UiTheme.DANGER
		_star(c, s + 2.5, Color(0, 0, 0, 0.75))
		_star(c, s, col)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + k * PI / 5.0
		pts.append(c + Vector2.from_angle(a) * (r if k % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)
