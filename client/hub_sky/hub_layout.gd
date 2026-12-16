extends RefCounted
## One floor plan drives the mesh, physics and baked navigation. North is -Z.
const Landmarks := preload("res://client/hub_sky/hub_landmarks.gd")
const CardHall := preload("res://client/hub_sky/card_hall.gd")
const Batch := preload("res://client/hub_sky/block_mesh.gd")
const TIMBER := Color("593932")
const SLATE := Color("3c5775")
const STONE := Color("b1a89c")
const CREAM := Color("f3dbaf")
const SEGMENTS := 96
var ground := Batch.new()
var town := Batch.new()
var cliffs := Batch.new()
var islands := Batch.new()
var water := Batch.new()
var detail := Batch.new()
var effects := Batch.new()
var source := NavigationMeshSourceGeometryData3D.new()
var walls := StaticBody3D.new()
var floor_body := StaticBody3D.new()
var markers: Node3D
var site_art: Node3D
var landmarks: RefCounted
var rng := RandomNumberGenerator.new()


func build(root: Node3D, data: Dictionary) -> void:
	rng.seed = 731
	markers = root.get_node("Markers")
	site_art = root.get_node("ArtScene")
	landmarks = Landmarks.new()
	walls.name = "Solids"
	walls.collision_layer = 2
	floor_body.name = "Floor"
	root.add_child(walls)
	root.add_child(floor_body)
	_mark("monument", Transform3D.IDENTITY)
	markers.get_node("hub_monument").set_meta("clear_radius", data.monument_clear_radius)
	# The eventual asset needs only its footprint radius in map data.
	var r := float(data.monument_obstacle_radius)
	if r > 0:
		_block(Vector3.UP*2, Vector3(r*2,4,r*2), true)
	var p: Array = data.spawn
	_mark("spawn", Transform3D(Basis.IDENTITY, Vector3(p[0], 0, p[2])))
	_island(data.radius, data.plaza_radius, data.ring_width, data.pier_width, data.pier_end)
	for site in data.sites:
		_site(site)
	for i in data.cottages.size():
		var bearing: int = data.cottages[i]
		var w := 6.0
		var paint := ["b44b36","516985","ba5733","355976","d07542"][i%5] as String
		_site({"id":"house", "bearing":bearing, "distance":data.radius - 4.6 + 0.2*cos(i*2.1),
			"size":[w, 7.3+sin(i*1.91), 5.6], "roof":paint})
	_street(data.radius, data.plaza_radius+data.ring_width)
	_horizon()
	for bearing in data.falls_degrees:
		_fall(bearing, data.radius)
	var art := root.get_node("ArtScene")
	var floor_mesh := ground.finish(art, "Plaza", false, false)
	var paving := Shader.new()
	# Keep the game's lighting, hatching and wash. Paint only the floor's albedo.
	var shader := Batch.hub_world_code()
	var helper := preload("res://client/hub_sky/paving.gdshaderinc").code
	paving.code = shader.replace("void fragment() {", helper + "\nvoid fragment() {").replace("vec2 plane = surface_plane(world_pos, world_normal);", "vec2 plane = world_pos.xz; colour = cobbles(plane, colour);")
	floor_mesh.material_override.shader = paving
	floor_mesh.material_override.set_shader_parameter("paved_radius", data.plaza_radius+data.ring_width)
	floor_mesh.material_override.set_shader_parameter("plain_radius", data.monument_clear_radius)
	var trim := detail.finish(art, "StreetDetails", false, false)
	var wash := Shader.new()
	wash.code = shader.replace("specular_disabled,", "shadows_disabled, specular_disabled,")
	trim.material_override.shader = wash
	var rock := cliffs.finish(art, "Rock", true, false)
	# Broad pen strokes on the cliffs: the stage density (6/m) aliased into a dotted moire from the hub cameras.
	rock.material_override.set_shader_parameter("hatch_density", 1.6)
	rock.material_override.set_shader_parameter("hatch_strength", 0.3)
	var distant := islands.finish(art, "FarIslands", false, false)
	var aerial := Shader.new()
	# Atmospheric perspective: the far islands melt into the pale sky band (no hatching at that distance).
	aerial.code = shader.replace("ALBEDO = clamp(colour, 0.0, 1.0);", "float veil = smoothstep(28.0, 125.0, length(VERTEX))*0.8; ALBEDO = colour*(1.0-veil); EMISSION = vec3(0.76,0.86,0.96)*veil;")
	distant.material_override.shader = aerial
	distant.material_override.set_shader_parameter("hatch_strength", 0.0)
	var falls := water.finish(art, "Waterfalls", false, false)
	falls.material_override.shader = preload("res://client/hub_sky/water.gdshader")
	var haze := effects.finish(art, "Mist", false, false)
	haze.extra_cull_margin = 28.0
	haze.material_override.shader = preload("res://client/hub_sky/mist.gdshader")
	town.finish(art, "Town")
	landmarks.finish(art)
	var nav := NavigationMesh.new()
	nav.cell_size = 0.25
	nav.cell_height = 0.25
	nav.agent_radius = 0.75
	nav.agent_height = 1.5
	nav.agent_max_climb = 0.25
	nav.edge_max_error = 0.6
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	var vertices := nav.vertices
	for i in vertices.size():
		vertices[i].y = 0.0
	nav.vertices = vertices
	root.get_node("Walkable").navigation_mesh = nav


func _mark(id: String, at: Transform3D) -> void:
	var point := Marker3D.new()
	point.name = "hub_" + id
	point.transform = at
	markers.add_child(point)


func _collider(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = at
	body.add_child(collider)


func _block(center: Vector3, size: Vector3, round_wall := false) -> void:
	var at := town.frame.translated_local(center)
	var perimeter := PackedVector3Array()
	if round_wall:
		var column := CylinderShape3D.new()
		column.radius = size.x/2
		column.height = size.y
		_collider(walls, column, at)
		for i in 24:
			perimeter.append(at * (Vector3.RIGHT.rotated(Vector3.DOWN, i*TAU/24) * column.radius))
	else:
		var box := BoxShape3D.new()
		box.size = size
		_collider(walls, box, at)
		for v in [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(1,0,1), Vector3(-1,0,1)]:
			perimeter.append(at * (v * size * 0.5))
	source.add_projected_obstruction(perimeter, -1, size.y+2, false)


func _radial(degrees: float, distance: float) -> Transform3D:
	var basis := Basis(Vector3.UP, -deg_to_rad(degrees))
	return Transform3D(basis, -basis.z * distance)


func _island(radius: float, plaza: float, path: float, width: float, end: float) -> void:
	var slab := CylinderShape3D.new()
	slab.radius = radius
	slab.height = 1.0
	_collider(floor_body, slab, Transform3D(Basis.IDENTITY, Vector3.DOWN*0.5))
	var faces := PackedVector3Array()
	var half_step := 180.0/SEGMENTS
	var span := 2.0 * radius * sin(deg_to_rad(half_step))
	for i in SEGMENTS:
		var angle := i * 360.0/SEGMENTS
		var a := _radial(angle, radius).origin
		var b := _radial(angle+2*half_step, radius).origin
		faces.append_array(PackedVector3Array([Vector3.ZERO, a, b]))
		var swap := a
		a = b
		b = swap
		var c := Color("827980").lerp(Color("b19379"), rng.randf())
		cliffs.quad(a, b, b*0.96+Vector3.DOWN*4, a*0.96+Vector3.DOWN*4, c)
		cliffs.quad(a*0.96+Vector3.DOWN*4, b*0.96+Vector3.DOWN*4, b*0.67+Vector3.DOWN*15, a*0.67+Vector3.DOWN*15, c.darkened(0.16))
		cliffs.triangle(a*0.67+Vector3.DOWN*15, b*0.67+Vector3.DOWN*15, Vector3.DOWN*36, c.darkened(0.3))
		if absf(angle+half_step-180.0) < 180.0-rad_to_deg(asin(width/(2*radius))):
			town.frame = _radial(angle+half_step, radius-0.24)
			_block(Vector3.UP*0.5,Vector3(span+0.03,1,0.44))
			detail.frame = town.frame
			detail.box(Vector3.UP*0.78,Vector3(span+0.04,0.18,0.5),Color("dfc9a4"))
			detail.box(Vector3.UP*0.19,Vector3(span+0.03,0.38,0.43),STONE)
			detail.box(Vector3.UP*0.54,Vector3(0.46,1.08,0.54),Color("b9aa96"))
			for x in [-span*0.31,span*0.31]:
				detail.box(Vector3(x,0.54,0),Vector3(0.22,0.39,0.26),STONE)
	var deck := BoxShape3D.new()
	deck.size = Vector3(width, 0.6, end-radius+1.0)
	_collider(floor_body, deck, Transform3D(Basis.IDENTITY, Vector3(0,-0.3,-end+deck.size.z/2)))
	var p := Vector3(-width/2,0,-end)
	var q := Vector3(width/2,0,-end)
	var d := Vector3.BACK * deck.size.z
	faces.append_array(PackedVector3Array([p,q,q+d,p,q+d,p+d]))
	source.add_faces(faces, Transform3D.IDENTITY)
	_paving(radius, plaza, path)
	_pier(width, radius, end)


func _rail(center: Vector3, size: Vector3, color: Color) -> void:
	town.box(center+Vector3.UP*size.y/2, size, color)
	_block(center+Vector3.UP, Vector3(size.x,2,size.z))


func _ring(inner: float, outer: float, count: int, c: Color, variation := 0.0) -> void:
	for i in count:
		var a := Vector3.RIGHT.rotated(Vector3.DOWN, TAU*i/count)
		var b := Vector3.RIGHT.rotated(Vector3.DOWN, TAU*(i+1)/count)
		var tint := c.darkened(rng.randf()*variation)
		ground.triangle(a*inner, a*outer, b*outer, tint)
		if inner > 0:
			ground.triangle(a*inner, b*outer, b*inner, tint)


func _paving(radius: float, plaza: float, path: float) -> void:
	_ring(0, plaza-1, SEGMENTS, Color("dcc6ab"))
	_ring(plaza-1, plaza, SEGMENTS, Color("cfa47d"))
	_ring(plaza, plaza+0.45, SEGMENTS, Color("826658"))
	_ring(plaza+0.45, plaza+0.9, SEGMENTS, Color("edbd72"))
	_ring(plaza+0.9, plaza+path, SEGMENTS, Color("d3bfa8"), 0.06)
	_ring(plaza+path, radius, SEGMENTS, Color("90bb67"), 0.12)


func _pier(width: float, radius: float, end: float) -> void:
	town.frame = Transform3D.IDENTITY
	_mark("gate", Transform3D(Basis.IDENTITY, Vector3(0,0,-radius+2)))
	var length := end-radius+0.6
	var mid := -end+length/2
	# Walk plane and rail collision stay independent of the detailed planks.
	for side in [-1,1]:
		_block(Vector3(side*(width/2-0.14),1,mid), Vector3(0.28,2,length))
	_block(Vector3(0,1,-end+0.14), Vector3(width,2,0.28))
	var pier := Transform3D(Basis.IDENTITY, Vector3(0,-0.02,mid))
	if not landmarks.append("Pier", pier, Vector3(6.8,0,length)):
		town.box(Vector3(0,-0.18,mid), Vector3(width,0.39,length), Color("ae6e43"))
	var ship := Vector3(8.3,-0.74,-end+4.0)
	if landmarks.append("Airship", Transform3D(Basis.IDENTITY, ship)):
		detail.frame = Transform3D.IDENTITY
		for z in [-2.6,2.6]:
			detail.beam(ship+Vector3(-2.25,2.0,z),Vector3(width*0.46,0.84,ship.z+z),0.075,TIMBER)
	else:
		town.box(ship+Vector3.UP,Vector3(3.4,1.2,8.0),TIMBER)


func _site(site: Dictionary) -> void:
	town.frame = _radial(site.bearing, site.distance)
	var size := Vector3(site.size[0],site.size[1],site.size[2])
	var front := size.z/2
	var id := str(site.id)
	if id not in ["tower","house"]:
		var approach := 2.8 if id == "gacha" else 1.5
		_mark(id, town.frame.translated_local(Vector3(0,0,front+approach)))
	var circular := id in ["tower", "vault", "cards", "campfire"]
	_block(Vector3.UP*size.y/2, size, circular)
	if id == "cards" and CardHall.place(site_art, town.frame):
		landmarks.add_ink("CardHallMasonry", town.frame)
		_block(Vector3(0,1.3,4.48), Vector3(2.7,2.6,1.2))
		return
	detail.frame = town.frame
	var model: String = Landmarks.SITE_MODELS.get(id, "")
	var fitted := size
	match id:
		"campfire":
			fitted = Vector3(5.6,0,3.4)
		"quests":
			fitted.z = 1.0
		"smith":
			fitted.y = 8.8
		"tower":
			fitted.y = 9.0
		"gacha":
			fitted.y = 5.25
	if not model.is_empty() and landmarks.append(model, town.frame, fitted):
		if id == "campfire":
			for x in [-2.1,2.1]:
				_block(Vector3(x,0.42,0),Vector3(0.9,0.84,2.65))
			_block(Vector3(0,2,-4),Vector3(1.5,4,1.5),true)
			town.drum(Vector3(0,0,-4),0.75,0.5,5,TIMBER,8)
			_canopy(Vector3(0,5,-4),1.05)
			_sprite(town.frame*Vector3(0,0.83,0),1.65,1.95,Color.RED)
		elif id == "smith":
			_sprite(town.frame*Vector3(-2.75,9.7,-0.9),3,3.6,Color.GREEN)
		elif id == "gacha":
			_press_trims()
		return
	if circular:
		town.drum(Vector3.ZERO,front,front,size.y*0.7,STONE,20)
		town.drum(Vector3.UP*size.y*0.7,front,0,size.y*0.3,SLATE,20)
	else:
		_house(id, size, Color(site.get("roof","324866")))


func _door(front: float, paint: Color) -> void:
	town.box(Vector3(0,1.05,front),Vector3(1.8,2.1,0.25),TIMBER)
	town.box(Vector3(0,1,front+0.14),Vector3(1.45,2,0.08),paint)


func _house(id: String, size: Vector3, roof: Color) -> void:
	var h := size.y*0.65
	var front := size.z/2
	town.box(Vector3.UP*h/2, Vector3(size.x,h,size.z), CREAM)
	for x in [-1,1]:
		town.box(Vector3(x*(size.x/2-0.15),h/2,front), Vector3(0.3,h,0.3),TIMBER)
	for y in [0.22,h-0.18]:
		town.box(Vector3.UP*y, Vector3(size.x+0.12,0.3,size.z+0.12),TIMBER)
	var rise := size.y-h
	var run := front+0.36
	var pitch := atan2(rise,run)
	for side in [-1,1]:
		town.box(Vector3(0,h+rise/2,side*run/2),Vector3(size.x+0.65,0.22,Vector2(run,rise).length()),roof,side*pitch)
		var x: float = side*size.x/2
		town.triangle(Vector3(x,h,-side*front),Vector3(x,h,side*front),Vector3(x,size.y,0),TIMBER)
	if id == "smith":
		town.box(Vector3(2.7,4.4,-1.3), Vector3(1.5,8.8,1.5), STONE)
	_facade(id,size,h,roof)

const GOLD := Color("edb549")
const IRON := Color("303748")
const GLASS := Color("57869a")
const RED := Color("b43831")


func _window(x: float, y: float, z: float, flowers: bool) -> void:
	var at := Vector3(x,y,z+0.04)
	detail.panel(at,1.05,1.32,TIMBER)
	for side in [-1,1]:
		detail.panel(at+Vector3(side*0.218,0,0.022),0.37,1.07,GLASS if x>0 else Color("efb867"))
		detail.panel(at+Vector3(side*0.218,0.38,0.04),0.33,0.13,CREAM)
	if flowers:
		detail.box(at+Vector3(0,-0.64,0.09),Vector3(1.34,0.25,0.36),Color("9a4632"))
		_blossoms(at+Vector3(0,-0.42,0.21),5)


func _blossoms(at: Vector3, count: int) -> void:
	for j in count:
		var p := at+Vector3((j-(count-1)*0.5)*0.23,rng.randf_range(-0.07,0.08),0)
		detail.panel(p,0.36,0.33,Color("497634"),j*0.53)
		detail.panel(p+Vector3(0,0.1,0.05),0.17,0.17,Color("fff2ca") if j%3==0 else Color("f16a7a"),j*0.8)


func _facade(id: String, size: Vector3, h: float, roof: Color) -> void:
	var z := size.z*0.5
	var w := size.x*0.5
	var rise := size.y-h
	var run := z+0.36
	var pitch := atan2(rise,run)
	# Stagger the rows of slate with thin painted lips, including the back slopes.
	var home := town.frame
	for side in [-1,1]:
		detail.frame = home * Transform3D(Basis(Vector3.UP,PI if side<0 else 0.0),Vector3.ZERO)
		for j in range(1,7):
			var k := float(j)/7
			var a := Vector3(w+0.3,size.y-rise*k+0.165,run*k)
			var b := Vector3(-a.x,a.y,a.z)
			var lip := Vector3(0,-0.045,0.045/tan(pitch))
			detail.quad(b,a,a+lip,b+lip,roof.darkened(0.3))
		detail.panel(Vector3(0,h*0.53,z+0.014),size.x,0.21,TIMBER)
		for s in [-1,1]:
			detail.panel(Vector3(1.13*s,h*0.5,z+0.013),0.2,h,TIMBER)
			detail.panel(Vector3((w-0.73)*s,h*0.79,z+0.024),0.14,h*0.42,TIMBER,s*0.53)
			if id != "gacha" and h>4.1:
				_window(s*w*0.57,h*0.75,z,side>0)
			if side<0 or id in ["house","gacha"]:
				_window(s*w*0.67,1.38,z,false)
	detail.frame = home
	detail.box(Vector3.UP*size.y,Vector3(size.x+0.84,0.26,0.32),roof.darkened(0.3))
	if id == "gacha":
		_press(z)
		return
	var x := rng.randf_range(-1.6,0.6)
	var p := Vector3(x,h+rise*0.51,z*0.8)
	town.box(p-Vector3.BACK*0.54,Vector3(1.56,1.28,1.12),CREAM)
	detail.panel(p+Vector3.BACK*0.04,1.06,1.07,TIMBER)
	detail.panel(p+Vector3.BACK*0.06,0.76,0.86,GLASS)
	detail.triangle(p+Vector3(-0.8,0.63,0.02),p+Vector3(0,1.34,0.02),p+Vector3(0.8,0.63,0.02),TIMBER)
	for s in [-1,1]:
		detail.frame = home * Transform3D(Basis(Vector3.BACK,-s*0.68),p+Vector3(0.45*s,0.93,-0.66))
		detail.box(Vector3.ZERO,Vector3(1.31,0.14,1.9),roof.darkened(0.15))
	detail.frame = home
	if id != "smith":
		var top := Vector3(w-1,size.y+0.35,-1)
		town.box(top-Vector3.UP*1.24,Vector3(0.76,2.5,0.8),STONE)
		detail.box(top,Vector3(1,0.26,1),TIMBER)
	else:
		detail.box(Vector3(2.7,8.72,-1.3),Vector3(1.9,0.36,1.9),IRON)
		_sprite(home*Vector3(2.8,10,-1.3),3,3.6,Color.GREEN)
	_door(z,Color("874738"))
	detail.panel(Vector3(0,1.77,z+0.192),1.18,0.14,GOLD)
	detail.panel(Vector3(0.54,0.92,z+0.2),0.16,0.16,GOLD,0.7)
	for j in 11:
		detail.panel(Vector3(-w+0.29+0.13*sin(j),h-0.22*j,z+0.21),0.35,0.41,Color("508047"),j*1.7)
	if id != "house" or rng.randf()<0.28:
		_stall(id,z)


func _stall(id: String, z: float) -> void:
	var x := 2.32
	var at := Vector3(x,0,z+0.82)
	for i in 7:
		var paint := RED if i%2==0 else CREAM
		var p := Vector3(x+(i-3)*0.46,2.7,z+0.92)
		detail.box(p,Vector3(0.462,0.08,2.12),paint,0.29)
		detail.panel(p+Vector3(0,-0.45,1.02),0.46,0.32,paint)
	for s in [-1,1]:
		detail.box(at+Vector3(s*1.46,1.2,1),Vector3(0.1,2.4,0.1),TIMBER)
	_block(at+Vector3(0,1,0.18),Vector3(3,2,1.94))
	town.box(at+Vector3.UP*0.44,Vector3(2.8,0.88,1.1),TIMBER)
	detail.box(at+Vector3.UP*0.9,Vector3(3,0.13,1.26),Color("ac6f43"))
	match id:
		"smith":
			detail.box(at+Vector3.UP*1.16,Vector3(0.65,0.43,0.64),IRON)
			detail.box(at+Vector3.UP*1.48,Vector3(1.44,0.28,0.68),IRON)
			detail.panel(Vector3(-2.47,1.28,z+0.12),2.1,2.2,IRON)
			_sprite(town.frame*Vector3(-2.47,1.1,z+0.2),1.66,1.9,Color.RED)
		"shop":
			for j in 4:
				var p := at+Vector3(-1+j*0.36,1.53,0)
				detail.panel(p,0.14,1.08,Color("c0d5db"),0.14)
				detail.panel(p+Vector3(-0.08,0.54,0.02),0.25,0.2,GOLD,0.14)
			detail.leaf_ball(at+Vector3(0.82,1.31,0.04),Vector3(0.48,0.52,0.43),SLATE)
			for j in 3:
				var p := Vector3(-3.4+j,1.54,z+0.15)
				detail.panel(p,0.78,0.9,GOLD)
				detail.panel(p+Vector3.BACK*0.03,0.65,0.78,RED if j==1 else SLATE)
				detail.triangle(p+Vector3(-0.39,-0.44,0),p+Vector3(0.39,-0.44,0),p+Vector3(0,-0.85,0),GOLD)
		"tailor":
			detail.panel(Vector3(-2.46,1.4,z+0.05),2.4,2.2,IRON)
			for j in 2:
				var p := Vector3(-3.0+j,0.5,z+0.22)
				detail.drum(p,0.47,0.21,0.85,RED if j==0 else SLATE,8)
				detail.drum(p+Vector3.UP*0.85,0.2,0.38,0.59,CREAM,8)
				detail.drum(p+Vector3.UP*1.43,0.12,0.12,0.25,GOLD,6)
			for j in 5:
				detail.drum(at+Vector3(-1+j*0.49,0.95,0),0.2,0.2,0.85+0.2*cos(j),[RED,SLATE,GOLD,CREAM,GLASS][j],8)
		_:
			_blossoms(at+Vector3.UP*1.08,10)


func _press(z: float) -> void:
	detail.panel(Vector3(-3.62,1.08,z+0.08),1.58,2.16,TIMBER)
	detail.panel(Vector3(-3.62,1,z+0.11),1.29,2,Color("336573"))
	detail.panel(Vector3(-3.18,1,z+0.14),0.16,0.16,GOLD,0.65)
	var trim := ["b3261e","4b3fa8","2f7a3e","a8740a"]
	for i in 4:
		detail.panel(Vector3(0,3.33-i*0.069,z+0.49),9.7,0.065,Color(trim[i]))
	for side in [-1,1]:
		var x: float = side*2.43
		town.box(Vector3(x,2.6,z+0.41),Vector3(0.21,5.2,0.26),TIMBER)
		detail.leaf_ball(Vector3(x,5.36,z+0.41),Vector3(0.26,0.48,0.26),GOLD)
		detail.panel(Vector3(x*1.22,3.52,z+0.42),0.77,2.79,RED)
		detail.panel(Vector3(x*1.22,3.6,z+0.45),0.48,0.48,GOLD,PI/4)
		if side>0:
			detail.box(Vector3(3.7,0.72,z+0.28),Vector3(1.4,0.35,0.48),TIMBER)
			_blossoms(Vector3(3.7,1,z+0.43),6)
	town.box(Vector3(0,3.48,z+0.86),Vector3(4.56,3.48,0.13),RED,-0.28)
	detail.box(Vector3(0,3.51,z+0.95),Vector3(4.22,3.19,0.08),GOLD,-0.28)
	# Replaceable blank 4 x 3 m cloth, pitched up toward the camera.
	detail.box(Vector3(0,3.53,z+1.03),Vector3(4,3,0.07),Color("fff0c8"),-0.28)
	town.box(Vector3(0,5.24,z+0.42),Vector3(5.4,0.18,0.25),TIMBER)
	_block(Vector3(0,1,z+0.98),Vector3(3.6,2,1.82))
	var base := Vector3(0,0,z+1.15)
	town.box(base+Vector3.UP*0.44,Vector3(3.4,0.88,1.35),TIMBER)
	detail.box(base+Vector3.UP*0.91,Vector3(3.6,0.12,1.49),GOLD)
	detail.box(base+Vector3.UP*1.04,Vector3(1.6,0.11,1),CREAM)
	for side in [-1,1]:
		detail.box(base+Vector3(side*1.16,1.53,0),Vector3(0.16,1.3,0.26),IRON)
	for h in [1.39,2.12]:
		detail.box(base+Vector3.UP*h,Vector3(2.58,0.17,0.62),GOLD)
	detail.box(base+Vector3.UP*1.87,Vector3(0.23,1.1,0.26),IRON)
	detail.beam(base+Vector3(-0.69,2.25,0),base+Vector3(0.69,2.59,0),0.11,TIMBER)
	for side in [-1,1]:
		var hub := base+Vector3(side*1.23,1.18,0.83)
		for i in 12:
			detail.panel(hub+Vector3.RIGHT.rotated(Vector3.BACK,i*PI/6)*0.51,0.23,0.16,GOLD,i*PI/6)
		detail.frame = town.frame*Transform3D(Basis(Vector3.RIGHT,PI/2),hub)
		for i in 4:
			detail.drum(Vector3.UP*0.041*i,[0.51,0.39,0.2,0.11][i],[0.51,0.39,0.2,0.11][i],0.04,[GOLD,IRON,GOLD,TIMBER][i],12)
	detail.frame = town.frame


## Banner Press eaves: four THIN painted lines (Might, Arcana, Spirit, Grace), one stack per roof wing, just in
## front of the Tripo fascia (eave at ~3.0 m, z ~1.25 m in the bank's local frame; probed from the mesh).
const PRESS_TRIMS := ["b3261e", "4b3fa8", "2f7a3e", "a8740a"]


func _press_trims() -> void:
	for side in [-1, 1]:
		for i in 4:
			detail.panel(Vector3(side*3.38, 3.11 - i*0.042, 1.245), 1.9, 0.03, Color(PRESS_TRIMS[i]))


func _canopy(p: Vector3, scale: float) -> void:
	for j in 9:
		var offset := Vector3.RIGHT.rotated(Vector3.UP,2.4*j)*sqrt(j)*0.96
		offset.y = 2.3-j*0.29
		var tint := Color("54843f").lerp(Color("a6c949"),rng.randf())
		town.leaf_ball(p+offset*scale,Vector3(2.53,1.97,2.31)*scale,tint,8)
		if j>4:
			detail.beam(p-Vector3.UP*2.1,p+offset*scale,0.33,TIMBER)


func _lamp() -> void:
	_block(Vector3.UP*1.4,Vector3(0.44,2.8,0.44))
	town.box(Vector3.UP*1.32,Vector3(0.14,2.64,0.14),IRON)
	detail.drum(Vector3.ZERO,0.32,0.17,0.55,IRON,6)
	detail.drum(Vector3.UP*2.31,0.13,0.32,0.25,GOLD,6)
	# Lantern and cap in the shadow-casting town batch: the lamp throws a readable shadow on the paving.
	town.drum(Vector3.UP*2.56,0.25,0.32,0.63,Color("ffe397"),6)
	town.drum(Vector3.UP*3.19,0.42,0,0.44,IRON,6)
	for side in [-1,1]:
		detail.box(Vector3(side*0.24,2.88,0.1),Vector3(0.06,0.66,0.06),IRON)


func _street(radius: float, outer_path: float) -> void:
	for angle in [11,33,57,81,106,136,164,195,214,239,253,287,310,331,350]:
		town.frame = _radial(angle,outer_path-1.2)
		detail.frame = town.frame
		_lamp()
		if angle in [11,106,287,331]:
			_block(Vector3(1.91,0.53,0),Vector3(2.6,1.06,0.8))
			detail.box(Vector3(1.91,0.56,0),Vector3(2.6,0.16,0.8),Color("996137"))
			detail.box(Vector3(1.91,0.91,-0.36),Vector3(2.6,0.32,0.11),TIMBER)
			for x in [0.91,2.91]:
				detail.box(Vector3(x,0.32,0),Vector3(0.26,0.64,0.66),IRON)
		elif angle not in [164,195,214,253,239]:
			_block(Vector3(1.1,0.54,0),Vector3(1,1.08,1),true)
			detail.drum(Vector3(1.1,0,0),0.45,0.46,1,Color("9b633f"),8)
			for y in [0.16,0.8]:
				detail.drum(Vector3(1.1,y,0),0.48,0.48,0.1,IRON,8)
			_blossoms(Vector3(1.1,1.09,0),4)
	for angle in [106,161,207,282]:
		town.frame = _radial(angle,radius-3.65)
		detail.frame = town.frame
		_block(Vector3.UP*2,Vector3(1.25,4,1.25),true)
		town.drum(Vector3.ZERO,0.62,0.35,5,TIMBER,7)
		_canopy(Vector3.UP*4.6,0.76)
	for angle in [32,80,135,238,310,334]:
		detail.frame = _radial(angle,outer_path-0.85)
		for i in 17:
			var p := Vector3((i-8)*0.61,3.7+0.018*pow(i-8,2),0)
			var q := p+Vector3(0.61,0.018*(2*i-15),0)
			detail.triangle(p,q,p+Vector3(0.32,-0.72,0),[RED,CREAM,SLATE,GOLD][i%4])
		for side in [-1,1]:
			detail.beam(Vector3(side*5.1,4.98,0),Vector3(side*5.1,4.98,-4),0.055,TIMBER)
	for i in 68:
		detail.frame = _radial(9+i*5.09,radius-1.06)
		_blossoms(Vector3.UP*0.27,6)


func _fall(bearing: float, radius: float) -> void:
	water.frame = _radial(bearing,radius)
	var w := rng.randf_range(1.17,2.1)
	var drop := rng.randf_range(27,32)
	var path := [Vector3(0,0.06,0.12),Vector3(0,0.12,-0.94),Vector3(0,-0.19,-1.64),Vector3(0,-1.05,-2),Vector3(0,-drop,-3.4)]
	for j in 4:
		var v := Vector3.RIGHT*w
		water.quad(path[j]-v,path[j]+v,path[j+1]+v,path[j+1]-v,Color.WHITE)
	_sprite(water.frame*Vector3(0,-drop,-3.4),14,10,Color.BLUE)
	# Soft spray glow: a sunlit veil where the sheet breaks off the lip, and drifting spray halfway down.
	_sprite(water.frame*Vector3(0,-1.2,-2.4),w*2.6+1.2,2.6,Color(0,0,1,0.5))
	_sprite(water.frame*Vector3(0,-drop*0.55,-3.2),w*3.2+3.0,7.5,Color(0,0,1,0.5))


func _sprite(p: Vector3, w: float, h: float, kind: Color) -> void:
	# Each corner carries its centre as vertex position and the signed size in UV.
	for v in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(1,-1)]:
		effects.surface.set_uv(v*Vector2(w,h)/2)
		effects.surface.set_color(kind)
		effects.surface.set_normal(Vector3.UP)
		effects.surface.add_vertex(p)


func _horizon() -> void:
	for pos in [Vector3(-51,-9,-19),Vector3(55,-14,26),Vector3(35,-9,-64),Vector3(-21,-4,70)]:
		islands.frame = Transform3D(Basis.IDENTITY,pos)
		islands.drum(Vector3.DOWN*15,0.35,8,14,Color("80879f"),9)
		islands.drum(Vector3.DOWN,8,7.8,1,Color("85b37b"),9)
		if pos.x<0:
			for k in 5:
				var p := Vector3.RIGHT.rotated(Vector3.UP,k*TAU/5)*3.6
				var h := 6+2*cos(k*5)
				islands.drum(p,1.5,1.5,h,Color("c9c7bc"),7)
				islands.drum(p+Vector3.UP*h,1.86,0,4,Color("596787"),7)
			islands.drum(Vector3.ZERO,2,2,10,STONE,8)
			islands.drum(Vector3.UP*10,2.6,0,5,SLATE,8)
		else:
			for j in 6:
				islands.drum(Vector3.RIGHT.rotated(Vector3.UP,j)*4,1.7,0,5+2*sin(j),Color("518876"),7)
	# Distinct rings below the walking plane create parallax without particles.
	# Layer 3: a loose ring at the island's own height that drifts past the rim (Boss 2026-12-15).
	for layer in 4:
		var count := [13,16,12,8][layer] as int
		for i in count:
			var angle := TAU*i/count+layer*0.77
			var distance := [37.0,65.0,108.0,72.0][layer] as float
			var pos := Vector3.RIGHT.rotated(Vector3.UP,angle)*(distance+rng.randf_range(-3,5))
			pos.y = [-24.0,-16.0,-3.5,6.0][layer]+rng.randf_range(-6,5)
			var width: float = rng.randf_range(17,27)+[0,10,20,4][layer]
			_sprite(pos,width,width*rng.randf_range(0.29,0.53),Color.WHITE)
