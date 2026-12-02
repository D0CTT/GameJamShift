extends Control
## Deliberately stylized silver-ornament reflection; no real-time mirrors needed.
## Left half: green elf; right half: skull with a burning eye.

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	var midpoint := size * 0.5
	var scale_factor: float = minf(size.x / 680.0, size.y / 500.0)
	var r: float = 166.0 * scale_factor
	var center := midpoint + Vector2(0, -6.0 * scale_factor)
	var black := Color(0.008, 0.015, 0.025, 0.97)
	draw_rect(Rect2(Vector2.ZERO, size), black)
	# Ornament frame: dark steel with rim and snowy scratches.
	draw_circle(center + Vector2(4, 9) * scale_factor, r * 1.08, Color(0.12, 0.17, 0.24))
	draw_circle(center, r * 1.05, Color(0.75, 0.82, 0.93, 0.96))
	draw_circle(center, r * 0.96, Color(0.045, 0.067, 0.085))
	var a := r * 0.66
	var b := r * 0.83
	# Elf profile (left); an intentionally polygonal reflection.
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-b * 0.66, -b * 0.62), center + Vector2(-b * 0.28, -b * 0.93),
		center + Vector2(0, -b * 0.85), center + Vector2(0, b * 0.80),
		center + Vector2(-b * 0.40, b * 0.72), center + Vector2(-b * 0.74, b * 0.21),
		center + Vector2(-b * 1.00, -b * 0.17)
	]), Color(0.27, 0.56, 0.34))
	# Pointed elf ear.
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-b * 0.65, -b * 0.16), center + Vector2(-b * 1.04, -b * 0.42),
		center + Vector2(-b * 0.79, b * 0.16)
	]), Color(0.42, 0.72, 0.43))
	# Bone profile (right).
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -b * 0.88), center + Vector2(b * 0.62, -b * 0.69),
		center + Vector2(b * 0.87, -b * 0.21), center + Vector2(b * 0.68, b * 0.44),
		center + Vector2(b * 0.43, b * 0.75), center + Vector2(0, b * 0.79)
	]), Color(0.84, 0.86, 0.78))
	# Sharp cheekbone, skull nose and broken jaw.
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(b * 0.04, b * 0.20), center + Vector2(b * 0.23, b * 0.12),
		center + Vector2(b * 0.14, b * 0.43)
	]), Color(0.10, 0.10, 0.11))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(b * 0.22, b * 0.40), center + Vector2(b * 0.78, b * 0.36),
		center + Vector2(b * 0.52, b * 0.65)
	]), Color(0.49, 0.53, 0.50))
	for i in range(4):
		var xx: float = b * (0.12 + float(i) * 0.11)
		draw_line(center + Vector2(xx, b * 0.53), center + Vector2(xx + b * 0.025, b * 0.71), Color(0.18, 0.17, 0.19), 2.0 * scale_factor)
	# Two very different eyes, only one of them burns.
	draw_circle(center + Vector2(-b * 0.36, -b * 0.15), b * 0.13, Color(0.07, 0.16, 0.11))
	draw_circle(center + Vector2(-b * 0.35, -b * 0.16), b * 0.055, Color(1.0, 0.88, 0.48))
	var eye_position := center + Vector2(b * 0.38, -b * 0.15)
	draw_circle(eye_position, b * 0.20, Color(0.07, 0.06, 0.08))
	var pulse: float = 0.70 + 0.30 * sin(Time.get_ticks_msec() * 0.018)
	draw_circle(eye_position, b * 0.10, Color(1.0, 0.15, 0.035, pulse))
	draw_circle(eye_position, b * 0.047, Color(1.0, 0.84, 0.35))
	for index in range(4):
		var offset: float = float(index) * b * 0.055
		draw_colored_polygon(PackedVector2Array([
			eye_position + Vector2(-b * 0.14 + offset, -b * 0.03),
			eye_position + Vector2(-b * 0.10 + offset, -b * (0.23 + pulse * 0.10)),
			eye_position + Vector2(-b * 0.045 + offset, -b * 0.03)
		]), Color(1.0, 0.15 + float(index) * 0.15, 0.04, 0.83))
	# The asymmetry and visible split must remain obvious at PSX resolution.
	draw_line(center + Vector2(0, -b * 0.81), center + Vector2(0, b * 0.79), Color(0.09, 0.11, 0.12, 0.88), 4.0 * scale_factor)
	draw_arc(center, r * 1.015, 0.0, TAU, 56, Color(0.90, 0.95, 1.0, 0.90), 3.2 * scale_factor)
	draw_arc(center + Vector2(-0.02 * r, -0.02 * r), r * 0.88, PI * 1.15, PI * 1.50, 16, Color(0.95, 0.99, 1.0, 0.53), 6.0 * scale_factor)
