extends Node3D
## Квартал у зебры школы №8. X вдоль Куркчі, Z от оси улицы в глубь двора.
const CAR := preload("res://assets/models/car_2103/car_2103.glb")
const PAINT := preload("res://assets/materials/car_paint.tres")
const REGION := preload("res://world/terrain/terrain3d_00_00.res")
const ROAD := preload("res://assets/materials/asphalt_worn.tres")
const WALL := preload("res://assets/materials/brick_red.tres")
const ROOF := preload("res://assets/materials/slate_plain.tres")
const BASE := preload("res://assets/materials/concrete_old.tres")
const FRAME := preload("res://assets/materials/paint_white.tres")
const GLASS := preload("res://assets/materials/glass.tres")
const TRIM := preload("res://assets/materials/metal_dark.tres")

const STEEL := preload("res://assets/materials/car_chrome.tres")
var _groups := {}
var _body := StaticBody3D.new()
var _heights: Image

func _ready() -> void:
	_heights = REGION.height_map
	_body.name = "Опора"
	add_child(_body)
	_clear_frontage(get_node("../StreetKurkchi"))
	_lot()
	_shop()
	_park("ВАЗ-2103", Vector2(6.7,23.3), -1.49, Color("842c35"), false)
	_park("ВАЗ-2102", Vector2(6.95,30.1), -1.925, Color("82b4c0"), true)
	for material in _groups:
		var mesh := MeshInstance3D.new()
		var tool: SurfaceTool = _groups[material]
		tool.set_material(material)
		mesh.mesh = tool.commit()
		add_child(mesh)
	_groups.clear()

func _clear_frontage(street: Node3D) -> void:
	# Номера узлов меняются при пересборке улицы, поэтому крайний столб ворот ищем по месту.
	var pillar: Node3D
	for node: Node3D in street.get_node("Школьная ограда").get_children():
		if node.name.begins_with("pillar_school") and Vector2(node.position.x - 361.38, node.position.z - 285.05).length() < 0.5:
			pillar = node
	_gate_tiles(pillar)
	# Оставляем крыльцо соседнего дома внутри его двора.
	var neighbor: Node3D = street.get_node("Дома/w775752656")
	neighbor.global_position -= global_basis.x * 2.5
	# Этот контур карты был заполнен типовым домом. Забор, ворота и деревья участка убирает tools/build_street.py (SHOP).
	var old := street.get_node_or_null("Дома/w775752655")
	if old: old.queue_free()
	for wall: CollisionShape3D in street.get_node("СтеныЗаборов").get_children():
		var p := to_local(wall.global_position)
		if wall.shape.size.x > 0.2 and p.z > 7.3 and p.z < 8.9 and p.x > -6.9 and p.x < 16.15:
			wall.queue_free()
	for node: MultiMeshInstance3D in street.get_node("Повторы").get_children():
		var mm := node.multimesh
		if not mm or absf(node.position.x-330)>51 or absf(node.position.z-300)>51: continue
		var keep: Array[Transform3D] = []
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			var p := to_local(node.to_global(t.origin))
			var entry := pillar.to_local(node.to_global(t.origin))
			if entry.x > -.24 and entry.x < 4.15 and entry.z > 0 and entry.z < 1.48: continue
			if node.name.begins_with("fence_"):
				p = to_local(node.to_global(t.origin + t.basis.x))
				if p.z > 8.1 and p.z < 8.9 and p.x > -7.3 and p.x < 16.2: continue
			elif p.z > 4.65 and p.z < 36 and p.x > -7.25 and p.x < 15.9: continue
			keep.append(t)
		if keep.size() == mm.instance_count: continue
		if keep.is_empty():
			node.hide()
			continue
		var clean := MultiMesh.new()
		clean.transform_format = MultiMesh.TRANSFORM_3D
		clean.mesh = mm.mesh
		clean.instance_count = keep.size()
		for i in keep.size(): clean.set_instance_transform(i,keep[i])
		node.multimesh = clean
	for id in ["kerb_white","kerb_grey","bed_soil"]:
		var part: MeshInstance3D = street.get_node("Дорога/"+id)
		var src := part.mesh
		if not src.get_aabb().intersects(AABB(Vector3(323,11,282),Vector3(45,10,37))): continue
		var arrays := src.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var valid := PackedInt32Array()
		var gate := pillar.global_transform.affine_inverse() * part.global_transform
		var changed := false
		if id == "bed_soil":
			for j in points.size():
				var v := gate * points[j]
				if v.x > -.16 and v.x < 1.48 and v.z > .05 and v.z < 1.47:
					v.x = -.16
					points[j] = gate.affine_inverse() * v
					changed = true
			arrays[Mesh.ARRAY_VERTEX] = points
		var local := global_transform.affine_inverse() * part.global_transform
		for i in range(0,indices.size(),3):
			var a := points[indices[i]]
			if a.z > 282 and a.z < 325:
				var mid := (a + points[indices[i+1]] + points[indices[i+2]])/3.0
				var entry := gate * mid
				if id.begins_with("kerb_") and entry.x > -.17 and entry.x < 4.15 and entry.z > .03 and entry.z < 1.49: continue
				var p: Vector3 = local * mid
				if p.x > -7.2 and p.x < 16.2 and p.z > 4.15 and p.z < 9.5: continue
			valid.append(indices[i])
			valid.append(indices[i+1])
			valid.append(indices[i+2])
		if not changed and valid.size() == indices.size(): continue
		arrays[Mesh.ARRAY_INDEX] = valid
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		replacement.surface_set_material(0,src.surface_get_material(0))
		part.mesh = replacement

# От столба до существующей плитки. У ворот и тротуара разные уклоны.
func _gate_tiles(pillar: Node3D) -> void:
	var t := global_transform.affine_inverse() * pillar.global_transform
	var tile := _surface(preload("res://assets/materials/paving.tres"))
	var corners := [Vector3(-.2,.045,-.23),Vector3(4.16,-.043,-.23),
		Vector3(4.16,-.016,1.48),Vector3(-.2,.068,1.48)]
	var faces := PackedVector3Array()
	for i in [0,1,2,0,2,3]:
		var v: Vector3 = t * corners[i]
		var world := to_global(v)
		tile.set_normal(Vector3.UP)
		tile.set_uv(Vector2(world.x,world.z))
		tile.add_vertex(v)
		faces.append(v)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var hit := CollisionShape3D.new()
	hit.shape = shape
	_body.add_child(hit)
	_box(Vector3(-.2,.005,.77),Vector3(.108,.29,1.37),preload("res://assets/materials/kerb_white.tres"),false,t)

func _ground(x: float,z: float) -> float:
	var p := to_global(Vector3(x,0,z))
	var u := floori(p.x)
	var v := floori(p.z)
	return lerpf(lerpf(_heights.get_pixel(u,v).r,_heights.get_pixel(u+1,v).r,p.x-u),
		lerpf(_heights.get_pixel(u,v+1).r,_heights.get_pixel(u+1,v+1).r,p.x-u),p.z-v)-global_position.y

func _top(x: float,z: float) -> float:
	# Въезд вровень с дорогой, дальше небольшой уклон до ровной площадки.
	var level := 0.25 - maxf(x-9.0,0.0)*0.024 + maxf(-x,0.0)*0.024
	return lerpf(_ground(x,z)+0.045,maxf(level,_ground(x,z)+0.115),smoothstep(4.48,6.1,z))

func _yard_surface() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D road : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D breaks : repeat_enable, filter_linear_mipmap;
uniform sampler2D gravel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D road_n : repeat_enable, filter_linear_mipmap;
void fragment() {
	vec3 c = texture(breaks, UV * .226).rgb;
	vec3 grit = texture(gravel, UV * .72).rgb;
	float wear = COLOR.r + (c.b-.65)*.24 + (grit.r-.4)*.26 + c.g*.1;
	float slag = smoothstep(.44,.55,wear);
	vec3 old = texture(road, UV*.115).rgb * vec3(.73,.68,.59);
	old *= 1.0 - .78*max(c.r,c.g*.78);
	vec3 loose = grit * vec3(.91,.76,.61);
	ALBEDO = mix(old,loose,slag) * (.66+.34*smoothstep(.0,.11,abs(wear-.47)));
	NORMAL_MAP = mix(texture(road_n,UV*.65).rgb,texture(gravel_n,UV*.72).rgb,slag);
	ROUGHNESS = .97;
}
"""
	mat.shader = shader
	mat.set_shader_parameter("road",ROAD.albedo_texture)
	mat.set_shader_parameter("road_n",ROAD.normal_texture)
	mat.set_shader_parameter("breaks",preload("res://assets/textures/track_cracks.png"))
	mat.set_shader_parameter("gravel",preload("res://assets/textures/gravel_stones.png"))
	mat.set_shader_parameter("gravel_n",preload("res://assets/textures/gravel_stones_n.png"))
	return mat

func _lot() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.frequency = .19
	for i in range(-15,32):
		for j in range(9,72):
			if i < -14 and (j < 17 or j > 30): continue
			if i < -13 and j > 41: continue
			if i < -12 and j > 43: continue
			if i < -5 and j > 54: continue
			for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
				var p: Vector2 = (Vector2(i,j)+corner)*0.5
				var wear := .56 + noise.get_noise_2dv(p)*.85 - smoothstep(17,24,p.y)*.45
				tool.set_color(Color(clampf(wear,0,1),0,0))
				tool.set_uv(p)
				tool.set_uv2(p)
				tool.add_vertex(Vector3(p.x,_top(p.x,p.y),p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(_yard_surface())
	var asphalt := MeshInstance3D.new()
	asphalt.name = "Асфальт"
	asphalt.mesh = tool.commit()
	add_child(asphalt)
	var hit := CollisionShape3D.new()
	hit.shape = asphalt.mesh.create_trimesh_shape()
	_body.add_child(hit)
	# Закрываем торцы покрытия там, где газон ниже парковки.
	var rim := [Vector2(-7,4.5),Vector2(-7,8.5),Vector2(-7.5,8.5),Vector2(-7.5,15.5),Vector2(-7,15.5),Vector2(-7,21),Vector2(-6.5,21),Vector2(-6.5,22),Vector2(-6,22),Vector2(-6,27.5),
		Vector2(-2.5,27.5),Vector2(-2.5,36),Vector2(16,36),Vector2(16,4.5)]
	for k in range(1,rim.size()):
		var start: Vector2 = rim[k-1]
		var step: Vector2 = (rim[k]-start).normalized() * 0.5
		for j in roundi(start.distance_to(rim[k])*2):
			var p := start + step*(j+0.5)
			_box(Vector3(p.x,_top(p.x,p.y)-0.31,p.y),Vector3(absf(step.x)+.025,.6,absf(step.y)+.025),BASE)
	for i in 6:
		var z := 12.8+i*3.65
		_box(Vector3(15.75,_top(15.75,z),z),Vector3(.18,.22,3.62),BASE,true)

func _shop() -> void:
	# Фасад на отметке 21.5 м от оси Куркчи. Дальний торец склада остаётся на месте.
	var front := Transform3D(Basis.IDENTITY, Vector3(-1.6,0,21.5))
	var rear := Transform3D(Basis(Vector3.UP,-0.098),Vector3(-4.75,-0.18,46.1))
	_wing(front.translated_local(Vector3(0,0,7)),9.6,14,6.1,2.12)
	_wing(rear,7.05,21.5,3.48,1.18)
	for z in [-7.4,-3.6,0.2,4.0,7.8]:
		_window(rear,z,2.36,3.54,1.92)
	for z in [2.05,5.35,8.65,11.95]:
		_window(front,z,2.25,4.82,2.50)
		_window(front,z,1.38,4.82,4.92)
		_window(front.rotated_local(Vector3.UP,PI),-z,1.38,4.82,4.92)
		_window(front.rotated_local(Vector3.UP,PI),-z,2.25,4.82,2.50)
	var raised := front.translated_local(Vector3(0,.56,0))
	var board := FRAME.duplicate() as StandardMaterial3D
	board.albedo_color = Color("e6cc98")
	for side in [-1,1]:
		# Три пары узких окон под скатами.
		for dx in [.52,2.46,3.42]:
			var h: float = 2.48 if dx < 1 else 1.65
			var x: float = side*dx
			_box(Vector3(x,4.28+h/2,-.045),Vector3(.68,h,.12),BASE,false,front)
			_box(Vector3(x,4.28+h/2,-.116),Vector3(.59,h-.11,.034),GLASS,false,front)
			_box(Vector3(x,5.18,-.14),Vector3(.61,.052,.04),BASE,false,front)
			_box(Vector3(x,4.26,-.12),Vector3(.76,.064,.24),BASE,false,front)
		var center: float = side*2.85
		_box(Vector3(center,1.96,-.065),Vector3(2.42,1.88,.15),TRIM,false,raised)
		var pane := GLASS.duplicate() as StandardMaterial3D
		pane.emission_enabled = true
		pane.emission = Color("ffebc5") if side > 0 else Color("fff3dc")
		pane.emission_energy_multiplier = .19 if side > 0 else .44
		for j in [-1,0,1]:
			_box(Vector3(center+j*.774,1.96,-.15),Vector3(.71,1.74,.048),pane,false,raised)
		# В нижней части витрин видны полки с товарами.
		for row in 2:
			var y := 1.18+row*.43
			_box(Vector3(center,y,-.185),Vector3(2.27,.046,.026),TRIM,false,raised)
			for k in 12:
				if (k+row)%5==0: continue
				var h := .12+.035*((k*3+row)%5)
				var item: Material = [WALL,BASE,TRIM][(k+row)%3]
				_box(Vector3(center-.99+k*.18,y+h*.5,-.183),Vector3(.134,h,.018),item,false,raised)
		_box(Vector3(center,1.01,-.16),Vector3(2.52,.092,.31),BASE,false,raised)
		_box(Vector3(center,3.04,-.43),Vector3(3.14,.14,.95),TRIM,false,raised)
		# Единственная входная группа, под металлическим козырьком.
		_box(Vector3(side*.63,1.75,-.13),Vector3(1.25,2.5,.25),TRIM,false,raised)
		_box(Vector3(side*.63,1.88,-.27),Vector3(1.09,2.03,.04),GLASS,false,raised)
		_box(Vector3(side*.15,1.62,-.34),Vector3(.045,.5,.08),STEEL,false,raised)
		var slope := raised.translated_local(Vector3(side*.84,3.35,-1.03)).rotated_local(Vector3.BACK,-side*.39)
		_box(Vector3.ZERO,Vector3(1.84,.12,2.2),TRIM,false,slope)
		_box(Vector3(0,0,-1.11),Vector3(1.84,.084,.06),BASE,false,slope)
		_box(Vector3(side*1.48,1.8,-1.81),Vector3(.085,2.61,.085),TRIM,true,raised)
	_box(Vector3(0,3,-2.12),Vector3(3.36,.068,.07),BASE,false,raised)
	_porch(front)
	_yard_fence()
	_box(Vector3(2.92,3.38,-.09),Vector3(2.68,.47,.14),board,false,raised)
	_sign("ПРОДУКТИ",raised,Vector3(2.92,3.38,-.18),PI,.0056)
	_box(Vector3(1.1,4.52,8),Vector3(.65,1.87,.59),WALL,false,rear)
	_box(Vector3(1.1,5.46,8),Vector3(.76,.11,.73),BASE,false,rear)

func _yard_fence() -> void:
	const PANEL := preload("res://assets/models/yard/fence_concrete.glb")
	const WHITE := preload("res://assets/materials/whitewash_old.tres")
	var start := Vector3(-7.54,.43,8.54)
	var end := Vector3(-6.34,.43,21.56)
	var span := end-start
	var tr := Transform3D(Basis(Vector3.UP,-atan2(span.z,span.x)),start)
	var width := span.length()/5
	for i in 5:
		var panel := PANEL.instantiate() as Node3D
		add_child(panel)
		panel.transform = tr.translated_local(Vector3(width*i,0,0)).scaled_local(Vector3(width/4,.76,1))
		for piece in panel.find_children("*","MeshInstance3D",true,false):
			piece.material_override = WHITE
	for i in 6:
		_box(Vector3(width*i,.77,0),Vector3(.19,2.34,.29),WHITE,false,tr)
		_box(Vector3(width*i,1.96,0),Vector3(.24,.07,.34),WHITE,false,tr)
	_collision(tr.translated_local(Vector3(span.length()/2,.81,0)),Vector3(span.length(),2.22,.25))

func _porch(front: Transform3D) -> void:
	const BLACK := preload("res://assets/materials/paint_black.tres")
	const STONE := preload("res://assets/materials/concrete.tres")
	const RISE := .15
	const RUN := .34
	const TOP := 1.06
	const DEPTH := 2.04
	# Пятая ступень переходит в площадку у дверей.
	_box(Vector3(0,TOP*.5,-DEPTH*.5),Vector3(3.28,TOP,DEPTH),BASE,true,front)
	for i in 5:
		var y := TOP-i*RISE
		var z := -DEPTH+(0.5-i)*RUN
		if i > 0:
			_box(Vector3(0,y*.5,z),Vector3(3.28,y,RUN),BASE,false,front)
		_box(Vector3(0,y-.022,z-.014),Vector3(3.31,.048,RUN+.03),STONE,false,front)
	# Непрерывный уклон для капсулы игрока, без вертикальных зацепов.
	var length := Vector2(RUN,RISE).length()*5
	var mid := Vector3(0,TOP-2.5*RISE,-DEPTH-2.5*RUN)
	var ramp := front.translated_local(mid).rotated_local(Vector3.RIGHT,-atan2(RISE,RUN))
	_collision(ramp.translated_local(Vector3(0,-.08,0)),Vector3(3.26,.16,length))
	for side in [-1,1]:
		var x: float = side*1.52
		for i in 5:
			_box(Vector3(x,TOP-i*RISE+.46,-DEPTH-i*RUN+.055),Vector3(.048,.94,.048),BLACK,false,front)
		for height in [.37,.94]:
			var bar := ramp.translated(Vector3(x,height,0))
			_box(Vector3.ZERO,Vector3(.058,.055,length),BLACK,false,bar)
			_box(Vector3(x,TOP+height,-DEPTH*.5),Vector3(.058,.055,DEPTH),BLACK,false,front)
		for i in 5:
			_box(Vector3(x,TOP+.46,-.24-i*.35),Vector3(.04,.94,.04),BLACK,false,front)
		_collision(front.translated_local(Vector3(x,TOP+.46,-DEPTH*.5)),Vector3(.07,.94,DEPTH))
		_collision(ramp.translated(Vector3(x,.46,0)),Vector3(.07,.89,length))

func _wing(t: Transform3D,w: float,d: float,eave: float,rise: float) -> void:
	_box(Vector3(0,eave/2,0),Vector3(w,eave,d),WALL,true,t)
	_box(Vector3(0,0,0),Vector3(w+.09,1.06,d+.09),BASE,false,t)
	var pitch := atan2(rise,w*.5)
	for side in [-1,1]:
		var transform_roof := t.translated_local(Vector3(side*(w*.25+.13),eave+rise*.5-.13*tan(pitch),0)).rotated_local(Vector3.BACK,-side*pitch)
		_box(Vector3.ZERO,Vector3((w*.5+.35)/cos(pitch),.128,d+.58),ROOF,false,transform_roof)
		_box(Vector3(side*(w*.5+.28),eave-.094,0),Vector3(.13,.15,d+.56),BASE,false,t)
		var z: float = side*d*.5
		var tool := _surface(WALL)
		for v in [Vector3(-side*w*.5,eave,z),Vector3(0,eave+rise,z),Vector3(side*w*.5,eave,z)]:
			tool.set_normal(t.basis.z*side)
			tool.set_uv(Vector2(v.x,-v.y))
			tool.add_vertex(t*v)
	_box(Vector3(0,eave+rise+.04,0),Vector3(.22,.11,d+.59),BASE,false,t)

func _window(t: Transform3D,z: float,width: float,x: float,y: float) -> void:
	_box(Vector3(x,y,z),Vector3(.083,1.82,width),FRAME,false,t)
	_box(Vector3(x+.05,y,z),Vector3(.036,1.68,width-.14),GLASS,false,t)
	for k in [-1,1]:
		_box(Vector3(x+.08,y,z+k*width/6),Vector3(.04,1.68,.044),FRAME,false,t)
	_box(Vector3(x+.08,y+.5,z),Vector3(.045,.054,width),FRAME,false,t)
	_box(Vector3(x+.08,y-.9,z),Vector3(.22,.08,width+.11),BASE,false,t)

func _sign(title: String,t: Transform3D,p: Vector3,yaw: float,pixel: float) -> void:
	var label := Label3D.new()
	label.transform = t*Transform3D(Basis(Vector3.UP,yaw),p)
	label.text = title
	label.font_size = 64
	label.pixel_size = pixel
	label.outline_size = 0
	label.double_sided = false
	label.modulate = Color("54251d")
	label.visibility_range_end = 115
	add_child(label)

func _surface(mat: Material) -> SurfaceTool:
	if not _groups.has(mat):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[mat] = tool
	return _groups[mat]

func _box(p: Vector3,size: Vector3,mat: Material,solid := false,t := Transform3D.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	var tr := t.translated_local(p)
	var arr := box.surface_get_arrays(0)
	var tool := _surface(mat)
	for k in arr[Mesh.ARRAY_INDEX]:
		var vertex: Vector3 = arr[Mesh.ARRAY_VERTEX][k]
		var normal: Vector3 = arr[Mesh.ARRAY_NORMAL][k]
		var uv := Vector2(vertex.x,-vertex.y)
		if absf(normal.x) > .5: uv = Vector2(vertex.z,-vertex.y)
		if absf(normal.y) > .5: uv = Vector2(vertex.x,vertex.z)
		tool.set_normal(tr.basis*normal)
		tool.set_uv(uv)
		tool.add_vertex(tr*vertex)
	if solid: _collision(tr,size)

func _collision(tr: Transform3D,size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = tr
	_body.add_child(node)

func _park(title: String,p: Vector2,angle: float,colour: Color,wagon: bool) -> void:
	var car: Node3D = CAR.instantiate()
	car.name = title
	add_child(car)
	var basis := Basis(Vector3.UP,angle)
	var tr := Transform3D(basis,Vector3(p.x,_top(p.x,p.y),p.y))
	car.transform = tr
	var paint := PAINT.duplicate() as StandardMaterial3D
	paint.albedo_color = colour
	var shell: MeshInstance3D = car.get_node("Body")
	for i in shell.mesh.get_surface_count():
		if shell.mesh.surface_get_material(i) == PAINT:
			shell.set_surface_override_material(i,paint)
	_collision(tr.translated_local(Vector3(0,.52,-.2)),Vector3(1.59,.66,3.98))
	_collision(tr.translated_local(Vector3(0,1.08,-.43)),Vector3(1.35,.55,2.1))
	if not wagon: return
	# Универсал на базе общей модели: удлинённая крыша, багажная дверь и боковые стёкла.
	_box(Vector3(0,1.374,-1.47),Vector3(1.23,.093,1.21),paint,false,tr)
	_box(Vector3(0,1.087,-2.015),Vector3(1.27,.495,.09),paint,false,tr)
	_box(Vector3(0,1.1,-2.068),Vector3(1.15,.382,.018),GLASS,false,tr)
	_box(Vector3(0,.867,-2.04),Vector3(1.43,.08,.105),STEEL,false,tr)
	_box(Vector3(0,.85,-1.66),Vector3(1.42,.099,.83),paint,false,tr)
	for side in [-1,1]:
		var tilt := tr.translated_local(Vector3(side*.654,1.109,-1.56)).rotated_local(Vector3.BACK,side*.21)
		_box(Vector3.ZERO,Vector3(.058,.49,.95),paint,false,tilt)
		_box(Vector3(side*.032,0,0),Vector3(.015,.39,.79),GLASS,false,tilt)
		_box(Vector3(side*.515,1.509,-.98),Vector3(.032,.032,1.76),STEEL,false,tr)
		for z in [-1.76,-.22]:
			_box(Vector3(side*.515,1.456,z),Vector3(.042,.122,.042),STEEL,false,tr)
			_box(Vector3(0,1.521,z),Vector3(1.09,.035,.038),STEEL,false,tr)
	_collision(tr.translated_local(Vector3(0,1.08,-1.77)),Vector3(1.31,.57,.65))
