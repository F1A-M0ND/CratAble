extends Node
var checks = 0
var failures = 0
func check(label: String, ok: bool):
	checks += 1
	if not ok:
		failures += 1
		push_error("PROJECT_WORKFLOW: " + label)
func _ready(): call_deferred("run")
func run():
	Global.reset_online_session()
	Global.play_mode = false
	Global.loaded_field_data = {}
	Global.loaded_field_path = ""
	for kind in ["cards", "decks", "fields"]: DirAccess.make_dir_recursive_absolute("user://" + kind)
	var paths = []
	for letter in ["A", "B"]:
		Global.current_card_data = {}
		var editor = load("res://scenes/CardEditor.tscn").instantiate()
		add_child(editor)
		var img = Image.create(80, 120, false, Image.FORMAT_RGB8)
		img.fill(Color.BLUE if letter == "A" else Color.RED)
		var imported = BrowserFiles.import_image(letter + ".png", img.save_png_to_buffer())
		editor._on_file_selected(imported.path)
		editor.card_name.text = "QA_" + letter
		editor.card_width_input.value = 80
		editor.card_height_input.value = 120
		var path = "user://cards/QA_" + letter + ".json"
		editor._save_card_to_file(path)
		var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
		check(letter + " saves size and local image", saved.stats.card_width == 80 and saved.stats.card_height == 120 and FileAccess.file_exists(saved.image_path))
		paths.append(path)
		editor.free()
		Global.current_card_data = saved
		editor = load("res://scenes/CardEditor.tscn").instantiate()
		add_child(editor)
		check(letter + " reopens image and dimensions", editor.preview_image.texture != null and editor.card_width_input.value == 80 and editor.card_height_input.value == 120)
		editor.free()
	check("two local cards listed", preload("res://scripts/LocalLibrary.gd").records("cards").size() == 2)
	var deck_editor = load("res://scenes/DeckEditor.tscn").instantiate()
	add_child(deck_editor)
	deck_editor.deck_data = {"deck_name": "QA_10", "groups": [{"name": "Main", "min": 0, "max": 10, "shuffle_at_start": false, "cards": {paths[0]: 5, paths[1]: 5}}]}
	deck_editor._save_deck_to_file("user://decks/QA_10.json")
	deck_editor.deck_data = {}
	deck_editor._load_deck_from_file("user://decks/QA_10.json")
	check("deck restores both counts", deck_editor.deck_data.groups[0].cards[paths[0]] == 5 and deck_editor.deck_data.groups[0].cards[paths[1]] == 5)
	check("deck embeds both card definitions", deck_editor.deck_data.asset_cards.size() == 2)
	var original_image = deck_editor.deck_data.asset_cards[paths[0]].image_url
	SupabaseService.card_cache[paths[0]] = {"name": "Another session", "image_url": "https://example.invalid/wrong.png"}
	check("saved deck preserves its embedded image over cache", preload("res://scripts/AssetBundle.gd").pack_deck(deck_editor.deck_data).asset_cards[paths[0]].image_url == original_image)
	var deck_data = deck_editor.deck_data.duplicate(true)
	deck_editor.free()
	check("local deck listed", preload("res://scripts/LocalLibrary.gd").records("decks").size() == 1)
	var field = load("res://scenes/FieldCreator.tscn").instantiate()
	add_child(field)
	await get_tree().process_frame
	field._open_field_settings(field.field_canvas)
	field.field_size_x.value = 1200
	field.field_size_y.value = 800
	field.field_settings_dialog.hide()
	field._on_field_settings_confirmed()
	check("table settings shrink to 1200 by 800", field.field_canvas.size == Vector2(1200, 800))
	var deck = field.spawn_deck_object(deck_data)
	deck.position = Vector2(180, 180)
	for x in [400, 650]:
		var zone = field._spawn_zone("Card Zone", false)
		zone.position = Vector2(x, 250)
	var dice = field._on_add_dice_pressed(false)
	var counter = field._on_add_counter_pressed(false)
	field._save_field_to_file("user://fields/QA_1200.json")
	var before = field._capture_current_field_state()
	field._load_field_from_file("user://fields/QA_1200.json")
	await get_tree().process_frame
	var after = field._capture_current_field_state()
	check("table restores 1200 by 800", field.field_canvas.size == Vector2(1200, 800))
	check("all five pieces restored", after.components_layout.size() == 5)
	for i in before.components_layout.size():
		check("piece " + str(i) + " restores position and size", before.components_layout[i].position_x == after.components_layout[i].position_x and before.components_layout[i].position_y == after.components_layout[i].position_y and before.components_layout[i].size_x == after.components_layout[i].size_x and before.components_layout[i].size_y == after.components_layout[i].size_y)
	check("local field listed", preload("res://scripts/LocalLibrary.gd").records("fields").size() == 1)
	field.free()
	Global.play_mode = true
	Global.loaded_field_data = {}
	Global.loaded_field_path = "user://fields/QA_1200.json"
	Global.local_player_count = 2
	var game = load("res://SCENE/Main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var decks = []
	for node in game.field_canvas.get_children():
		if node.get_meta("component_category", "") == "deck": decks.append(node)
	check("local play opens saved field and deck", game.field_canvas.size == Vector2(1200, 800) and decks.size() == 1)
	var playable_deck = decks[0]
	game._confirm_deck_programmatically(playable_deck, false)
	check("local play initializes ten cards", playable_deck.get_meta("draw_pile").size() == 10)
	for i in 11: game._on_deck_left_clicked(playable_deck, false)
	check("local draw exhausts deck without extra card", game.hand_zone.get_child_count() == 10 and playable_deck.get_meta("draw_pile").is_empty())
	game._switch_active_player(1)
	check("second local seat has its own hand", game.hand_zone.get_child_count() == 0)
	game._switch_active_player(0)
	check("switching back restores first local hand", game.hand_zone.get_child_count() == 10)
	game.free()
	for child in Global.get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.queue_free()
	await get_tree().create_timer(0.3).timeout
	print("PROJECT_WORKFLOW_RESULT %d/%d" % [checks-failures, checks])
	get_tree().quit(1 if failures else 0)
