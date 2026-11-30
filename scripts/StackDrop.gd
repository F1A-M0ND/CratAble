extends RefCounted

const Piles = preload("res://scripts/CardPiles.gd")
const Placement = preload("res://scripts/TabletopPlacement.gd")
const Gallery = preload("res://scripts/StackInsertionGallery.gd")
const DWELL_SECONDS := 1.0

var source: Control
var target: Control
var origin := Vector2.ZERO
var origin_index := 0
var elapsed := 0.0
var outline: Line2D
var picker: ColorRect
var gallery: Gallery
var held_preview: TextureRect
var gallery_pressed := false
var waiting_for_release := false
var opening_point := Vector2.ZERO
var displayed_order := []

func begin(card: Control):
	source = card
	origin = card.position
	origin_index = card.get_index()
	target = null
	elapsed = 0.0

static func hit(node: Control, point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, node.size).has_point(node.get_global_transform().affine_inverse() * point)

func target_at(table, card: Control, point: Vector2) -> Control:
	if is_instance_valid(table.hand_scroll) and table.hand_scroll.is_visible_in_tree() and hit(table.hand_scroll, point): return null
	if not hit(table.field_canvas, point): return null
	return _find_target(table, table.field_canvas, card, point)

func _find_target(table, parent: Control, card: Control, point: Vector2) -> Control:
	var children := parent.get_children()
	children.reverse()
	for child in children:
		if child == card or not child is Control or child.is_queued_for_deletion() or not child.is_visible_in_tree(): continue
		var category = child.get_meta("component_category", "")
		if category not in ["card", "deck", "field", "zone", "counter", "dice"] or not hit(child, point): continue
		match category:
			"deck": return child if child.get_meta("deck_confirmed", false) else null
			"card": return child if Piles.is_card(child) else null
			"field": return _find_target(table, child, card, point)
			"zone":
				var nested := _find_target(table, child, card, point)
				if nested and nested.get_meta("component_category", "") == "deck": return nested
				if not table._will_zone_accept_card(child, card): return null
				return nested if nested else child
			_: return null
	return null

func moved(table, card: Control, point: Vector2):
	if source != card or is_instance_valid(picker): return
	var next := target_at(table, card, point)
	if next != target:
		target = next
		elapsed = 0.0
	if not is_instance_valid(target):
		if is_instance_valid(outline): outline.hide()
		return
	if not is_instance_valid(outline):
		outline = Line2D.new()
		outline.name = "StackDropOutline"
		outline.width = 4
		outline.default_color = Color("#80deff")
		outline.closed = true
		outline.antialiased = true
		outline.z_index = 2100
		table.add_child(outline)
	var pose: Transform2D = table.get_global_transform().affine_inverse() * target.get_global_transform()
	var pad := Vector2(4, 4)
	outline.points = pose * PackedVector2Array([-pad, Vector2(target.size.x + pad.x, -pad.y), target.size + pad, Vector2(-pad.x, target.size.y + pad.y)])
	outline.show()

func tick(table, delta: float):
	if is_instance_valid(picker):
		if not table.is_test_mode or not _live(source) or not _live(target):
			cancel(table)
		elif waiting_for_release or gallery_pressed:
			gallery.scroll_at_edge(table.get_viewport().get_mouse_position(), delta)
		return
	if source == null: return
	if not table.is_test_mode or not _live(source) or not source.dragging:
		clear()
		return
	if not _live(target): return
	if target.get_meta("component_category") == "zone" and Piles.members(target, source).is_empty(): return
	elapsed += delta
	if elapsed >= DWELL_SECONDS: _open(table)

static func _live(node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()

static func order_of(piece: Control, excluded: Control) -> Array:
	if piece.get_meta("component_category", "") == "deck": return piece.get_meta("draw_pile", []).duplicate()
	var ids := []
	for member in Piles.members(piece, excluded): ids.append(Piles.id(member))
	return ids

func _open(table):
	displayed_order = order_of(target, source)
	table.swipe_active = false
	table.swipe_card_entries.clear()
	source.dragging = false
	source.z_index = source.original_z_index
	source.queue_redraw()
	_restore_position(table)
	waiting_for_release = true
	opening_point = table.get_viewport().get_mouse_position()
	picker = ColorRect.new()
	picker.name = "StackPositionPicker"
	picker.color = Color(0.025, 0.045, 0.08, 0.64)
	picker.z_index = 3000
	table.add_child(picker)
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	picker.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#112238")
	frame.border_color = Color("#4687ac")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(12)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: frame.set_content_margin(side, 16)
	panel.add_theme_stylebox_override("panel", frame)
	var layout := VBoxContainer.new()
	panel.add_child(layout)
	var title := Label.new()
	title.text = "แทรกการ์ดในกอง (%d ใบ)" % displayed_order.size()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)
	var hint := Label.new()
	hint.text = "เรียงจากใบบนสุด · ลากไปปล่อยตรงเส้นแทรกระหว่างภาพ"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(hint)
	gallery = Gallery.new()
	layout.add_child(gallery)
	_size_gallery()
	picker.resized.connect(_size_gallery)
	gallery.populate(table, target, source, displayed_order)
	gallery.chosen.connect(func(depth): choose(table, depth))
	var back := Button.new()
	back.text = "ยกเลิก"
	back.pressed.connect(cancel.bind(table))
	layout.add_child(back)
	held_preview = TextureRect.new()
	held_preview.texture = source.texture
	held_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	held_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	held_preview.size = Vector2(54, 76)
	if held_preview.texture == null:
		preload("res://scripts/CardNameFace.gd").show_on(held_preview, source.get_meta("card_data", {}))
	held_preview.modulate.a = 0.78
	picker.add_child(held_preview)
	_move_preview(opening_point)
	gallery.grab_focus()

func _size_gallery():
	var desired_width := clampf(displayed_order.size() * (Gallery.TILE.x + 15) + 51, 340, 615)
	var width := minf(desired_width, picker.size.x * 0.9 - 32.0)
	var columns := clampi(floori((width - 32.0) / (Gallery.TILE.x + 15.0)), 1, 4)
	var rows := maxi(1, ceili(float(displayed_order.size()) / columns))
	var height := minf(360.0, picker.size.y * 0.52)
	gallery.custom_minimum_size = Vector2(width, minf(rows * (Gallery.TILE.y + 15.0) + 24.0, height))

func _move_preview(point: Vector2):
	held_preview.visible = waiting_for_release or gallery_pressed
	held_preview.position = picker.get_global_transform_with_canvas().affine_inverse() * point + Vector2(14, 14)

func picker_input(table, event: InputEvent) -> bool:
	if not is_instance_valid(picker): return false
	if event.is_action_pressed("ui_cancel"):
		cancel(table)
		return true
	if event is InputEventMouseMotion:
		gallery.point_to_gap(event.position)
		_move_preview(event.position)
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and gallery.point_inside(event.position):
			var direction := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			gallery.scroll_vertical += direction * 64
			gallery.point_to_gap(event.position)
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			var gap := gallery.point_to_gap(event.position)
			if event.pressed:
				gallery_pressed = gap >= 0
				_move_preview(event.position)
				return gallery_pressed
			if waiting_for_release or gallery_pressed:
				var place_here: bool = gap >= 0 and (gallery_pressed or event.position.distance_to(opening_point) > 5.0)
				waiting_for_release = false
				gallery_pressed = false
				held_preview.hide()
				if place_here: choose(table, gap)
				return true
	return false

func choose(table, depth: int):
	if not _live(source) or not _live(target):
		cancel(table)
		return
	if order_of(target, source) != displayed_order:
		cancel(table)
		table._on_remote_action_logged("กองนี้เปลี่ยนระหว่างเลือกตำแหน่ง กรุณาวางการ์ดอีกครั้ง")
		return
	commit(table, source, target, depth, displayed_order)
	clear()

func drop(table, card: Control, point: Vector2) -> bool:
	var piece := target_at(table, card, point)
	if not is_instance_valid(piece):
		clear()
		return false
	var order := order_of(piece, card)
	if piece.get_meta("component_category", "") == "zone" and order.is_empty():
		clear()
		return false
	var depth := 0
	if piece.get_meta("component_category", "") == "deck":
		var local := piece.get_global_transform().affine_inverse() * point
		if local.y > piece.size.y / 2: depth = order.size()
	commit(table, card, piece, depth, order)
	clear()
	return true

func commit(table, card: Control, piece: Control, depth: int, order: Array):
	if is_instance_valid(table.realtime_client) and table.has_method("_submit_stack_insert"):
		if not table.realtime_client.is_connected:
			_restore_position(table)
			table._on_remote_action_logged("รอเชื่อมต่อห้องอีกครั้งก่อนวางการ์ด")
			return
		if Global.online_player_role == "Guest": _restore_position(table)
		table._submit_stack_insert(card, piece, depth, order)
	else:
		place(table, card, piece, depth)

func _restore_position(table):
	if not _live(source): return
	source.position = origin
	source.get_parent().move_child(source, mini(origin_index, source.get_parent().get_child_count() - 1))
	if source.get_meta("in_hand", false): table._update_hand_zone_sizing.call_deferred()
	elif table.has_method("_broadcast_component_state") and is_instance_valid(table.realtime_client):
		var ids := []
		for member in Piles.members(source): ids.append(Piles.id(member))
		table._broadcast_component_state(source, true, ids)

func cancel(table):
	if not is_instance_valid(picker): _restore_position(table)
	clear()

func clear():
	if is_instance_valid(outline) and outline.visible: outline.hide()
	if is_instance_valid(picker):
		picker.hide()
		picker.queue_free()
	picker = null
	gallery = null
	held_preview = null
	gallery_pressed = false
	source = null
	target = null
	elapsed = 0.0
	displayed_order = []
	waiting_for_release = false

static func can_place(table, piece: Control, card: Control) -> bool:
	if not _live(piece) or not _live(card) or piece == card: return false
	if piece.get_meta("component_category", "") == "deck": return piece.get_meta("deck_confirmed", false)
	var zone = preload("res://scripts/ZonePresentation.gd").pile_for(piece)
	return table._will_zone_accept_card(zone, card) if zone else Piles.is_card(piece)

# Both representations are ordered bottom to top. Depth zero is the next card drawn.
static func place(table, card: Control, piece: Control, depth: int) -> bool:
	if not can_place(table, piece, card): return false
	var was_in_hand: bool = card.get_meta("in_hand", false)
	var kind: String = piece.get_meta("component_category")
	if kind == "deck":
		var pile: Array = piece.get_meta("draw_pile", [])
		if depth < 0 or depth > pile.size(): return false
		var ref := remember_card(piece, card)
		pile.insert(pile.size() - depth, ref)
		piece.set_meta("draw_pile", pile)
		table._update_deck_count_label(piece)
		card.queue_free()
	else:
		var group := Piles.members(piece, card)
		if depth < 0 or depth > group.size(): return false
		var zone = preload("res://scripts/ZonePresentation.gd").pile_for(piece)
		var base: Control = group.back() if kind == "zone" and not group.is_empty() else piece
		var angle: float = base.rotation if base != zone else 0.0
		var hand_tween = card.get_meta("hand_tween") if card.has_meta("hand_tween") else null
		if hand_tween is Tween: hand_tween.kill()
		card.set_meta("in_hand", false)
		card.force_exit_hover()
		if card.hover_tween: card.hover_tween.kill()
		card.update_base_scale(Vector2.ONE)
		if zone:
			table._handle_card_dropped_on_zone(card, zone)
		else:
			Placement.reparent_preserving_pose(card, base.get_parent())
			table._apply_card_size(card, base.get_parent(), null)
			card.update_base_scale(Vector2.ONE)
			card.pivot_offset = card.size / 2
			card.position = base.get_transform() * (base.size / 2) - card.pivot_offset
		card.rotation = angle
		card.set_meta("base_rotation", card.rotation_degrees)
		card.locked = false
		group.insert(group.size() - depth, card)
		Piles.apply_order(table, group, {})
		if table.has_method("_broadcast_component_state") and is_instance_valid(table.realtime_client):
			var ids := []
			for member in group: ids.append(Piles.id(member))
			# The receiver must move the card into its new parent before sorting that pile.
			table._broadcast_component_state(card, true, ids)
	if was_in_hand:
		table._update_hand_zone_sizing.call_deferred()
		table.update_local_hand_count.call_deferred()
	return true

static func remember_card(deck: Control, card: Control) -> String:
	var data: Dictionary = card.get_meta("card_data", {})
	var ref := str(data.get("file_path", ""))
	if ref.is_empty(): ref = str(data.get("id", ""))
	if ref.begins_with("res://") and FileAccess.file_exists(ref): return ref
	if ref.is_empty() or ref.contains("://") or ref.is_absolute_path(): ref = "piece_" + Piles.id(card)
	var deck_data: Dictionary = deck.get_meta("deck_data")
	if not deck_data.has("inserted_cards"): deck_data["inserted_cards"] = {}
	deck_data.inserted_cards[ref] = data.duplicate(true)
	cache_card(ref, data)
	return ref

static func cache_card(ref: String, data: Dictionary):
	SupabaseService.card_cache[ref] = {"id": ref, "name": data.get("name", "Card"), "stats": data.duplicate(true), "image_url": data.get("image_path", data.get("image_url", ""))}
