extends Node2D

var t := 0.0

func _process(delta):
	t += delta
	queue_redraw()

func house(x, y, roof):
	draw_rect(Rect2(x, y, 70, 55), Color(1, 0.96, 0.88))
	draw_colored_polygon(PackedVector2Array([Vector2(x-6,y), Vector2(x+35,y-34), Vector2(x+76,y)]), roof)
	for i in range(3):
		draw_rect(Rect2(x+10+i*22, y+16, 12, 16), Color(1, 0.82, 0.35))

func tree(x, y, pink):
	draw_rect(Rect2(x-3, y, 6, 22), Color(0.42, 0.26, 0.14))
	var c = Color(1, 0.62, 0.78) if pink else Color(0.13, 0.55, 0.25)
	draw_circle(Vector2(x, y-8), 24, c)
	draw_circle(Vector2(x-16, y+2), 16, c.lightened(0.12))
	draw_circle(Vector2(x+16, y+2), 16, c.darkened(0.08))

func _draw():
	# sunset sky
	for i in range(36):
		var f = float(i) / 36.0
		draw_rect(Rect2(0, i*8, 1280, 8), Color(1, 0.62+0.3*f, 0.45+0.35*f))
	draw_circle(Vector2(1120, 110), 52, Color(1, 0.9, 0.55))
	# grass
	draw_rect(Rect2(0, 280, 1280, 440), Color(0.25, 0.72, 0.32))
	draw_rect(Rect2(0, 280, 1280, 26), Color(0.38, 0.82, 0.38))
	# turquoise river
	var pts = PackedVector2Array()
	for i in range(33):
		pts.append(Vector2(i*40, 585 + sin(i*0.7 + t*1.4)*10))
	for i in range(32, -1, -1):
		pts.append(Vector2(i*40, 665 + sin(i*0.7 + t*1.4)*10))
	draw_colored_polygon(pts, Color(0.1, 0.75, 0.82))
	# road
	draw_rect(Rect2(0, 470, 1280, 54), Color(0.32, 0.33, 0.38))
	for i in range(16):
		draw_rect(Rect2(i*84+12, 493, 38, 6), Color(1,1,1))
	# clinic
	draw_rect(Rect2(545, 330, 150, 110), Color(1,1,1))
	draw_rect(Rect2(535, 318, 170, 18), Color(0.2, 0.45, 0.8))
	draw_rect(Rect2(605, 350, 30, 70), Color(0.9, 0.15, 0.2))
	draw_rect(Rect2(585, 370, 70, 30), Color(0.9, 0.15, 0.2))
	# houses colorful roofs
	house(90, 390, Color(0.9, 0.25, 0.18))
	house(250, 370, Color(0.2, 0.45, 0.9))
	house(390, 405, Color(0.62, 0.3, 0.85))
	house(790, 385, Color(0.1, 0.72, 0.72))
	house(950, 365, Color(0.95, 0.55, 0.15))
	house(1100, 400, Color(0.9, 0.25, 0.45))
	# trees
	tree(60, 350, false); tree(210, 455, true); tree(500, 360, true)
	tree(740, 450, true); tree(1080, 340, false); tree(1220, 460, true)
	# wind turbines
	for bx in [170, 1030]:
		draw_line(Vector2(bx, 300), Vector2(bx, 170), Color(1,1,1), 7)
		for k in range(3):
			var a = t*1.6 + k*TAU/3.0
			draw_line(Vector2(bx, 170), Vector2(bx+cos(a)*62, 170+sin(a)*62), Color(1,1,1), 6)
	# title
	draw_string(ThemeDB.fallback_font, Vector2(36, 64), "Sunvale на Godot — тест экспорта", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1,1,1))
	draw_string(ThemeDB.fallback_font, Vector2(36, 102), "Собрано без установки на компьютере владельца", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.95, 0.85))
