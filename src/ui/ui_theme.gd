class_name UiTheme
## One place for the front end's look: palette, fonts and the shared Theme
## every menu and the HUD use.

const INK := Color(0.96, 0.94, 0.9)
const DIM := Color(0.96, 0.94, 0.9, 0.55)
const ACCENT := Color("e8b83a")
const DANGER := Color("d4483b")
const HEALTH := Color("6fa85a")
const PANEL := Color(0.06, 0.07, 0.08, 0.72)

const FONT_BOLD := "res://assets/third_party/fonts/barlow_condensed_bold.ttf"
const FONT_REGULAR := "res://assets/third_party/fonts/barlow_condensed_semibold.ttf"
## The wordmark face; too stylized for body text ($ reads as S).
const FONT_DISPLAY := "res://assets/third_party/fonts/kenney_future.ttf"

static var _theme: Theme
static var _fonts := {}


static func font(bold := true) -> Font:
	return _font(FONT_BOLD if bold else FONT_REGULAR)


static func display_font() -> Font:
	return _font(FONT_DISPLAY)


static func _font(p: String) -> Font:
	if not _fonts.has(p):
		_fonts[p] = load(p) if ResourceLoader.exists(p) else ThemeDB.fallback_font
	return _fonts[p]


static func box(color: Color, radius := 6, margin := Vector4(14, 8, 14, 10)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin.x
	sb.content_margin_top = margin.y
	sb.content_margin_right = margin.z
	sb.content_margin_bottom = margin.w
	return sb


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(false)
	t.default_font_size = 22
	t.set_color("font_color", "Label", INK)
	t.set_constant("outline_size", "Label", 0)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 8, Vector4(28, 24, 28, 24)))

	var normal := box(Color(1, 1, 1, 0.04), 4, Vector4(20, 10, 20, 10))
	var focus := box(ACCENT, 4, Vector4(20, 10, 20, 10))
	var hover := box(Color(1, 1, 1, 0.12), 4, Vector4(20, 10, 20, 10))
	var disabled := box(Color(1, 1, 1, 0.0), 4, Vector4(20, 10, 20, 10))
	for kind in ["Button", "CheckButton", "OptionButton"]:
		t.set_stylebox("normal", kind, normal)
		t.set_stylebox("hover", kind, hover)
		t.set_stylebox("pressed", kind, focus)
		t.set_stylebox("hover_pressed", kind, focus)
		t.set_stylebox("focus", kind, focus)
		t.set_stylebox("disabled", kind, disabled)
		t.set_font("font", kind, font(true))
		t.set_font_size("font_size", kind, 26)
		t.set_color("font_color", kind, INK)
		t.set_color("font_hover_color", kind, INK)
		t.set_color("font_focus_color", kind, Color(0.08, 0.08, 0.09))
		t.set_color("font_pressed_color", kind, Color(0.08, 0.08, 0.09))
		t.set_color("font_hover_pressed_color", kind, Color(0.08, 0.08, 0.09))
		t.set_color("font_disabled_color", kind, Color(INK, 0.3))
	t.set_constant("h_separation", "Button", 12)

	var track := box(Color(1, 1, 1, 0.15), 3, Vector4(0, 3, 0, 3))
	var fill := box(ACCENT, 3, Vector4(0, 3, 0, 3))
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	for y in 18:
		for x in 18:
			var d := Vector2(x - 8.5, y - 8.5).length()
			knob.set_pixel(x, y, Color(INK, clampf(8.5 - d, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(knob)
	t.set_icon("grabber", "HSlider", tex)
	t.set_icon("grabber_highlight", "HSlider", tex)
	t.set_stylebox("focus", "HSlider", box(Color(ACCENT, 0.0), 4))
	_theme = t
	return t


## A label in the display font with a dark outline, readable over the 3D scene.
static func label(text: String, size: int, color := INK, bold := true, outline := 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
