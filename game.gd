extends "res://main.gd"

const Net = preload("res://net.gd")
const SPAWNS = [Vector3(0, 0, 0), Vector3(60, 0, 0), Vector3(-60, 0, 0), Vector3(0, 0, 60), Vector3(0, 0, -60), Vector3(95, 0, 0), Vector3(0, 0, 95)]
var net := Net.new()
var my_id := 1000 + randi() % 1000000
var foes := {}
var still: MultiMesh
var hp := 100
var kills := 0
var deaths := 0
var playing := false
var send_t := 0.0
var ui := Control.new()
const War = preload("res://war.gd")
var war := War.new()
var dust: CPUParticles3D
var hurt_a := 0.0
var loading := false
var last_turret := 0.0

func _ready() -> void:
	super()
	add_child(war)
	dust = war.smoke(tank, Vector3(-3.3, 0.3, 0), 30, 1.1, 0.9, Color(0.45, 0.36, 0.24, 0.5))
	still = tracks.duplicate()
	graphics()
	add_child(net)
	net.got.connect(on_msg)
	build_ui()

func graphics() -> void:
	for c in get_children():
		if c is WorldEnvironment:
			var e: Environment = c.environment
			e.glow_enabled = true
			e.fog_light_color = Color(0.72, 0.65, 0.57)
			e.fog_density = 0.006
			e.glow_intensity = 0.6
			e.adjustment_enabled = true
			e.adjustment_saturation = 1.18
			e.adjustment_contrast = 1.08
			var s: ProceduralSkyMaterial = e.sky.sky_material
			s.sky_top_color = Color(0.2, 0.38, 0.7)
			s.sky_horizon_color = Color(0.86, 0.71, 0.54)
			s.ground_horizon_color = s.sky_horizon_color
		elif c is DirectionalLight3D:
			c.light_color = Color(1.0, 0.83, 0.62)
			c.rotation_degrees = Vector3(-30, 40, 0)
			c.shadow_blur = 1.5

func boom(pos: Vector3, r: float) -> void:
	super(pos, r)
	war.flash(pos, r)
	if r < 1.0:
		if pos.distance_to(tank.position) < 6.5:
			war.sound("fire", 3.0)
		else:
			war.at("fire", pos, 3.0, 0.92)
	elif r >= 4.0:
		war.at("boom", pos, 6.0, 0.8)
		var column := war.smoke(war, pos, 30, 4.0, 2.0, Color(0.05, 0.05, 0.05, 0.8))
		get_tree().create_timer(12.0).timeout.connect(column.queue_free)
	else:
		war.at("boom", pos, -2.0, 1.45)
		war.crater(pos, 3.5)
	var m := SphereMesh.new()
	m.radius = 0.25
	m.height = 0.5
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 0.7, 0.2), Color(0.25, 0.22, 0.2, 0.8), Color(0.35, 0.35, 0.35, 0)])
	var p := CPUParticles3D.new()
	p.mesh = m
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(10 * r) + 6
	p.lifetime = 1.2
	p.spread = 180.0
	p.initial_velocity_min = r
	p.initial_velocity_max = r * 3.0
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.gravity = Vector3(0, 1.5, 0)
	p.color_ramp = g
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(draw_ui)
	var menu := VBoxContainer.new()
	var code := LineEdit.new()
	code.text = "1234"
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var online := Button.new()
	online.text = "ONLINE - أونلاين"
	var bots := Button.new()
	bots.text = "BOTS - ضد الكمبيوتر"
	for c in [code, online, bots]:
		c.custom_minimum_size = Vector2(460, 90)
		c.add_theme_font_size_override("font_size", 36)
		menu.add_child(c)
	layer.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	online.pressed.connect(func(): start(true, code.text, menu))
	bots.pressed.connect(func(): start(false, "", menu))

func start(use_net: bool, room: String, menu: Control) -> void:
	menu.queue_free()
	playing = true
	if use_net:
		tank.position = SPAWNS.pick_random()
		net.join(room)
	else:
		for i in 4:
			add_foe(i + 1, true).n.position = SPAWNS[i + 1]

func add_foe(id: int, bot: bool) -> Dictionary:
	var n: Node3D = load("res://hull.glb").instantiate()
	var t: Node3D = load("res://turret.glb").instantiate()
	n.add_child(t)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = still
	n.add_child(mi)
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 4.2
	l.font_size = 96
	l.pixel_size = 0.009
	l.modulate = Color(1, 0.3, 0.2)
	n.add_child(l)
	if war.s["engine"]:
		var e := AudioStreamPlayer3D.new()
		e.stream = war.s["engine"]
		e.unit_size = 7.0
		e.max_distance = 70.0
		e.autoplay = true
		n.add_child(e)
	add_child(n)
	foes[id] = {"n": n, "t": t, "l": l, "hp": 100, "bot": bot, "cd": 3.0, "av": 0.0, "pos": Vector3.ZERO, "r": 0.0, "tr": 0.0, "seen": 0.0}
	return foes[id]

func add_shell(from: Vector3, vel: Vector3, who: int) -> void:
	shells.append([ball(0.13, from), vel, 1.4, who])
	boom(from, 0.7)
	tracer(shells.back()[0], vel)

func tracer(node: Node3D, vel: Vector3) -> void:
	node.basis = Basis(Quaternion(Vector3.RIGHT, vel.normalized())) * Basis.from_scale(Vector3(9, 0.8, 0.8))

func shoot() -> void:
	if not playing or hp <= 0:
		return
	super()
	var sh: Array = shells.back()
	sh.append(my_id)
	tracer(sh[0], sh[1])
	loading = true
	turret.position = -turret.basis.x * 0.35
	create_tween().tween_property(turret, "position", Vector3.ZERO, 0.35)
	net.send([my_id, "f", sh[0].position, sh[1]])

func blocked(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	return world.walls.any(func(r): return r.grow(1.8).has_point(q))

func bot_ai(id: int, f: Dictionary, delta: float) -> void:
	if hp <= 0:
		return
	var n: Node3D = f.n
	var t: Node3D = f.t
	var to := tank.position - n.position
	var want := atan2(-to.z, to.x)
	t.rotation.y = lerp_angle(t.rotation.y, want - n.rotation.y, minf(delta * 2.0, 1.0))
	if to.length() > 22.0:
		f.av = maxf(f.av - delta, 0.0)
		n.rotation.y = lerp_angle(n.rotation.y, want + (1.7 if f.av > 0.0 else 0.0), delta)
		var next := n.position + n.transform.basis.x * 4.0 * delta
		if blocked(next):
			f.av = 2.5
		else:
			n.position = next
			world.crush(Vector2(next.x, next.z))
	f.cd -= delta
	if f.cd <= 0.0 and to.length() < 45.0:
		f.cd = 4.0
		var dir := t.global_transform.basis.x + Vector3(randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05))
		add_shell(t.to_global(Vector3(5.3, 2.2, 0)), dir.normalized() * 60.0, id)

func remote(id: int, f: Dictionary, delta: float) -> void:
	var n: Node3D = f.n
	var t: Node3D = f.t
	var k := minf(delta * 10.0, 1.0)
	n.position = n.position.lerp(f.pos, k)
	n.rotation.y = lerp_angle(n.rotation.y, f.r, k)
	t.rotation.y = lerp_angle(t.rotation.y, f.tr, k)
	n.visible = f.hp > 0
	world.crush(Vector2(n.position.x, n.position.z))
	f.seen += delta
	if f.seen > 5.0:
		n.queue_free()
		foes.erase(id)

func near(a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < 2.6

func hits() -> void:
	for sh in shells.duplicate():
		var pos: Vector3 = sh[0].position
		var who: int = sh[3]
		var hit := false
		if who != my_id and playing and hp > 0 and near(pos, tank.position):
			hit = true
			hurt(who)
		for id in foes:
			var f: Dictionary = foes[id]
			var n: Node3D = f.n
			if id != who and n.visible and near(pos, n.position):
				hit = true
				if f.bot:
					f.hp -= 25
					if f.hp <= 0:
						if who == my_id:
							kills += 1
						boom(n.position + Vector3.UP * 2.0, 4.0)
						n.position = SPAWNS[randi_range(1, SPAWNS.size() - 1)]
						f.hp = 100
		if hit:
			war.at("hit", pos, 4.0)
			boom(pos, 2.0)
			sh[0].queue_free()
			shells.erase(sh)

func hurt(who: int) -> void:
	hp -= 20
	hurt_a = 1.0
	war.shake = 0.8
	war.sound("hit", 2.0, 0.8)
	Input.vibrate_handheld(150)
	if hp <= 0:
		deaths += 1
		boom(tank.position + Vector3.UP * 2.0, 4.0)
		tank.visible = false
		net.send([my_id, "k", who])
		get_tree().create_timer(3.0).timeout.connect(respawn)

func respawn() -> void:
	hp = 100
	speed = 0.0
	tank.position = SPAWNS.pick_random()
	tank.visible = true

func on_msg(d: Array) -> void:
	if d.size() < 3 or typeof(d[0]) != TYPE_INT or d[0] == my_id:
		return
	var id: int = d[0]
	var kind := str(d[1])
	if kind == "s" and d.size() == 7:
		var pos := Vector3(d[2], 0, d[3])
		if not foes.has(id):
			add_foe(id, false).n.position = pos
		var f: Dictionary = foes[id]
		f.pos = pos
		f.r = d[4]
		f.tr = d[5]
		f.hp = d[6]
		f.seen = 0.0
	elif kind == "f" and d.size() == 4:
		add_shell(d[2], d[3], id)
	elif kind == "k" and int(d[2]) == my_id:
		kills += 1

func _process(delta: float) -> void:
	if hp <= 0 or not playing:
		hud.move = Vector2.ZERO
	var standing := world.trees.size()
	super(delta)
	if world.trees.size() < standing:
		war.sound("hit", -9.0, 0.35)
	var spin := absf(wrapf(turret.rotation.y - last_turret, -PI, PI)) / maxf(delta, 0.001)
	last_turret = turret.rotation.y
	war.drive(speed, hud.move.x, spin, delta)
	dust.emitting = absf(speed) > 1.5
	if playing:
		war.ambience(delta, tank.position)
	if loading and hud.reload <= 0.0:
		loading = false
		war.sound("hit", -12.0, 0.55)
	cam.h_offset = randf_range(-0.4, 0.4) * war.shake
	cam.v_offset = randf_range(-0.4, 0.4) * war.shake
	war.shake = move_toward(war.shake, 0.0, delta * 2.0)
	hurt_a = move_toward(hurt_a, 0.0, delta)
	for id in foes.keys():
		var f: Dictionary = foes[id]
		f.l.text = str(f.hp)
		if f.bot:
			bot_ai(id, f, delta)
		else:
			remote(id, f, delta)
	hits()
	send_t -= delta
	if send_t <= 0.0 and playing:
		send_t = 0.1
		net.send([my_id, "s", tank.position.x, tank.position.z, tank.rotation.y, turret.rotation.y, hp])
	ui.queue_redraw()

func draw_ui() -> void:
	if not playing:
		return
	if hurt_a > 0.0:
		ui.draw_rect(Rect2(Vector2.ZERO, ui.size), Color(0.7, 0, 0, hurt_a * 0.35))
	var font := ThemeDB.fallback_font
	ui.draw_rect(Rect2(20, 20, 300, 26), Color(0, 0, 0, 0.5))
	ui.draw_rect(Rect2(20, 20, 3.0 * maxi(hp, 0), 26), Color(1.0 - hp / 100.0, hp / 100.0, 0.15))
	ui.draw_string(font, Vector2(20, 84), "KILLS %d   DEATHS %d   %s" % [kills, deaths, net.status], HORIZONTAL_ALIGNMENT_LEFT, -1, 28)
	var c := Vector2(ui.size.x - 130, 130)
	ui.draw_circle(c, 110, Color(0, 0, 0, 0.45))
	ui.draw_circle(c, 7, Color.GREEN)
	for f in foes.values():
		var rel: Vector3 = f.n.position - tank.position
		ui.draw_circle(c + (Vector2(rel.x, rel.z).rotated(yaw) * 1.5).limit_length(102), 7, Color.RED)
	if hp > 0:
		var aim := cam.unproject_position(turret.to_global(Vector3(30, 2.2, 0)))
		ui.draw_arc(aim, 22, 0, TAU, 32, Color(0.4, 1, 0.4), 2)
		ui.draw_circle(aim, 3, Color(0.4, 1, 0.4))
