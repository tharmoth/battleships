## The look for every menu, built in code (no theme resource files): a worn ship's
## terminal. Monospace type, square-cornered panels, amber readouts and teal accents
## on near-black.
class_name UiTheme
extends RefCounted

const ACCENT := Color(0.96, 0.67, 0.27)
const TEAL := Color(0.45, 0.8, 0.78)
const PANEL := Color(0.035, 0.036, 0.04, 0.92)
const TEXT := Color(0.88, 0.86, 0.8)
const MUTED := Color(0.56, 0.55, 0.5)
const GOLD := Color(1.0, 0.82, 0.36)
const BAD := Color(0.95, 0.33, 0.25)

static var _font: Font = null
static var _bold: Font = null


## JetBrains Mono, pulled in a touch so it fits where the old proportional face did.
static func font() -> Font:
	if _font == null:
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/JetBrainsMono-Regular.ttf")
		f.spacing_glyph = -1
		_font = f
	return _font


static func bold() -> Font:
	if _bold == null:
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/JetBrainsMono-Bold.ttf")
		f.spacing_glyph = -1
		_bold = f
	return _bold


static func box(bg: Color, border: Color, width := 1, radius := 0, pad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = false
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	t.set_stylebox("panel", "Panel", box(PANEL, Color(ACCENT, 0.3)))
	var pc := box(PANEL, Color(ACCENT, 0.3), 1, 0, 12)
	pc.border_width_top = 2
	t.set_stylebox("panel", "PanelContainer", pc)
	t.set_stylebox("normal", "Button", box(Color(0.07, 0.07, 0.075), Color(ACCENT, 0.32), 1, 0, 8))
	t.set_stylebox("hover", "Button", box(Color(0.15, 0.11, 0.06), ACCENT, 1, 0, 8))
	t.set_stylebox("pressed", "Button", box(Color(0.3, 0.2, 0.08), ACCENT, 2, 0, 8))
	t.set_stylebox("disabled", "Button", box(Color(0.045, 0.045, 0.05), Color(MUTED, 0.2), 1, 0, 8))
	t.set_stylebox("focus", "Button", box(Color(ACCENT, 0.06), TEAL, 2, 0, 8))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.92, 0.78))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("bold_font", "RichTextLabel", bold())
	t.set_font("normal_font", "RichTextLabel", font())
	t.set_stylebox("normal", "LineEdit", box(Color(0.02, 0.02, 0.025), Color(ACCENT, 0.35), 1, 0, 6))
	t.set_stylebox("focus", "LineEdit", box(Color(0.02, 0.02, 0.025), ACCENT, 1, 0, 6))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.03, 0.03, 0.035, 0.96), ACCENT, 1, 0, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	return t


static func label(text: String, size := 16, col := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


static func button(text: String, cb: Callable, size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	return b
