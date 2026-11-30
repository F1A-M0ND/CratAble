extends RefCounted

static func is_card(node: Node) -> bool:
	return node is Control and node.get_meta("component_category", "") == "card" and node.is_visible_in_tree() and not node.is_queued_for_deletion() and not node.get_meta("in_hand", false)

static func id(node: Control) -> String:
	return str(node.get_meta("component_id", node.name))

static func footprint(card: Control) -> PackedVector2Array:
	# Ignore the temporary hover enlargement when deciding which cards overlap.
	var pose := Transform2D(card.rotation, card.base_scale, 0, Vector2.ZERO)
	pose.origin = card.position + card.pivot_offset - pose.basis_xform(card.pivot_offset)
	return pose * PackedVector2Array([Vector2.ZERO, Vector2(card.size.x, 0), card.size, Vector2(0, card.size.y)])

static func members(target: Control, excluded: Control = null) -> Array[Control]:
	var cards: Array[Control] = []
	if not is_instance_valid(target) or target.is_queued_for_deletion(): return cards
	var zone = preload("res://scripts/ZonePresentation.gd").pile_for(target)
	if zone:
		for child in zone.get_children():
			if child != excluded and is_card(child): cards.append(child)
		return cards
	if target == excluded or not is_card(target): return cards
	var shapes := {}
	for sibling in target.get_parent().get_children():
		if sibling != excluded and is_card(sibling): shapes[sibling] = footprint(sibling)
	var found := {target: true}
	var pending := [target]
	while not pending.is_empty():
		var current = pending.pop_back()
		for sibling in shapes:
			if found.has(sibling): continue
			if not Geometry2D.intersect_polygons(shapes[current], shapes[sibling]).is_empty():
				found[sibling] = true
				pending.append(sibling)
	for sibling in shapes:
		if found.has(sibling): cards.append(sibling)
	return cards

static func anchor(piece: Control) -> Control:
	var zone = preload("res://scripts/ZonePresentation.gd").pile_for(piece)
	if zone: return zone
	var cards := members(piece)
	return null if cards.is_empty() else cards.front()

static func add_menu(menu: PopupMenu, cards: Array[Control]):
	menu.add_item("Draw Top Card", 32)
	menu.add_item("Shuffle Pile", 31)
	menu.add_item("Look at Top Cards…", 34)
	menu.add_item("View Cards in Pile (%d)" % cards.size(), 30)
	menu.add_item("Flip Pile", 33)

static func click_anchor(piece: Control, playing: bool) -> Control:
	if not playing or not is_card(piece): return null
	var group := members(piece)
	if group.size() < 2: return null
	var zone = preload("res://scripts/ZonePresentation.gd").pile_for(piece)
	return zone if zone else group.front()

static func viewer_action(table, card, action: String):
	if not is_instance_valid(card) or not is_instance_valid(table.zone_viewer_target): return
	var group := members(table.zone_viewer_target)
	if not group.has(card): return
	if card == table.zone_viewer_target and action in ["hand", "board"] and group.size() > 1:
		table.zone_viewer_target = group[1] if card == group.front() else group.front()
	if action == "hand": draw(table, card, true)
	else: command(table, table.zone_viewer_target, action, card)
	table._refresh_zone_viewer()

static func refresh_viewer(table, force: bool = false):
	if not is_instance_valid(table.zone_viewer_target) or (not is_card(table.zone_viewer_target) and table.zone_viewer_target.get_meta("component_category", "") != "zone"):
		table.zone_viewer_target = null
		for old in table.pile_view_members:
			if is_instance_valid(old) and is_card(old):
				table.zone_viewer_target = old
				break
	var group := members(table.zone_viewer_target)
	if not force and group == table.pile_view_members and is_instance_valid(table.zone_viewer_target): return
	table.pile_view_members = group.duplicate()
	for child in table.zone_viewer_grid.get_children():
		child.hide()
		child.queue_free()
	if not is_instance_valid(table.zone_viewer_target):
		table.zone_viewer_dialog.hide()
		return
	group.reverse()
	if table.pile_view_limit > 0: group.resize(mini(group.size(), table.pile_view_limit))
	table.zone_viewer_dialog.title = "Top %d Cards" % group.size() if table.pile_view_limit > 0 else "Cards in Pile (%d)" % group.size()
	for card in group:
		var item := VBoxContainer.new()
		item.custom_minimum_size.x = 125
		var preview := TextureRect.new()
		preview.custom_minimum_size = Vector2(100, 140)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture = card.texture
		if preview.texture == null:
			preload("res://scripts/CardNameFace.gd").show_on(preview, card.get_meta("card_data", {}))
		item.add_child(preview)
		var label := Label.new()
		label.text = str(card.get_meta("card_data", {}).get("name", "Card"))
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		item.add_child(label)
		for actions in [["Hand", "Board"], ["Top", "Bottom"]]:
			var row := HBoxContainer.new()
			for action in actions:
				var button := Button.new()
				button.text = action
				button.pressed.connect(viewer_action.bind(table, card, action.to_lower()))
				row.add_child(button)
			item.add_child(row)
		table.zone_viewer_grid.add_child(item)

static func draw(table, target: Control, exact: bool = false):
	var cards := members(target)
	if cards.is_empty(): return
	var card: Control = target if exact else cards.back()
	if not cards.has(card): return
	if is_instance_valid(table.realtime_client):
		if not table.realtime_client.is_connected: return
		if Global.online_player_role == "Guest":
			table._request_guest_draw(target if exact else anchor(target), "card" if exact else "pile")
			return
	table._set_card_face_down(card, false, false)
	table._add_card_to_hand(card)

static func command(table, target: Control, action: String, selected: Control = null):
	var cards := members(target)
	if cards.is_empty() or (selected != null and not cards.has(selected)): return
	var rt = table.realtime_client
	if is_instance_valid(rt):
		if not rt.is_connected: return
		if Global.online_player_role == "Guest":
			rt.send_broadcast("pile_action", {"anchor": id(anchor(target)), "action": action, "selected": id(selected) if selected else ""})
			return
	if action == "board" and selected:
		var center: Vector2 = table.field_canvas.get_global_transform().affine_inverse() * (selected.get_global_transform() * (selected.size / 2))
		preload("res://scripts/TabletopPlacement.gd").reparent_preserving_pose(selected, table.field_canvas)
		table._apply_card_size(selected, table.field_canvas, null)
		selected.pivot_offset = selected.size / 2
		var bounds := Rect2(center, Vector2.ZERO)
		for other in cards:
			if other == selected: continue
			var pose: Transform2D = table.field_canvas.get_global_transform().affine_inverse() * other.get_global_transform()
			bounds = bounds.merge(pose * Rect2(Vector2.ZERO, other.size))
		var offsets: Rect2 = Transform2D(selected.rotation, selected.scale, 0, Vector2.ZERO) * Rect2(-selected.size / 2, selected.size)
		var positions := [Vector2(bounds.end.x - offsets.position.x + 8, center.y), Vector2(bounds.position.x - offsets.end.x - 8, center.y),
			Vector2(center.x, bounds.end.y - offsets.position.y + 8), Vector2(center.x, bounds.position.y - offsets.end.y - 8)]
		for destination in positions:
			selected.position = destination - selected.size / 2
			preload("res://scripts/TabletopPlacement.gd").clamp_inside(selected, table.field_canvas)
			if not bounds.intersects(selected.get_transform() * Rect2(Vector2.ZERO, selected.size)): break
		selected.move_to_front()
		if is_instance_valid(rt): table._broadcast_component_state(selected)
		return
	if cards.size() < 2: return
	var flipped := {}
	match action:
		"shuffle":
			cards.shuffle()
		"flip":
			cards.reverse()
			for card in cards: flipped[id(card)] = not card.get_meta("is_face_down", false)
		"top", "bottom":
			if not selected: return
			cards.erase(selected)
			if action == "top": cards.append(selected)
			else: cards.push_front(selected)
		_: return
	apply_order(table, cards, flipped)
	if is_instance_valid(rt):
		var order := []
		for card in cards: order.append(id(card))
		rt.send_broadcast("pile_order", {"cards": order, "faces": flipped})
	if action == "shuffle": table._play_shuffle_sfx()

static func apply_order(table, cards: Array[Control], faces: Dictionary):
	if cards.is_empty(): return
	var parent := cards.front().get_parent() as Node
	var desired := parent.get_children()
	var i := 0
	for slot in desired.size():
		if cards.has(desired[slot]):
			desired[slot] = cards[i]
			i += 1
	for slot in desired.size():
		if desired[slot].get_index() != slot: parent.move_child(desired[slot], slot)
	for card in cards:
		card.force_exit_hover()
		if faces.has(id(card)): table._set_card_face_down(card, faces[id(card)], false)

static func collect(surface: Control, out: Array):
	for child in surface.get_children():
		if not child is Control or not child.is_visible_in_tree(): continue
		if child.get_meta("component_category", "") == "card":
			out.append(child)
		elif child.get_meta("component_category", "") in ["zone", "field"]:
			collect(child, out)

static func swipe(table, previous: Vector2, current: Vector2, entries: Dictionary):
	var cards := []
	collect(table.field_canvas, cards)
	if is_instance_valid(table.hand_zone): collect(table.hand_zone, cards)
	for card in cards:
		if card.dragging: return
	for card in cards:
		var inverse: Transform2D = card.get_global_transform().affine_inverse()
		var start := inverse * previous
		var end := inverse * current
		var rect := Rect2(Vector2.ZERO, card.size)
		# Also recognize a quick stroke that crosses both edges between input events.
		var enter := 0.0
		var leave := 1.0
		for axis in 2:
			var delta := end[axis] - start[axis]
			if is_zero_approx(delta):
				if start[axis] < 0 or start[axis] > rect.size[axis]: leave = -1
				continue
			var a := -start[axis] / delta
			var b := (rect.size[axis] - start[axis]) / delta
			enter = maxf(enter, minf(a,b))
			leave = minf(leave, maxf(a,b))
		if enter > leave: continue
		if not rect.has_point(start): entries[card] = start.lerp(end, enter)
		if not rect.has_point(end) and entries.has(card):
			var distance: float = entries[card].distance_to(start.lerp(end, leave))
			entries.erase(card)
			if distance > minf(rect.size.x, rect.size.y) * 0.4 and members(card).size() <= 1:
				table._set_card_face_down(card, not card.get_meta("is_face_down", false))

static func wheel_on_single_slot(table) -> bool:
	var hovered = table.get_viewport().gui_get_hovered_control()
	if not is_instance_valid(hovered): return false
	var zone = preload("res://scripts/ZonePresentation.gd").pile_for(hovered)
	if not zone or zone.get_meta("zone_type", "") != "Card Zone": return false
	var cards := members(zone)
	if cards.size() != 1 or cards[0].dragging: return false
	table._set_card_face_down(cards[0], not cards[0].get_meta("is_face_down", false))
	return true
