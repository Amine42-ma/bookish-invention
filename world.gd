extends Node3D

var walls := []
var trees := []
var rng := RandomNumberGenerator.new()

static func mesh_of(file: String) -> Mesh:
	var n: Node = load(file).instantiate()
	var mi := n as MeshInstance3D
	if mi == null:
		mi = n.find_children("*", "MeshInstance3D", true, false)[0]
	var m := mi.mesh
	n.free()
	return m

func _ready() -> void:
	rng.seed = 7
	ground()
	grass()
	town()
	for f in [[45, -48, 22], [-48, -46, 24], [-52, 48, 24], [50, 50, 24], [-85, 22, 14], [82, -25, 16], [25, 80, 18], [-25, -85, 18]]:
		forest(f[0], f[1], f[2])

func noise_tex(normal: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = 0.03
	var t := NoiseTexture2D.new()
	t.noise = n
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = 6.0
	return t

func shader_mat(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func img_tex(f: String) -> ImageTexture:
	var i: Image = load("res://%s.jpg" % f).get_image()
	if i.is_compressed():
		i.decompress()
	i.generate_mipmaps()
	return ImageTexture.create_from_image(i)

func ground() -> void:
	var m := shader_mat("""
shader_type spatial;
uniform sampler2D tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_t : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_t : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec2 p;
void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float big = texture(tex, p * 0.007).r;
	vec3 grass = texture(grass_t, p * 0.18).rgb * (0.65 + 0.7 * texture(tex, p * 0.023).r);
	vec3 dirt = texture(dirt_t, p * 0.15).rgb;
	float axis = min(abs(p.x), abs(p.y));
	float road = 1.0 - smoothstep(3.0, 5.0, axis + (big - 0.5) * 3.0);
	float rut = road * (1.0 - smoothstep(0.2, 0.55, abs(axis - 1.45)));
	ALBEDO = mix(grass, dirt, max(smoothstep(0.58, 0.72, big), road)) * (1.0 - 0.35 * rut);
	NORMAL_MAP = texture(bump, p * 0.15).rgb;
	ROUGHNESS = 0.95;
}
""")
	m.set_shader_parameter("tex", noise_tex(false))
	m.set_shader_parameter("bump", img_tex("ground_n"))
	m.set_shader_parameter("grass_t", img_tex("ground_grass"))
	m.set_shader_parameter("dirt_t", img_tex("ground_dirt"))
	var plane := PlaneMesh.new()
	plane.size = Vector2(260, 260)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	add_child(mi)

# أعشاب تتحرك مع الرياح
func grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := i * 0.9
		var base := Vector3(cos(a), 0, sin(a)) * 0.1 * (i % 3)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.05
		var tip := base + Vector3(cos(a) * 0.14, 0.3 + 0.045 * i, sin(a) * 0.14)
		for v in [base - side, base + side, tip]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mesh := st.commit()
	var m := shader_mat("""
shader_type spatial;
render_mode cull_disabled;
varying float h;
void vertex() {
	h = VERTEX.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 2.0 + w.x * 0.5 + w.z * 0.3) * h * h * 0.35;
}
void fragment() {
	ALBEDO = mix(vec3(0.04, 0.09, 0.01), vec3(0.28, 0.4, 0.07), h * 1.7);
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	ROUGHNESS = 1.0;
}
""")
	for cx in range(-100, 100, 40):
		for cz in range(-100, 100, 40):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = 230
			for i in 230:
				var p := Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-20, 20))
				var s := rng.randf_range(0.7, 1.4)
				if absf(p.x + cx + 20) < 5.0 or absf(p.z + cz + 20) < 5.0:
					s = 0.0
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), p))
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = m
			node.position = Vector3(cx + 20, 0, cz + 20)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 75.0
			add_child(node)

func put(file: String, x: float, z: float, yaw: float, size: Vector2) -> void:
	var n: Node3D = load("res://%s.glb" % file).instantiate()
	n.position = Vector3(x, 0, z)
	n.rotation.y = yaw
	add_child(n)
	if absf(sin(yaw)) > 0.5:
		size = Vector2(size.y, size.x)
	walls.append(Rect2(Vector2(x, z) - size / 2.0, size))

func town() -> void:
	for p in [[18, -12, 0.0], [32, -12, 0.0], [18, 12, PI], [-20, 12, PI], [-34, 12, PI]]:
		put("apartment", p[0], p[1], p[2], Vector2(10, 7))
	for p in [[-17, -11, 0.0], [-29, -11, 0.0], [32, 11, PI], [-11, -24, PI / 2], [-11, -35, PI / 2]]:
		put("house", p[0], p[1], p[2], Vector2(6, 5))
	put("church", 19, -32, -PI / 2, Vector2(9, 16))
	for p in [[-44, -11, 0.0], [12, 27, -PI / 2], [46, 11, PI]]:
		put("ruin", p[0], p[1], p[2], Vector2(8, 6))
	for p in [[7, -6.5, 0.0], [-8, 6.5, 0.0], [-6.5, -9, PI / 2], [40, -6.5, 0.0]]:
		put("sandbags", p[0], p[1], p[2], Vector2(4.6, 0.8))
	for i in 4:
		put("wall", -8, 22 + i * 6.5, PI / 2, Vector2(6.5, 0.8))
		put("wall", 30 + i * 6.5, -24, 0.0, Vector2(6.5, 0.8))

func forest(cx: float, cz: float, rad: float) -> void:
	for kind in [["pine", 30], ["oak", 12]]:
		var count: int = kind[1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_of("res://%s.glb" % kind[0])
		mm.instance_count = count
		for i in count:
			var p := Vector2(cx, cz) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * rad
			var s := rng.randf_range(0.8, 1.35)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, 0, p.y))
			mm.set_instance_transform(i, xf)
			trees.append([p, mm, i, xf])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		add_child(node)

# الدبابة تُسقط الأشجار التي تصطدم بها
func crush(pos: Vector2) -> void:
	for k in range(trees.size() - 1, -1, -1):
		var t: Array = trees[k]
		var at: Vector2 = t[0]
		if pos.distance_to(at) < 2.6:
			trees.remove_at(k)
			var dir := (at - pos).normalized()
			var axis := Vector3(dir.y, 0, -dir.x).normalized()
			create_tween().tween_method(fall.bind(t[1], t[2], t[3], axis), 0.0, 1.45, 0.8)

func fall(a: float, mm: MultiMesh, i: int, xf: Transform3D, axis: Vector3) -> void:
	mm.set_instance_transform(i, Transform3D(Basis(axis, a) * xf.basis, xf.origin))
