extends Node
## Read-only observation for an isolated QA export. Never autoloaded by the shipped app.
var elapsed = 0.0

func _process(delta):
	elapsed += delta
	if elapsed < 0.15 or not OS.has_feature("web"): return
	elapsed = 0.0
	var scene = get_tree().current_scene
	var state = {"scene": scene.scene_file_path if scene else "", "signed_in": AccountSession.signed_in(), "account": AccountSession.user_id(), "role": Global.online_player_role, "room": Global.online_room_id, "ui": [], "components": []}
	walk(get_tree().root, state)
	if scene:
		for key in ["deck_data", "is_test_mode", "field_zoom"]:
			if key in scene: state[key] = scene.get(key)
		if "realtime_client" in scene and is_instance_valid(scene.realtime_client): state["connected"] = scene.realtime_client.is_connected
		if "hand_zone" in scene and is_instance_valid(scene.hand_zone): state["hand_count"] = scene.hand_zone.get_child_count()
		if "preview_image" in scene: state["preview"] = scene.preview_image.texture != null
		if "current_image_path" in scene: state["image_imported"] = not scene.current_image_path.is_empty()
	JavaScriptBridge.eval("window.qaState = " + JSON.stringify(state), true)

func walk(node: Node, state: Dictionary):
	if node is Control and node.is_visible_in_tree():
		var rect = node.get_global_rect()
		var point = node.get_global_transform_with_canvas() * (node.size / 2)
		# Embedded Godot dialogs have a separate canvas; include their window offset.
		var window = node.get_window()
		if window != get_tree().root: point += Vector2(window.position)
		var item = {"path": str(node.get_path()), "type": node.get_class(), "pt": [point.x, point.y], "size": [rect.size.x, rect.size.y]}
		if node is LineEdit: item["text"] = "[secret]" if node.secret else node.text
		elif (node is BaseButton or node is Label) and "text" in node: item["text"] = node.text
		if node is BaseButton: item["disabled"] = node.disabled
		if node.name == "CardNameFace":
			item["text"] = node.title
			item["font_size"] = node.font_size
			item["lines"] = node.paragraph.get_line_count()
			state.ui.append(item)
		if node is ItemList:
			item["items"] = []
			for i in node.item_count:
				var r = node.get_item_rect(i)
				var ip = node.get_global_transform_with_canvas() * r.get_center()
				if window != get_tree().root: ip += Vector2(window.position)
				item.items.append({"text": node.get_item_text(i), "pt": [ip.x, ip.y]})
		if node is BaseButton or node is LineEdit or node is Label or node is ItemList or node.has_meta("component_category"):
			state.ui.append(item)
		if node.has_meta("component_category"):
			item = item.duplicate()
			item["id"] = str(node.get_meta("component_id", node.name))
			item["category"] = node.get_meta("component_category")
			item["rotation"] = node.rotation_degrees
			item["position"] = [node.position.x, node.position.y]
			for key in ["draw_pile", "in_hand", "is_face_down", "deck_confirmed", "counter_value"]:
				if node.has_meta(key): item[key] = node.get_meta(key)
			if node.has_meta("deck_data"): item["pile_face_down"] = node.get_meta("deck_data").get("pile_face_down", false)
			if node.has_node("DeckCover"): item["top_texture"] = node.get_node("DeckCover").texture != null
			if node.has_method("set_value"): item["value"] = node.value
			if node.has_node("DiceLabel"): item["dice"] = node.get_node("DiceLabel").text
			state.components.append(item)
	for child in node.get_children(true): walk(child, state)
