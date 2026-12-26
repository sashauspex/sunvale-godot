extends Control

## Compact 36-month City Trends chart (Population & Treasury sparklines)
## rendered in the approved muted realistic sunset palette.

var _history: Array = []


func set_history(history: Array) -> void:
	_history = history.duplicate()
	queue_redraw()


static func normalize_series_value(val: float, min_v: float, max_v: float) -> float:
	if max_v - min_v < 0.0001:
		return 0.5
	return clampf((val - min_v) / (max_v - min_v), 0.0, 1.0)


func _draw() -> void:
	var sz: Vector2 = size
	if sz.x < 16.0 or sz.y < 16.0:
		return

	# Subtle dark background & grid lines
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.07, 0.08, 0.72), true)
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.85, 0.78, 0.68, 0.22), false, 1.0)
	for frac in [0.25, 0.5, 0.75]:
		var gy: float = sz.y * float(frac)
		draw_line(Vector2(0.0, gy), Vector2(sz.x, gy), Color(0.85, 0.78, 0.68, 0.10), 1.0)

	var n: int = _history.size()
	if n < 2:
		return

	var pad_x: float = 6.0
	var pad_y: float = 6.0
	var inner_w: float = maxf(1.0, sz.x - pad_x * 2.0)
	var inner_h: float = maxf(1.0, sz.y - pad_y * 2.0)

	var min_pop: float = INF
	var max_pop: float = -INF
	var min_funds: float = INF
	var max_funds: float = -INF
	for entry in _history:
		var d: Dictionary = entry
		var p: float = float(d.get("population", 0))
		var f: float = float(d.get("funds", 0))
		min_pop = minf(min_pop, p)
		max_pop = maxf(max_pop, p)
		min_funds = minf(min_funds, f)
		max_funds = maxf(max_funds, f)

	var pop_pts := PackedVector2Array()
	var funds_pts := PackedVector2Array()
	var happy_pts := PackedVector2Array()
	for i in range(n):
		var d2: Dictionary = _history[i]
		var px: float = pad_x + inner_w * (float(i) / float(n - 1))
		var norm_p: float = normalize_series_value(float(d2.get("population", 0)), min_pop, max_pop)
		var norm_f: float = normalize_series_value(float(d2.get("funds", 0)), min_funds, max_funds)
		var norm_h: float = clampf(float(d2.get("happiness", 70)) / 100.0, 0.0, 1.0)
		pop_pts.append(Vector2(px, pad_y + inner_h * (1.0 - norm_p)))
		funds_pts.append(Vector2(px, pad_y + inner_h * (1.0 - norm_f)))
		happy_pts.append(Vector2(px, pad_y + inner_h * (1.0 - norm_h)))

	# Muted terracotta for Happiness (0..100%), gold for Treasury, sage green for Population
	draw_polyline(happy_pts, Color("#d98c72"), 1.6, true)
	draw_polyline(funds_pts, Color("#e6c989"), 2.0, true)
	draw_polyline(pop_pts, Color("#88bf8e"), 2.0, true)
