extends Control

signal fire
signal look(rel: Vector2)
signal zoom(k: float)

var move := Vector2.ZERO
var stick_id := -1
var looks := {}
var reload := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func u() -> float:
	return size.y / 720.0

func joy() -> Vector2:
	return Vector2(190 * u(), size.y - 190 * u())

func btn() -> Vector2:
	return size - Vector2(170, 170) * u()

func drag_stick(p: Vector2) -> void:
	move = ((p - joy()) / (110.0 * u())).limit_length(1.0)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.distance_to(btn()) < 110 * u():
				if reload <= 0.0:
					reload = 1.5
					fire.emit()
			elif e.position.x < size.x * 0.4 and stick_id < 0:
				stick_id = e.index
				drag_stick(e.position)
			else:
				looks[e.index] = e.position
		else:
			if e.index == stick_id:
				stick_id = -1
				move = Vector2.ZERO
			looks.erase(e.index)
	elif e is InputEventScreenDrag:
		if e.index == stick_id:
			drag_stick(e.position)
		elif e.index in looks:
			if looks.size() == 2:
				var a: Array = looks.values()
				var before: float = a[0].distance_to(a[1])
				looks[e.index] = e.position
				a = looks.values()
				zoom.emit(before / maxf(a[0].distance_to(a[1]), 1.0))
			else:
				looks[e.index] = e.position
				look.emit(e.relative)

func _process(delta: float) -> void:
	reload = maxf(reload - delta, 0.0)
	queue_redraw()

func _draw() -> void:
	var k := u()
	draw_circle(joy(), 110 * k, Color(0, 0, 0, 0.3))
	draw_circle(joy() + move * 110 * k, 50 * k, Color(1, 1, 1, 0.65))
	draw_circle(btn(), 90 * k, Color(0.85, 0.15, 0.08, 0.8 if reload <= 0.0 else 0.3))
	draw_arc(btn(), 100 * k, -PI / 2, -PI / 2 + TAU * (1.0 - reload / 1.5), 48, Color.WHITE, 6 * k)
