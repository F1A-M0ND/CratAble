extends Node

const Face = preload("res://scripts/CardNameFace.gd")
const Preview = preload("res://scripts/DeckTopPreview.gd")
const TITLE = "ผู้พิทักษ์ดวงดาวแห่งท้องฟ้ายามค่ำคืน Star Guardian"
var checks: Array = []

class SaveProbe extends "res://scripts/CardEditor.gd":
	var saved: Dictionary = {}
	func _save_card_data_to_db(c_name: String, img_url: String, stats: Dictionary, _callback: Callable):
		saved = {"name": c_name, "image_url": img_url, "stats": stats}

func check(label: String, passed: bool):
	checks.append({"test": label, "passed": passed})
	if not passed: push_error("TEXT_CARDS: " + label)

func _ready(): call_deferred("run")

func run():
	Global.reset_online_session()
	Global.current_card_data = {}
	Global.loaded_field_data = {}
	Global.loaded_field_path = ""
	check("missing and nullable image fields are treated as no image", Face.image_path({"image_url": null, "image_path": null, "stats": null}) == "")
	check("legacy nested image path still resolves", Face.image_path({"image_url": null, "stats": {"image_path": "res://legacy.png"}}) == "res://legacy.png")
	var editor = load("res://scenes/CardEditor.tscn").instantiate()
	editor.set_script(SaveProbe)
	add_child(editor)
	await get_tree().process_frame
	check("new card has a name face without uploading", Face.active(editor.preview_image) and editor.preview_image.texture == null)
	editor.card_name.text = TITLE
	editor.card_name.text_changed.emit(TITLE)
	editor.card_width_input.value = 100
	editor.card_height_input.value = 140
	check("typing updates the preview", editor.preview_image.get_node("CardNameFace").title == TITLE)
	editor._on_save_button_pressed()
	check("save without image opens destination instead of error", not editor.error_dialog.visible)
	for child in editor.get_children():
		if child is Window: child.hide()
	DirAccess.make_dir_recursive_absolute("user://cards")
	var path = "user://cards/text-card.json"
	editor._save_card_to_file(path)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check("local save preserves name and dimensions without image", data.name == TITLE and data.image_path == "" and data.stats.card_width == 100 and data.stats.card_height == 140)
	AccountSession.user = {"id": "local-save-probe"}
	AccountSession.access_token = "not-a-real-token"
	editor._do_save_card()
	check("cloud save reaches database without attempting upload", editor.saved.get("name") == TITLE and editor.saved.get("image_url", "unexpected") == "" and editor.saved.stats.card_width == 100)
	AccountSession.user = {}
	AccountSession.access_token = ""
	editor.free()
	Global.current_card_data = data
	editor = load("res://scenes/CardEditor.tscn").instantiate()
	add_child(editor)
	check("reopening restores name-only preview", Face.active(editor.preview_image) and editor.card_name.text == TITLE and editor.card_width_input.value == 100)
	editor.show_fullscreen()
	check("editor full screen shows text card", Face.active(editor.zoom_image))
	var image = Image.create(80, 120, false, Image.FORMAT_RGB8)
	image.fill(Color.BLUE)
	image.save_png("user://later.png")
	editor._on_file_selected("user://later.png")
	check("adding an image replaces the text face", not Face.active(editor.preview_image) and editor.preview_image.texture != null)
	editor.free()
	Global.current_card_data = {}
	var rect = TextureRect.new()
	rect.size = Vector2(80, 120)
	add_child(rect)
	var face = Face.show_on(rect, data, false)
	check("text face never captures mouse or expands card", face.mouse_filter == Control.MOUSE_FILTER_IGNORE and face.get_combined_minimum_size() == Vector2.ZERO)
	for dimensions in [Vector2(80, 120), Vector2(200, 80), Vector2(45, 220), Vector2(400, 600)]:
		rect.size = dimensions
		await get_tree().process_frame
		check("name fits " + str(dimensions), face.paragraph.get_size().y <= face.text_rect.size.y + 0.1)
		var widths_fit = true
		for line in face.paragraph.get_line_count(): widths_fit = widths_fit and face.paragraph.get_line_width(line) <= face.text_rect.size.x + 0.1
		check("line widths fit " + str(dimensions), widths_fit)
	check("long name wraps", face.paragraph.get_line_count() > 1)
	var old_font = face.font_size
	Face.show_on(rect, {"name": "A"}, false)
	check("short name can use a larger font", face.font_size >= old_font)
	Face.show_on(rect, {"name": " "})
	check("empty name uses saved default title", face.title == "UntitledCard")
	Face.show_on(rect, {"name": TITLE, "stats": null})
	check("nullable legacy stats still show name", face.title == TITLE and face.visible)
	rect.free()
	CardInspector.show_card(data)
	check("inspector shows name-only face", Face.active(CardInspector.card_image))
	CardInspector.show_fullscreen()
	check("inspector zoom retains name", Face.active(CardInspector.zoom_image))
	CardInspector.hide_card()
	CardInspector.show_card({"name": "Image card", "image_path": "res://card_images/Blade_Fairy_img.PNG"})
	check("next inspection clears previous name face", not Face.active(CardInspector.card_image) and not Face.active(CardInspector.zoom_image))
	CardInspector.hide_card()
	Global.play_mode = true
	for scene in ["res://SCENE/Main.tscn", "res://scenes/FieldCreator.tscn"]:
		var table = load(scene).instantiate()
		add_child(table)
		await get_tree().process_frame
		var card = table.spawn_card_object(data)
		check(scene + " spawns name-only card", Face.active(card) and card.texture == null)
		table._set_card_face_down(card, true, false)
		check("card back covers name when flipped", card.get_node("CardBack").visible and card.get_node("CardBack").get_index() > card.get_node("CardNameFace").get_index())
		table._set_card_face_down(card, false, false)
		check("turning face up restores readable face", not card.get_node("CardBack").visible and Face.active(card))
		var deck = table.spawn_deck_object({"deck_name": "Text deck", "groups": [{"cards": {path: 2}}]})
		table._confirm_deck_programmatically(deck, false)
		var cover = deck.get_node("DeckCover")
		check("deck shows actual top card name", Face.active(cover) and cover.get_node("CardNameFace").title == TITLE)
		var deck_data = deck.get_meta("deck_data")
		deck_data.pile_face_down = true
		deck.set_meta("deck_data", deck_data)
		Preview.refresh(deck)
		check("face-down deck hides top name", not Face.active(cover) and deck.get_node("DeckBack").visible)
		deck_data.pile_face_down = false
		deck.set_meta("deck_data", deck_data)
		Preview.refresh(deck)
		table._on_deck_left_clicked(deck, false)
		check("text card drawn into hand", table.hand_zone.get_child_count() == 1 and Face.active(table.hand_zone.get_child(0)))
		var viewer = table._create_deck_viewer_card_node(path, 0)
		add_child(viewer)
		check("deck viewer contains text face", viewer.find_child("CardNameFace", true, false) != null)
		viewer.free()
		var peeker = table._create_peeker_card_node(path, 0)
		add_child(peeker)
		check("peeking contains text face", peeker.find_child("CardNameFace", true, false) != null)
		peeker.free()
		var gallery = preload("res://scripts/StackInsertionGallery.gd").new()
		add_child(gallery)
		gallery.populate(table, deck, card, deck.get_meta("draw_pile"))
		check("insertion gallery contains text face", gallery.find_child("CardNameFace", true, false) != null)
		gallery.free()
		table._on_deck_left_clicked(deck, false)
		check("empty deck clears previous name", not Face.active(cover))
		await get_tree().create_timer(0.4).timeout
		table.free()
	for child in Global.get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.queue_free()
	await get_tree().create_timer(0.3).timeout
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("qa-output="):
			FileAccess.open(arg.trim_prefix("qa-output="), FileAccess.WRITE).store_string(JSON.stringify(checks, "\t"))
	var passed = checks.filter(func(item): return item.passed).size()
	print("TEXT_CARDS_RESULT ", passed, "/", checks.size())
	get_tree().quit(0 if passed == checks.size() else 1)
