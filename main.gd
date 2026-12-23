extends Node3D

const World = preload("res://world.gd")
const Hud = preload("res://hud.gd")
var world := World.new()
var hud := Hud.new()
var tank := Node3D.new()
var turret: Node3D
var cam := Camera3D.new()
var tracks := MultiMesh.new()
var path := Curve2D.new()
var offs := [0.0, 0.0]
var shells := []
var glow := StandardMaterial3D.new()
var yaw := -PI / 2
var pitch := 0.3
var dist := 14.0
var speed := 0.0

func _ready() -> void:
	add_child(world)
	add_child(tank)
	tank.add_child(load("res://hull.glb").instantiate())
	turret = load("res://turret.glb").instantiate()
	tank.add_child(turret)
	build_tracks()
	build_scene()

func build_tracks() -> void:
	var pts := [Vector2(-1.9, 0.03), Vector2(1.9, 0.03)]
	for i in 14:
		pts.append(Vector2(2.75, 0.76) + Vector2.from_angle(deg_to_rad(-70.0 + i * 160.0 / 13.0)) * 0.48)
	for i in 14:
		pts.append(Vector2(-2.75, 0.76) + Vector2.from_angle(deg_to_rad(90.0 + i * 160.0 / 13.0)) * 0.48)
	pts.append(pts[0])
	for p in pts:
		path.add_point(p)
	tracks.transform_format = MultiMesh.TRANSFORM_3D
	tracks.mesh = World.mesh_of("res://link.glb")
	tracks.instance_count = 158
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = tracks
	tank.add_child(mi)
	move_tracks()

func move_tracks() -> void:
	var length := path.get_baked_length()
	for i in 158:
		var side := i % 2
		var d: float = fposmod((i >> 1) * length / 79.0 - offs[side], length)
		var p := path.sample_baked(d)
		var dir := path.sample_baked(fmod(d + 0.05, length)) - p
		var z := -1.43 if side == 0 else 1.43
		tracks.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, dir.angle()), Vector3(p.x, p.y, z)))

func build_scene() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.72, 0.8)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)
	cam.fov = 55
	add_child(cam)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.65, 0.15)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.fire.connect(shoot)
	hud.look.connect(on_look)
	hud.zoom.connect(on_zoom)

func on_look(rel: Vector2) -> void:
	yaw -= rel.x * 0.005
	pitch = clampf(pitch + rel.y * 0.003, 0.08, 1.0)

func on_zoom(k: float) -> void:
	dist = clampf(dist * k, 8.0, 28.0)

func ball(r: float, pos: Vector3) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = glow
	mi.position = pos
	add_child(mi)
	return mi

func shoot() -> void:
	var from := turret.to_global(Vector3(5.3, 2.2, 0))
	shells.append([ball(0.13, from), turret.global_transform.basis.x * 60.0, 1.4])
	boom(from, 0.7)
	speed -= 2.5

func boom(pos: Vector3, r: float) -> void:
	var b := ball(r, pos)
	b.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(b, "scale", Vector3.ONE, 0.12)
	tw.tween_property(b, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(b.queue_free)

func _process(delta: float) -> void:
	var steer := hud.move.x
	speed = lerpf(speed, -hud.move.y * 9.0, minf(delta * 2.0, 1.0))
	tank.rotation.y -= steer * 1.4 * delta
	var here := Vector2(tank.position.x, tank.position.z)
	var f := tank.transform.basis.x
	var next := here + Vector2(f.x, f.z) * speed * delta
	for r in world.walls:
		var c: Vector2 = r.get_center()
		if r.grow(1.8).has_point(next) and next.distance_to(c) < here.distance_to(c):
			next = here
			speed = 0.0
	next = next.clamp(Vector2(-115, -115), Vector2(115, 115))
	tank.position = Vector3(next.x, 0, next.y)
	world.crush(next)
	offs[0] += (speed + steer * 1.9) * delta
	offs[1] += (speed - steer * 1.9) * delta
	move_tracks()
	turret.rotation.y = lerp_angle(turret.rotation.y, yaw + PI / 2 - tank.rotation.y, minf(delta * 3.0, 1.0))
	var target := tank.position + Vector3(0, 2.4, 0)
	cam.position = target + Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) * dist
	cam.look_at(target)
	for sh in shells.duplicate():
		var node: Node3D = sh[0]
		node.position += sh[1] * delta
		sh[2] -= delta
		var q := Vector2(node.position.x, node.position.z)
		if sh[2] <= 0.0 or world.walls.any(func(r): return r.has_point(q)):
			boom(node.position, 2.0)
			node.queue_free()
			shells.erase(sh)
