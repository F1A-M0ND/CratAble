extends Node

var errors := 0
var checks := 0

func check(description: String, passed: bool):
	checks += 1
	if not passed:
		errors += 1
		push_error(description)

func button(point: Vector2, index: MouseButton, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = index
	event.pressed = pressed
	get_viewport().push_input(event, true)

func move_mouse(point: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	get_viewport().push_input(event, true)

func _ready():
	run.call_deferred()

func run():
	Global.reset_online_session()
	Global.play_mode = false
	for scene in ["res://SCENE/Main.tscn", "res://scenes/FieldCreator.tscn"]:
		var table = load(scene).instantiate()
		add_child(table)
		await get_tree().process_frame
		table.is_test_mode = true
		var zone = table._spawn_zone("Card Zone", false)
		zone.set_meta("zone_settings", {"purpose": 0, "allow_move": false, "face": 1})
		var view_center: Vector2 = table.tabletop_view.size / 2
		var cursor: Vector2 = table.tabletop_view.get_global_transform_with_canvas() * view_center
		zone.position = table.field_canvas.get_global_transform_with_canvas().affine_inverse() * cursor - zone.size / 2
		var initial: Vector2 = zone.position
		move_mouse(cursor)
		button(cursor, MOUSE_BUTTON_LEFT, true)
		check("play-mode slot cannot start a drag", zone.locked and not zone.dragging)
		button(cursor, MOUSE_BUTTON_LEFT, false)
		button(cursor, MOUSE_BUTTON_RIGHT, true)
		button(cursor, MOUSE_BUTTON_RIGHT, false)
		check("empty locked slot opens its menu", table.tabletop_popup_menu.visible and table.context_tabletop_node == zone)
		table.tabletop_popup_menu.hide()
		var card = table.spawn_card_object({"name": "Slot input fixture"})
		table._on_card_drag_ended(card, cursor)
		check("drop lands in saved no-move slot", card.get_parent() == zone and not card.locked)
		button(cursor, MOUSE_BUTTON_RIGHT, true)
		button(cursor, MOUSE_BUTTON_RIGHT, false)
		check("covered slot offers card and pile actions", table.context_tabletop_node == card and table.tabletop_popup_menu.get_item_index(11) >= 0 and table.tabletop_popup_menu.get_item_index(30) >= 0)
		table.tabletop_popup_menu.hide()
		table.tabletop_popup_menu.id_pressed.emit(11)
		check("flip applies to the card", not card.get_meta("is_face_down", true))
		table.tabletop_popup_menu.id_pressed.emit(30)
		check("pile viewer targets the parent slot", table.zone_viewer_target == zone and table.zone_viewer_dialog.visible)
		table.zone_viewer_dialog.hide()
		var outside := cursor + Vector2(225, 0)
		move_mouse(cursor)
		button(cursor, MOUSE_BUTTON_LEFT, true)
		check("card takes the drag", card.dragging and not zone.dragging)
		move_mouse(outside)
		button(outside, MOUSE_BUTTON_LEFT, false)
		check("drag releases onto table", card.get_parent() == table.field_canvas and zone.position.is_equal_approx(initial))
		table._on_card_drag_ended(card, cursor)
		var second = table.spawn_card_object({"name": "Second card"})
		table._on_card_drag_ended(second, cursor)
		button(cursor, MOUSE_BUTTON_RIGHT, true)
		button(cursor, MOUSE_BUTTON_RIGHT, false)
		check("top card receives pile click", table.context_tabletop_node == second)
		table.tabletop_popup_menu.hide()
		table.tabletop_popup_menu.id_pressed.emit(31)
		check("shuffle retains both cards", second.get_parent() == zone and card.get_parent() == zone)
		table.tabletop_popup_menu.id_pressed.emit(30)
		table._pull_card_from_zone_to_hand(second)
		check("pile viewer returns card to hand", second.get_parent() == table.hand_zone and second.get_meta("in_hand"))
		table._pull_card_from_zone_to_board(card)
		check("pile viewer returns card to board", card.get_parent() == table.field_canvas and not card.locked)
		table.zone_viewer_dialog.hide()
		if scene == "res://SCENE/Main.tscn":
			table._on_remote_component_state({"category":"card","id":card.name,"parent":zone.name,"locked":true,"final":true})
			check("remote card remains interactive", card.get_parent() == zone and not card.locked)
			table._on_remote_component_state({"category":"zone","id":zone.name,"parent":"FieldCanvas","x":0,"y":0,"locked":false})
			check("remote drag cannot move slot", zone.position.is_equal_approx(initial) and zone.locked)
		table.is_test_mode = false
		table._set_components_locked(table.field_canvas, false)
		check("editor unlocks slot", not zone.locked)
		table.is_test_mode = true
		await check_physical_piles(table, cursor)
		await check_stack_placement(table, cursor)
		table.queue_free()
		await get_tree().process_frame
	for child in Global.get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.queue_free()
	await get_tree().create_timer(0.3).timeout
	print("CARD_ZONE_RESULT ", checks - errors, "/", checks)
	get_tree().quit(1 if errors else 0)

func check_physical_piles(table, cursor: Vector2):
	var piles = preload("res://scripts/CardPiles.gd")
	table._clear_all_components(table.field_canvas)
	var zone = table._spawn_zone("Card Zone", false)
	zone.position = table.field_canvas.get_global_transform_with_canvas().affine_inverse() * cursor - zone.size / 2
	zone.rotation = PI
	var first = table.spawn_card_object({"name":"A"})
	var second = table.spawn_card_object({"name":"B"})
	table._handle_card_dropped_on_zone(first, zone)
	table._handle_card_dropped_on_zone(second, zone)
	check("two physical cards in the rotated slot", piles.members(first) == [first, second])
	table._on_card_right_clicked(second)
	for action in [30, 31, 32, 33, 34]:
		check("stack offers action " + str(action), table.tabletop_popup_menu.get_item_index(action) >= 0)
	table.tabletop_popup_menu.hide()
	table._on_tabletop_popup_menu_id_pressed(33)
	check("flip reverses order and turns both cards over", piles.members(zone) == [second, first] and first.get_meta("is_face_down") and second.get_meta("is_face_down"))
	table._on_tabletop_popup_menu_id_pressed(34)
	table.peeker_prompt_spinbox.value = 1
	table.peeker_prompt_dialog.hide()
	table.peeker_prompt_dialog.confirmed.emit()
	await get_tree().process_frame
	check("peek displays one card without removing it", table.zone_viewer_dialog.visible and table.zone_viewer_grid.get_child_count() == 1 and piles.members(zone).size() == 2)
	table.zone_viewer_dialog.hide()
	move_mouse(cursor)
	button(cursor, MOUSE_BUTTON_LEFT, true)
	button(cursor, MOUSE_BUTTON_LEFT, false)
	check("click draws just the actual top card", first.get_parent() == table.hand_zone and piles.members(zone) == [second])
	move_mouse(cursor + Vector2(120, 0))
	move_mouse(cursor)
	var before = second.get_meta("is_face_down")
	var zoom_before = table.field_zoom
	button(cursor, MOUSE_BUTTON_WHEEL_DOWN, true)
	check("wheel flips the remaining card without zoom", second.get_meta("is_face_down") != before and table.field_zoom == zoom_before)
	var edge = second.get_global_transform_with_canvas() * Vector2(-20, second.size.y / 2)
	var exit_point = second.get_global_transform_with_canvas() * Vector2(second.size.x + 20, second.size.y / 2)
	move_mouse(edge)
	button(edge, MOUSE_BUTTON_LEFT, true)
	move_mouse(exit_point)
	button(exit_point, MOUSE_BUTTON_LEFT, false)
	check("one continuous swipe flips a nested singleton", second.get_meta("is_face_down") == before)
	var surface = table._spawn_sub_field(false)
	surface.rotation = 0.3
	var loose = []
	for i in 3:
		var card = table.spawn_card_object({"name": str(i)})
		card.reparent(surface, false)
		card.position = Vector2(20 + i * 15, 50)
		loose.append(card)
	var separate = table.spawn_card_object({"name":"Separate"})
	separate.reparent(surface, false)
	separate.position = Vector2(850, 750)
	check("overlapping loose cards are grouped on a subfield", piles.members(loose[1]) == loose and piles.members(separate) == [separate])
	piles.command(table, loose[0], "top", loose[0])
	check("chosen card moves to top", piles.members(loose[1]).back() == loose[0])
	piles.command(table, loose[0], "shuffle")
	check("shuffle preserves all three objects", piles.members(loose[0]).size() == 3 and separate.get_parent() == surface)
	piles.command(table, loose[0], "board", loose[1])
	check("remove one card to board", loose[1].get_parent() == table.field_canvas and piles.members(loose[0]).size() == 2)
	piles.draw(table, loose[0])
	check("taking a card leaves a singleton", (loose[0].get_parent() == table.hand_zone or loose[2].get_parent() == table.hand_zone) and piles.members(separate) == [separate])

func check_stack_placement(table, cursor: Vector2):
	table._clear_all_components(table.field_canvas)
	await get_tree().process_frame
	var drop = table.stack_drop
	var piles = preload("res://scripts/CardPiles.gd")
	var art := "res://card_images/Blade_Fairy_img.PNG"
	var target = table.spawn_card_object({"name": "Base", "image_path": art})
	target.rotation = 0.42
	target.position = table.field_canvas.get_global_transform().affine_inverse() * cursor - target.size / 2
	var second = table.spawn_card_object({"name": "Second"})
	var offset_hit: Vector2 = target.get_global_transform() * (target.size * Vector2(0.12, 0.34))
	drop.begin(second)
	drop.moved(table, second, offset_hit)
	check("visible outline follows a rotated loose card", drop.target == target and drop.outline.visible)
	table._on_card_drag_ended(second, offset_hit)
	check("releasing at the edge snaps to the target center and angle", second.position.is_equal_approx(target.position) and is_equal_approx(second.rotation, target.rotation))
	check("quick drop produces an ordered loose pile", piles.members(target) == [target, second] and not drop.outline.visible)
	var third = table.spawn_card_object({"name": "Middle"})
	table._add_card_to_hand(third)
	third.dragging = true
	drop.begin(third)
	drop.moved(table, third, cursor)
	drop.tick(table, 1.01)
	await get_tree().process_frame
	await get_tree().process_frame
	var gallery = drop.gallery
	check("dwell shows the two actual loose cards top first", gallery.card_count == 2 and gallery.grid.get_child(0).get_node("Caption").text == "Second" and gallery.grid.get_child(1).get_node("Art").texture == load(art))
	var gap: Vector2 = gallery.grid.get_child(1).get_global_transform_with_canvas() * Vector2(3, 70)
	move_mouse(gap)
	check("hover previews the gap without changing the hand", gallery.grid.insert_indicator_index == 1 and third.get_parent() == table.hand_zone)
	button(gap, MOUSE_BUTTON_LEFT, false)
	check("middle hand card is visible on the table in the chosen order", piles.members(target) == [target, third, second] and not third.get_meta("in_hand"))
	var zone = table._spawn_zone("Card Zone", false)
	zone.position = target.position
	zone.set_meta("zone_settings", {"purpose":0, "face":2})
	table._handle_card_dropped_on_zone(second, zone)
	table._handle_card_dropped_on_zone(third, zone)
	target.position.x += 300
	target.dragging = true
	drop.begin(target)
	drop.moved(table, target, zone.get_global_transform() * (zone.size / 2))
	drop.tick(table, 1.01)
	await get_tree().process_frame
	await get_tree().process_frame
	gallery = drop.gallery
	check("occupied slot shows each card", gallery.card_count == 2)
	button(Vector2.ZERO, MOUSE_BUTTON_LEFT, false)
	var last: Vector2 = gallery.grid.get_child(1).get_global_transform_with_canvas() * Vector2(118, 65)
	button(last, MOUSE_BUTTON_LEFT, true)
	button(last, MOUSE_BUTTON_LEFT, false)
	check("slot bottom insertion keeps the two original cards in order", piles.members(zone) == [target, second, third])
	var a := "res://cards/Blade_Fairy.json"
	var b := "res://cards/Gunner_Fairy.json"
	var deck = table.spawn_deck_object({"deck_name":"Insertion", "groups":[{"cards":{a:1, b:1}}]})
	table._confirm_deck_programmatically(deck, false)
	deck.position = zone.position + Vector2(280, 0)
	deck.rotation = PI
	var deck_point: Vector2 = deck.get_global_transform() * (deck.size / 2)
	var slot_origin: Vector2 = third.position
	third.dragging = true
	drop.begin(third)
	drop.moved(table, third, deck_point)
	drop.tick(table, 1.01)
	check("card dragged out of a slot can dwell over a rotated deck", is_instance_valid(drop.picker) and drop.target == deck)
	check("native deck resolves both card images in draw order", drop.gallery.grid.get_child(0).get_node("Art").texture == load("res://card_images/Gunner_Fairy_img.PNG") and drop.gallery.grid.get_child(1).get_node("Art").texture == load(art))
	drop.cancel(table)
	check("cancel returns the same card to its old slot and order", third.position.is_equal_approx(slot_origin) and piles.members(zone) == [target, second, third])
	third.dragging = true
	drop.begin(third)
	drop.moved(table, third, deck_point)
	drop.tick(table, 1.01)
	drop.choose(table, 1)
	var pile: Array = deck.get_meta("draw_pile")
	check("deck middle insertion preserves neighbors and custom card data", pile.size() == 3 and pile.front() == a and pile.back() == b and table._load_card_data_from_path(pile[1]).get("name") == "Middle")
	await get_tree().process_frame
	check("deck insertion consumed exactly one slot card", piles.members(zone) == [target, second])
	var from_hand = table.spawn_card_object({"name":"Last"})
	table._add_card_to_hand(from_hand)
	from_hand.dragging = true
	drop.begin(from_hand)
	drop.moved(table, from_hand, deck_point)
	drop.tick(table, 1.01)
	deck.get_meta("draw_pile").pop_back()
	drop.choose(table, 1)
	check("changed deck does not swallow hand card or restore obsolete pile", from_hand.get_parent() == table.hand_zone and deck.get_meta("draw_pile").size() == 2)
	zone.set_meta("zone_settings", {"purpose":0, "has_max_cards":true,"max_cards":2})
	check("full slot does not accept another card", drop.target_at(table, from_hand, zone.get_global_transform() * (zone.size / 2)) == null)
	deck.set_meta("draw_pile", [a,b,a,b,a,b,a,b,a])
	from_hand.dragging = true
	drop.begin(from_hand)
	drop.moved(table, from_hand, deck_point)
	drop.tick(table, 1.01)
	await get_tree().process_frame
	await get_tree().process_frame
	gallery = drop.gallery
	check("nine copies keep nine visual positions", gallery.grid.get_child_count() == 9 and gallery.grid.columns == 4)
	var fourth: Control = gallery.grid.get_child(3)
	var fifth: Control = gallery.grid.get_child(4)
	check("right of fourth card cues the end of its row", gallery.point_to_gap(fourth.get_global_transform_with_canvas() * Vector2(123, 80)) == 4 and gallery.grid.indicator_at_row_end)
	check("left of fifth card cues the same gap on the next row", gallery.point_to_gap(fifth.get_global_transform_with_canvas() * Vector2(2, 15)) == 4 and not gallery.grid.indicator_at_row_end)
	gallery.scroll_vertical = 9999
	await get_tree().process_frame
	var ninth: Control = gallery.grid.get_child(8)
	var bottom_point := ninth.get_global_transform_with_canvas() * Vector2(123, 95)
	move_mouse(bottom_point)
	button(bottom_point, MOUSE_BUTTON_LEFT, false)
	check("scrolled gallery drops below the last picture", deck.get_meta("draw_pile").size() == 10 and table._load_card_data_from_path(deck.get_meta("draw_pile").front()).get("name") == "Last")
	deck.set_meta("draw_pile", [])
	second.dragging = true
	drop.begin(second)
	drop.moved(table, second, deck_point)
	drop.tick(table, 1.01)
	await get_tree().process_frame
	await get_tree().process_frame
	var empty_slot: Control = drop.gallery.grid.get_child(0)
	var empty_point := empty_slot.get_global_transform_with_canvas() * Vector2(60, 75)
	move_mouse(empty_point)
	button(empty_point, MOUSE_BUTTON_LEFT, false)
	check("empty deck receives its first card through the gallery", deck.get_meta("draw_pile").size() == 1 and second.is_queued_for_deletion())
