extends Control

# CRATABLE rasterized from the bundled Barlow Black Italic at twice design size.
const FACE = preload("res://assets/art/login-wordmark.png")
const GRAIN_SHADER = preload("res://assets/shaders/wordmark_grains.gdshader")
const CELL := 4.0
const RADIUS := 48.0

var grains := MultiMeshInstance2D.new()
var homes := PackedVector2Array()
var offsets := PackedVector2Array()
var noise := PackedVector2Array()
var fit := 1.0
var origin := Vector2.ZERO
var pointer := Vector2.INF
var previous := Vector2.INF
var swipe := Vector2.ZERO

func _ready():
	grains.hide()
	add_child(grains)
	set_process(false)
	resized.connect(_layout)
	_layout()
	if OS.has_feature("web") and JavaScriptBridge.eval("window.matchMedia('(prefers-reduced-motion: reduce)').matches"):
		set_process_input(false)
		return
	get_window().mouse_exited.connect(_release)
	get_window().focus_exited.connect(_release)

func _layout():
	var extent := FACE.get_size() * 0.5
	fit = maxf(0.001, minf(size.x * 0.95 / extent.x, size.y * 0.78 / extent.y))
	origin = (size - extent * fit) * 0.5
	grains.position = origin
	grains.scale = Vector2.ONE * fit
	queue_redraw()

func _draw():
	if not grains.visible:
		draw_texture_rect(FACE, Rect2(origin, FACE.get_size() * (0.5 * fit)), false)

func _build_grains() -> bool:
	var mask := FACE.get_image()
	if mask == null or mask.is_empty(): return false
	var grid := Vector2i(FACE.get_size() / (2.0 * CELL))
	mask.resize(grid.x, grid.y, Image.INTERPOLATE_TRILINEAR)
	var random := RandomNumberGenerator.new()
	random.seed = 5143
	for y in grid.y:
		for x in grid.x:
			if mask.get_pixel(x, y).a <= 0: continue
			homes.append((Vector2(x, y) + Vector2(0.5, 0.5)) * CELL)
			noise.append(Vector2.from_angle(random.randf() * TAU) * random.randf_range(0.3, 1.0))
	offsets.resize(homes.size())
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * CELL
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = homes.size()
	for i in homes.size():
		var cell := (homes[i] / CELL).floor() / Vector2(grid)
		batch.set_instance_custom_data(i, Color(cell.x, cell.y, 0.0, 1.0))
		batch.set_instance_transform_2d(i, Transform2D(0.0, homes[i]))
	var shader_material := ShaderMaterial.new()
	shader_material.shader = GRAIN_SHADER
	shader_material.set_shader_parameter("grid_size", Vector2(grid))
	grains.material = shader_material
	grains.texture = FACE
	grains.multimesh = batch
	return true

func _input(event: InputEvent):
	if not event is InputEventMouseMotion or not is_visible_in_tree(): return
	var local := (make_input_local(event) as InputEventMouseMotion).position
	var point := (local - origin) / fit
	if not Rect2(Vector2.ZERO, FACE.get_size() * 0.5).grow(RADIUS).has_point(point):
		_release()
		return
	if grains.multimesh == null and not _build_grains():
		set_process_input(false)
		return
	if pointer.is_finite() and pointer != point:
		swipe = (point - pointer).limit_length(30.0)
	if not previous.is_finite(): previous = point
	pointer = point
	set_process(true)

func _release():
	pointer = Vector2.INF
	previous = Vector2.INF
	swipe = Vector2.ZERO
	set_process(grains.visible)

func _process(delta: float):
	var approach := 1.0 - exp(-20.0 * delta)
	var return_home := 1.0 - exp(-12.0 * delta)
	var travel := Vector2.ZERO
	if pointer.is_finite(): travel = pointer - previous
	var distance_sq := travel.length_squared()
	var displaced := false
	var moving := false
	for i in homes.size():
		var goal := Vector2.ZERO
		if pointer.is_finite():
			var nearest := pointer
			if distance_sq > 0.01:
				nearest = previous + travel * clampf((homes[i] - previous).dot(travel) / distance_sq, 0.0, 1.0)
			var away := homes[i] - nearest
			if away.length_squared() < RADIUS * RADIUS:
				var influence := 1.0 - smoothstep(0.0, RADIUS, away.length())
				goal = influence * (away.normalized() * 40.0 + noise[i] * 58.0 + swipe)
		var offset := offsets[i].lerp(goal, return_home if goal == Vector2.ZERO else approach)
		if offset.distance_squared_to(goal) < 0.012: offset = goal
		moving = moving or offset != goal
		displaced = displaced or offset != Vector2.ZERO
		if offset == offsets[i]: continue
		offsets[i] = offset
		var scatter := smoothstep(0.0, 22.0, offset.length())
		var scale_factor := 1.0 - scatter * (0.42 + 0.30 * noise[i].length())
		var pose := Transform2D(scatter * noise[i].x, Vector2.ONE * scale_factor, 0.0, homes[i] + offset)
		grains.multimesh.set_instance_transform_2d(i, pose)
	previous = pointer
	if grains.visible != displaced:
		grains.visible = displaced
		queue_redraw()
	if not moving and distance_sq < 0.01: set_process(false)
