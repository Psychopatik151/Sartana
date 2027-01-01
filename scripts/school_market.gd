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
const GREEN := preload("res://assets/materials/metal_green.tres")
const WOOD := preload("res://assets/materials/wood_light.tres")
const PAVING := preload("res://assets/materials/paving.tres")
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
	_park("ВАЗ-2103", Vector2(4.9,13.4), -1.49, Color("842c35"), false)
	_park("ВАЗ-2102", Vector2(5.1,21.65), -1.925, Color("82b4c0"), true)
	for material in _groups:
		var mesh := MeshInstance3D.new()
		var tool: SurfaceTool = _groups[material]
		tool.set_material(material)
		mesh.mesh = tool.commit()
		add_child(mesh)
	_groups.clear()

func _clear_frontage(street: Node3D) -> void:
	# Этот контур карты был заполнен типовым домом и частным двором.
	for path in ["Дома/w775752655","Заборы/gate_green","Заборы/wicket_green","Деревья/tree_cherry18","Деревья/tree_cherry50"]:
		var old := street.get_node_or_null(path)
		if old: old.queue_free()
	for wall: CollisionShape3D in street.get_node("СтеныЗаборов").get_children():
		var p := to_local(wall.global_position)
		if p.z > 7.3 and p.z < 8.9 and p.x > -6.9 and p.x < 16.15:
			wall.queue_free()
	for node: MultiMeshInstance3D in street.get_node("Повторы").get_children():
		var mm := node.multimesh
		if not mm or absf(node.position.x-330)>51 or absf(node.position.z-300)>51: continue
		var keep: Array[Transform3D] = []
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			var p := to_local(node.to_global(t.origin))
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
	for id in ["gas_pipe","kerb_white","kerb_grey","bed_soil"]:
		var part: MeshInstance3D = street.get_node("Дорога/"+id)
		var src := part.mesh
		if not src.get_aabb().intersects(AABB(Vector3(323,11,286),Vector3(32,10,37))): continue
		var arrays := src.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var valid := PackedInt32Array()
		var local := global_transform.affine_inverse() * part.global_transform
		for i in range(0,indices.size(),3):
			var a := points[indices[i]]
			if a.z > 283 and a.z < 325:
				var p: Vector3 = local * ((a + points[indices[i+1]] + points[indices[i+2]])/3.0)
				if p.x > -7.2 and p.x < 16.2 and p.z > 4.15 and p.z < 9.5: continue
			valid.append(indices[i])
			valid.append(indices[i+1])
			valid.append(indices[i+2])
		if valid.size() == indices.size(): continue
		arrays[Mesh.ARRAY_INDEX] = valid
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		replacement.surface_set_material(0,src.surface_get_material(0))
		part.mesh = replacement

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

func _lot() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-14,32):
		for j in range(9,72):
			if i < -12 and j > 22: continue
			if i < -5 and j > 54: continue
			for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
				var p: Vector2 = (Vector2(i,j)+corner)*0.5
				tool.set_uv(p)
				tool.set_uv2(p)
				tool.add_vertex(Vector3(p.x,_top(p.x,p.y),p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(ROAD)
	var asphalt := MeshInstance3D.new()
	asphalt.name = "Асфальт"
	asphalt.mesh = tool.commit()
	add_child(asphalt)
	var hit := CollisionShape3D.new()
	hit.shape = asphalt.mesh.create_trimesh_shape()
	_body.add_child(hit)
	# Закрываем торцы покрытия там, где газон ниже парковки.
	var rim := [Vector2(-7,4.5),Vector2(-7,11.5),Vector2(-6,11.5),Vector2(-6,27.5),
		Vector2(-2.5,27.5),Vector2(-2.5,36),Vector2(16,36),Vector2(16,4.5)]
	for k in range(1,rim.size()):
		var start: Vector2 = rim[k-1]
		var step: Vector2 = (rim[k]-start).normalized() * 0.5
		for j in roundi(start.distance_to(rim[k])*2):
			var p := start + step*(j+0.5)
			_box(Vector3(p.x,_top(p.x,p.y)-0.31,p.y),Vector3(absf(step.x)+.025,.6,absf(step.y)+.025),BASE)
	for i in 8:
		var z := 11.6 + i*2.85
		for x in [2.94,6.91]:
			_box(Vector3(x,_top(x,z)+0.005,z),Vector3(0.54,0.008,0.064),BASE)
	for i in 6:
		var z := 12.8+i*3.65
		_box(Vector3(15.75,_top(15.75,z),z),Vector3(.18,.22,3.62),BASE,true)

func _shop() -> void:
	# Фронтон к дороге, витрины и вход на длинной стороне к парковке.
	var front := Transform3D(Basis(Vector3.UP,-0.047),Vector3(-3.11,0,18.05))
	_wing(front,6.65,17.4,3.98)
	var rear := Transform3D(Basis(Vector3.UP,-0.098),Vector3(-4.32,-0.18,41.8))
	_wing(rear,7.05,30.05,3.48)
	_box(Vector3(0,0.29,0),Vector3(1.95,0.19,17.6),PAVING,true,front.translated_local(Vector3(4.28,0,0)))
	for z in [-6.25,-2.58,3.7,6.77]:
		_window(front,z,2.52)
	for z in [-11.2,-7.3,1.8,5.6,10.3]:
		_window(rear,z,2.36)
	for x in [-1.52,1.52]:
		_box(Vector3(x,1.97,-8.72),Vector3(1.86,1.66,0.08),FRAME,false,front)
		_box(Vector3(x,1.97,-8.77),Vector3(1.73,1.51,0.04),GLASS,false,front)
		_box(Vector3(x,1.97,-8.8),Vector3(.06,1.57,.04),FRAME,false,front)
	_box(Vector3(3.42,1.55,.61),Vector3(.14,2.37,1.88),FRAME,false,front)
	for z in [.18,1.04]:
		_box(Vector3(3.505,1.69,z),Vector3(.05,1.91,.775),GLASS,false,front)
		_box(Vector3(3.56,1.41,z),Vector3(.06,.046,.64),STEEL,false,front)
	_box(Vector3(4.17,2.98,.61),Vector3(1.94,.104,3.28),GREEN,false,front)
	_box(Vector3(5.1,2.85,.61),Vector3(.085,.24,3.28),GREEN,false,front)
	for z in [-.93,2.15]:
		_box(Vector3(4.94,1.64,z),Vector3(.068,2.57,.068),GREEN,true,front)
	for z in [-8.65,8.65]:
		_box(Vector3(3.47,2.02,z),Vector3(.09,3.64,.09),BASE,false,front)
	_box(Vector3(3.42,3.51,.61),Vector3(.13,.74,5.8),GREEN,false,front)
	_sign("П Р О Д У К Т И",front,Vector3(3.5,3.51,.61),PI/2,.0076)
	_box(Vector3(0,3.43,-8.78),Vector3(5.15,.74,.1),GREEN,false,front)
	_sign("ПРОДУКТИ",front,Vector3(0,3.43,-8.85),PI,.0084)
	for z in [-2.7,6.0]:
		_box(Vector3(4.73,.58,z),Vector3(.54,.42,1.67),BASE,true,front)
		for j in 5:
			var flowers := preload("res://assets/models/vegetation/flowers_clump.glb").instantiate()
			add_child(flowers)
			flowers.transform = front * Transform3D(Basis(Vector3.UP,j*1.5).scaled(Vector3.ONE*.72),Vector3(4.73,.78,z-.62+.31*j))
	_box(Vector3(3.73,1.48,-3.3),Vector3(.24,2.7,2.11),GREEN,false,rear)
	_box(Vector3(3.73,1.48,-3.3),Vector3(.27,2.7,.048),TRIM,false,rear)
	_box(Vector3(1.1,4.52,8),Vector3(.65,1.87,.59),WALL,false,rear)
	_box(Vector3(1.1,5.46,8),Vector3(.76,.11,.73),BASE,false,rear)

func _wing(t: Transform3D,w: float,d: float,eave: float) -> void:
	_box(Vector3(0,eave/2,0),Vector3(w,eave,d),WALL,true,t)
	_box(Vector3(0,0,0),Vector3(w+.09,1.06,d+.09),BASE,false,t)
	var rise := w*.168
	for side in [-1,1]:
		var transform_roof := t.translated_local(Vector3(side*(w*.25+.13),eave+rise*.5-.04,0)).rotated_local(Vector3.BACK,-side*.324)
		_box(Vector3.ZERO,Vector3((w*.5+.35)*1.055,.128,d+.58),ROOF,false,transform_roof)
		_box(Vector3(side*(w*.5+.28),eave-.094,0),Vector3(.13,.15,d+.56),BASE,false,t)
		var z: float = side*d*.5
		var tool := _surface(WALL)
		for v in [Vector3(-side*w*.5,eave,z),Vector3(0,eave+rise,z),Vector3(side*w*.5,eave,z)]:
			tool.set_normal(t.basis.z*side)
			tool.set_uv(Vector2(v.x,-v.y))
			tool.add_vertex(t*v)
	_box(Vector3(0,eave+rise+.04,0),Vector3(.22,.11,d+.59),BASE,false,t)

func _window(t: Transform3D,z: float,width: float) -> void:
	var x := 3.34 if t.origin.z < 24 else 3.54
	_box(Vector3(x,1.92,z),Vector3(.083,1.82,width),FRAME,false,t)
	_box(Vector3(x+.05,1.92,z),Vector3(.036,1.68,width-.14),GLASS,false,t)
	for k in [-1,1]:
		_box(Vector3(x+.08,1.92,z+k*width/6),Vector3(.04,1.68,.044),FRAME,false,t)
	_box(Vector3(x+.08,2.42,z),Vector3(.045,.054,width),FRAME,false,t)
	_box(Vector3(x+.08,1.02,z),Vector3(.22,.08,width+.11),BASE,false,t)

func _sign(title: String,t: Transform3D,p: Vector3,yaw: float,pixel: float) -> void:
	var label := Label3D.new()
	label.transform = t*Transform3D(Basis(Vector3.UP,yaw),p)
	label.text = title
	label.font_size = 64
	label.pixel_size = pixel
	label.outline_size = 1
	label.double_sided = false
	label.modulate = Color("fff1cb")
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
