extends ScrollContainer

signal chosen(depth: int)

const Piles = preload("res://scripts/CardPiles.gd")
const Preview = preload("res://scripts/DeckTopPreview.gd")
const TILE := Vector2(126, 186)
const PAD := 12
var grid := preload("res://scripts/DeckViewerGrid.gd").new()
var card_count := 0
var edge_scroll := 0.0

func populate(table, target: Control, source: Control, order: Array):
	card_count = order.size()
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	focus_mode = Control.FOCUS_ALL
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, PAD)
	add_child(margin)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	margin.add_child(grid)
	# The first image is the next card drawn. Keep one tile for every copy.
	if target.get_meta("component_category") == "deck":
		var by_ref := {}
		for i in card_count:
			var ref := str(order[card_count - i - 1])
			if not by_ref.has(ref): by_ref[ref] = []
			by_ref[ref].append(_tile("การ์ด"))
		for ref in by_ref:
			Preview.resolve_reference(ref, table.get_node("/root/SupabaseService"), _show_cards.bind(table, by_ref[ref]))
	else:
		var members := Piles.members(target, source)
		members.reverse()
		for card in members:
			var tile := _tile("การ์ด")
			tile.get_node("Art").texture = card.texture
			_show_cards(card.get_meta("card_data", {}), table, [tile])
	if card_count == 0: _tile("วางการ์ดใบแรกที่นี่")
	resized.connect(_layout)
	_layout()

func _tile(caption: String) -> VBoxContainer:
	var tile := VBoxContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = TILE
	tile.size = TILE
	var art := TextureRect.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.custom_minimum_size.y = 154
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.add_child(art)
	var blank := Label.new()
	blank.name = "Placeholder"
	blank.text = "+" if card_count == 0 else "ไม่มีภาพ"
	blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	blank.add_theme_color_override("font_color", Color("#a6bed4"))
	var well := StyleBoxFlat.new()
	well.bg_color = Color("#162d43")
	well.border_color = Color("#42647f")
	well.set_border_width_all(1)
	well.set_corner_radius_all(5)
	blank.add_theme_stylebox_override("normal", well)
	art.add_child(blank)
	blank.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.name = "Caption"
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", 16)
	tile.add_child(label)
	grid.add_child(tile)
	return tile

func _show_cards(data: Dictionary, table, tiles: Array):
	if is_queued_for_deletion() or not is_visible_in_tree(): return
	var path := Preview.image_path(data)
	for tile in tiles:
		var art: TextureRect = tile.get_node("Art")
		tile.get_node("Caption").text = str(data.get("name", "การ์ด"))
		art.get_node("Placeholder").hide()
		if art.texture == null and path.is_empty():
			preload("res://scripts/CardNameFace.gd").show_on(art, data)
		if not art.texture and not path.is_empty(): table._load_texture_async_for_rect(path, art)

func _layout():
	var width := size.x - PAD * 2 - get_v_scroll_bar().get_combined_minimum_size().x
	grid.columns = clampi(floori((width + grid.h_separation) / (TILE.x + grid.h_separation)), 1, 4)
	var occupied := mini(grid.columns, grid.get_child_count())
	grid.custom_minimum_size.x = occupied * TILE.x + maxi(0, occupied - 1) * grid.h_separation
	grid.update_layout(false)

func point_inside(point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * point
	var bar := get_v_scroll_bar()
	var width := size.x - (bar.size.x if bar.visible else 0.0)
	return Rect2(Vector2.ZERO, Vector2(width, size.y)).has_point(local)

# Both halves of each thumbnail lead to a gap. At a line break the marker stays
# on the row being pointed at, although both ends represent the same depth.
func point_to_gap(point: Vector2) -> int:
	var depth := -1
	var row_end := false
	if point_inside(point):
		var local := grid.get_global_transform_with_canvas().affine_inverse() * point
		var stride := TILE + Vector2(grid.h_separation, grid.v_separation)
		var row := maxi(0, floori((local.y + grid.v_separation / 2.0) / stride.y))
		if row * grid.columns < grid.get_child_count():
			var col := clampi(floori((local.x + grid.h_separation / 2.0) / stride.x), 0, grid.columns - 1)
			var i := mini(row * grid.columns + col, grid.get_child_count() - 1)
			var tile := grid.get_child(i) as Control
			row_end = local.x > tile.position.x + TILE.x / 2.0
			depth = mini(i + int(row_end), card_count)
	grid.set_insert_indicator(depth, row_end, false)
	return depth

func scroll_at_edge(point: Vector2, delta: float):
	if not point_inside(point) or not get_v_scroll_bar().visible:
		edge_scroll = 0.0
		return
	var y := (get_global_transform_with_canvas().affine_inverse() * point).y
	var direction := clampf((y - size.y + 26) / 26, 0, 1) - clampf((26 - y) / 26, 0, 1)
	if is_zero_approx(direction):
		edge_scroll = 0.0
		return
	edge_scroll += 370.0 * direction * delta
	var step := int(edge_scroll)
	edge_scroll -= step
	scroll_vertical += step
	point_to_gap(point)

func _gui_input(event: InputEvent):
	if not event is InputEventKey or not event.pressed: return
	var depth := maxi(0, grid.insert_indicator_index)
	match event.keycode:
		KEY_LEFT: depth -= 1
		KEY_RIGHT: depth += 1
		KEY_UP: depth -= grid.columns
		KEY_DOWN: depth += grid.columns
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			chosen.emit(depth)
			accept_event()
			return
		_: return
	depth = clampi(depth, 0, card_count)
	grid.set_insert_indicator(depth, false, false)
	ensure_control_visible(grid.get_child(mini(depth, grid.get_child_count() - 1)))
	accept_event()
