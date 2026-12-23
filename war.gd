extends Node3D
# أصوات الحرب والمؤثرات

const URL = "https://d8j0ntlcm91z4.cloudfront.net/user_3NoXBPO7r2uUika3fvXYEw0IPED/hf_20261223_"
const IDS = {"fire": "011358_4d643f61-5bf3-444a-99fe-f84171836a73", "boom": "011358_acc73a62-cac3-4213-87ae-bebc280cc2dd", "tracks": "011358_395ff1e6-04a4-4d5d-81f5-7f88403b669d", "hit": "011408_6c6d323f-7c9c-4841-9c18-052e3887f7d4", "engine": "011420_72e05315-a34d-4577-b800-6a513c944b8f"}
var s := {}
var engine: AudioStreamPlayer
var tracks: AudioStreamPlayer
var turret: AudioStreamPlayer
var shake := 0.0
var amb := 3.0
var puff := SphereMesh.new()

func _ready() -> void:
	for k in IDS:
		s[k] = null
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.7
	rev.wet = 0.1
	AudioServer.add_bus_effect(0, rev)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	engine = loop(-8.0)
	tracks = loop(-60.0)
	turret = loop(-60.0)
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	puff.material = m
	for k in IDS:
		fetch(k)
	for i in 35:
		crater(Vector3(randf_range(-95, 95), 0, randf_range(-95, 95)), randf_range(2.0, 5.0), 0.0)
	for p in [Vector3(-44, 3, -11), Vector3(46, 3, 11), Vector3(12, 3, 27)]:
		smoke(self, p, 24, 7.0, 2.5, Color(0.08, 0.07, 0.07, 0.55))

func loop(db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.volume_db = db
	add_child(a)
	return a

# من ملفات اللعبة، وإلا يُنزَّل مرة واحدة ويُحفظ في الهاتف
func fetch(k: String) -> void:
	var a: AudioStreamMP3
	var res: String = "res://%s.mp3" % k
	if ResourceLoader.exists(res):
		a = load(res)
	else:
		var path: String = "user://%s.mp3" % k
		if not FileAccess.file_exists(path):
			var h := HTTPRequest.new()
			add_child(h)
			h.download_file = path
			h.request(URL + IDS[k] + ".mp3")
			var r: Array = await h.request_completed
			h.queue_free()
			if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
				DirAccess.remove_absolute(path)
				return
		a = AudioStreamMP3.new()
		a.data = FileAccess.get_file_as_bytes(path)
	a.loop = k == "engine" or k == "tracks"
	s[k] = a
	var players: Array = [engine, turret] if k == "engine" else ([tracks] if k == "tracks" else [])
	for p in players:
		p.stream = a
		p.play()

func sound(k: String, db := 0.0, pitch := 1.0) -> void:
	if not s[k]:
		return
	var a := AudioStreamPlayer.new()
	a.stream = s[k]
	a.volume_db = db
	a.pitch_scale = pitch * randf_range(0.94, 1.06)
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()

# صوت في مكانه، مع تأخير حسب سرعة الصوت
func at(k: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not s[k]:
		return
	var d := get_viewport().get_camera_3d().global_position.distance_to(pos)
	if d > 35.0:
		await get_tree().create_timer(d / 343.0).timeout
	var a := AudioStreamPlayer3D.new()
	a.stream = s[k]
	a.position = pos
	a.volume_db = db
	a.max_db = 6.0
	a.unit_size = 25.0
	a.attenuation_filter_cutoff_hz = 3500.0
	a.pitch_scale = pitch * randf_range(0.92, 1.08)
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()

func drive(speed: float, steer: float, spin: float, dt: float) -> void:
	var v := clampf((absf(speed) + absf(steer) * 3.0) / 9.0, 0.0, 1.0)
	var k := minf(dt * 4.0, 1.0)
	engine.pitch_scale = lerpf(engine.pitch_scale, 0.85 + v * 0.55, k)
	engine.volume_db = lerpf(engine.volume_db, -10.0 + v * 8.0, k)
	tracks.pitch_scale = 0.7 + v * 0.5
	tracks.volume_db = lerpf(tracks.volume_db, linear_to_db(v * 0.6 + 0.001), k)
	turret.pitch_scale = 2.7
	turret.volume_db = lerpf(turret.volume_db, linear_to_db(clampf(spin, 0.0, 1.0) * 0.25 + 0.001), k)

# مدفعية ورشاشات بعيدة
func ambience(dt: float, center: Vector3) -> void:
	amb -= dt
	if amb > 0.0:
		return
	amb = randf_range(2.5, 7.0)
	var pos := center + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(50.0, 90.0)
	if randf() < 0.6:
		at("boom", pos, -3.0, randf_range(0.5, 0.75))
	else:
		for i in randi_range(4, 9):
			get_tree().create_timer(i * 0.1).timeout.connect(at.bind("fire", pos, -9.0, 2.3))

func flash(pos: Vector3, power: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1, 0.6, 0.25)
	l.light_energy = power * 3.0
	l.omni_range = 8.0 + power * 4.0
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.25)
	tw.tween_callback(l.queue_free)
	var d := get_viewport().get_camera_3d().global_position.distance_to(pos)
	shake = minf(shake + power * 3.0 / maxf(d, 6.0), 0.8)

# أثر الانفجار على الأرض
func crater(pos: Vector3, size: float, life := 25.0) -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.03, 0.02, 0.01, 0.85), Color(0.1, 0.07, 0.04, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = Vector3(pos.x, randf_range(0.03, 0.05), pos.z)
	add_child(mi)
	if life > 0.0:
		get_tree().create_timer(life).timeout.connect(mi.queue_free)

func smoke(parent: Node3D, pos: Vector3, amount: int, life: float, size: float, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = puff
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 20.0
	p.gravity = Vector3(0.4, 0.5, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.0
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.6
	var g := Gradient.new()
	g.colors = PackedColorArray([col, Color(col.r, col.g, col.b, 0)])
	p.color_ramp = g
	parent.add_child(p)
	return p
