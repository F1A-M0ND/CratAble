extends Control

# A text face, not a generated/uploaded image. No minimum size or mouse capture:
# the same card can be resized, drawn, stacked and inspected like an image card.
const FONT = preload("res://assets/fonts/NotoSansThai.ttf")
var card_data: Dictionary = {}
var fit_aspect := true
var title := "UntitledCard"
var font_size := 16
var face_rect := Rect2()
var text_rect := Rect2()
var paragraph := TextParagraph.new()

static func image_path(data: Dictionary) -> String:
	for source in [data, data.get("stats", {})]:
		if not source is Dictionary: continue
		for key in ["image_url", "image_path"]:
			var path = source.get(key)
			if path is String and not path.is_empty(): return path
	return ""

static func show_on(target: Control, data: Dictionary, keep_aspect: bool = true):
	var face = target.get_node_or_null("CardNameFace")
	if face == null:
		face = load("res://scripts/CardNameFace.gd").new()
		face.name = "CardNameFace"
		target.add_child(face)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.card_data = data.duplicate(true)
	face.fit_aspect = keep_aspect
	face.title = str(data.get("name", "")).strip_edges()
	if face.title.is_empty(): face.title = "UntitledCard"
	face.show()
	face._layout_text()
	return face

static func clear(target: Control):
	var face = target.get_node_or_null("CardNameFace")
	if face != null: face.hide()

static func active(target: Control) -> bool:
	var face = target.get_node_or_null("CardNameFace")
	return face != null and face.visible

func _init():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(_layout_text)

func _layout_text():
	if size.x < 1 or size.y < 1: return
	var face_size := size
	if fit_aspect:
		var stats = card_data.get("stats", card_data)
		if not stats is Dictionary: stats = card_data
		var dimensions := Vector2(maxf(1, float(stats.get("card_width", 80))), maxf(1, float(stats.get("card_height", 120))))
		face_size = dimensions * minf(size.x / dimensions.x, size.y / dimensions.y)
	face_rect = Rect2((size - face_size) / 2, face_size).grow(-1)
	var padding := maxf(1, minf(face_size.x, face_size.y) * 0.10)
	text_rect = face_rect.grow(-padding)
	var low := 1
	var high := clampi(int(minf(face_size.x * 0.23, face_size.y * 0.20)), 1, 96)
	font_size = 1
	# Fit whole words first; very long words and Thai can wrap within the word.
	while low <= high:
		var candidate := (low + high) / 2
		_shape(candidate)
		var fits := paragraph.get_size().y <= text_rect.size.y
		for line in paragraph.get_line_count():
			fits = fits and paragraph.get_line_width(line) <= text_rect.size.x + 0.1
		if fits:
			font_size = candidate
			low = candidate + 1
		else:
			high = candidate - 1
	_shape(font_size)
	queue_redraw()

func _shape(point_size: int):
	paragraph.clear()
	paragraph.alignment = HORIZONTAL_ALIGNMENT_CENTER
	paragraph.width = maxf(1, text_rect.size.x)
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(title, FONT, point_size)

func _draw():
	if face_rect.size.x <= 0 or face_rect.size.y <= 0: return
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e5f3ff")
	style.border_color = Color("74b9ec")
	style.set_border_width_all(maxi(1, int(minf(face_rect.size.x, face_rect.size.y) * 0.018)))
	style.set_corner_radius_all(maxi(1, int(minf(face_rect.size.x, face_rect.size.y) * 0.055)))
	style.draw(get_canvas_item(), face_rect)
	var origin := text_rect.position + Vector2(0, maxf(0, (text_rect.size.y - paragraph.get_size().y) / 2))
	paragraph.draw(get_canvas_item(), origin, Color("162d4a"))
