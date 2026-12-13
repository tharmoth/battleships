## The neon look for every menu, built in code (no theme resource files).
class_name UiTheme
extends RefCounted

const ACCENT := Color(0.3, 0.9, 1.0)
const PANEL := Color(0.03, 0.05, 0.09, 0.92)
const TEXT := Color(0.85, 0.93, 1.0)
const MUTED := Color(0.55, 0.62, 0.72)
const GOLD := Color(1.0, 0.85, 0.35)
const BAD := Color(1.0, 0.4, 0.35)


static func box(bg: Color, border: Color, width := 1, radius := 3, pad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_stylebox("panel", "Panel", box(PANEL, Color(ACCENT, 0.35)))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, Color(ACCENT, 0.35), 1, 3, 12))
	t.set_stylebox("normal", "Button", box(Color(0.06, 0.1, 0.16), Color(ACCENT, 0.45), 1, 3, 8))
	t.set_stylebox("hover", "Button", box(Color(0.09, 0.17, 0.25), ACCENT, 1, 3, 8))
	t.set_stylebox("pressed", "Button", box(Color(0.15, 0.3, 0.4), ACCENT, 2, 3, 8))
	t.set_stylebox("disabled", "Button", box(Color(0.04, 0.05, 0.07), Color(MUTED, 0.25), 1, 3, 8))
	t.set_stylebox("focus", "Button", box(Color(0.3, 0.9, 1.0, 0.08), Color(1.0, 0.85, 0.35), 3, 3, 8))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("normal", "LineEdit", box(Color(0.02, 0.04, 0.07), Color(ACCENT, 0.4), 1, 3, 6))
	t.set_stylebox("focus", "LineEdit", box(Color(0.02, 0.04, 0.07), ACCENT, 1, 3, 6))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.02, 0.04, 0.08, 0.96), ACCENT, 1, 3, 8))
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
