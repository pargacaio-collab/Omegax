class_name HudStyle
extends RefCounted
## Estilo visual unificado do HUD 0.1.7 REBIRTH: vidro escuro translúcido,
## cantos arredondados, bordas finas e um único acento de cor.

const GLASS := Color(0.035, 0.045, 0.07, 0.46)
const GLASS_STRONG := Color(0.03, 0.04, 0.065, 0.68)
const EDGE := Color(1, 1, 1, 0.14)
const ACCENT := Color(1.0, 0.82, 0.28)
const ACTIVE := Color(0.33, 0.66, 1.0)
const DANGER := Color(1.0, 0.33, 0.30)
const HEALTH := Color(0.46, 0.93, 0.52)
const SHIELD := Color("A335EE")
const TEXT := Color(1, 1, 1, 0.94)
const TEXT_DIM := Color(1, 1, 1, 0.62)

static var _cache := {}


static func box(fill: Color, radius: float, border: Color = Color(0, 0, 0, 0), border_width: int = 0) -> StyleBoxFlat:
	var key := "%s|%d|%s|%d" % [fill.to_html(), roundi(radius), border.to_html(), border_width]
	if _cache.has(key):
		return _cache[key]
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(roundi(radius))
	style.corner_detail = 6
	style.anti_aliasing = true
	if border_width > 0:
		style.border_color = border
		style.set_border_width_all(border_width)
	if _cache.size() > 256:
		_cache.clear()
	_cache[key] = style
	return style


## Painel de vidro arredondado desenhado direto num CanvasItem.
static func panel(item: CanvasItem, rect: Rect2, fill: Color = GLASS, radius: float = -1, border: Color = EDGE, border_width: int = 1) -> void:
	if rect.size.x <= 1 or rect.size.y <= 1:
		return
	var r := minf(rect.size.y * 0.5, 12.0) if radius < 0 else minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	item.draw_style_box(box(fill, r, border, border_width), rect)


static func pill(item: CanvasItem, rect: Rect2, fill: Color = GLASS, border: Color = EDGE) -> void:
	panel(item, rect, fill, rect.size.y * 0.5, border, 1)


static func fade(color: Color, opacity: float) -> Color:
	return Color(color, color.a * opacity)


static func text_centered(item: CanvasItem, font: Font, center: Vector2, caption: String, font_size: int, color: Color, max_width: float = -1) -> void:
	var size := font_size
	if max_width > 0:
		while size > 8 and font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
			size -= 1
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := center + Vector2(-width * 0.5, size * 0.36)
	item.draw_string(font, baseline + Vector2(0, 1), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, color.a * 0.45))
	item.draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Barra fina com trilho translúcido (vida/escudo).
static func bar_styles(fill: Color) -> Array:
	return [box(Color(1, 1, 1, 0.10), 3), box(fill, 3)]
