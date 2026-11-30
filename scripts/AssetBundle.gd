extends RefCounted

static func pack_deck(deck: Dictionary) -> Dictionary:
	var result = deck.duplicate(true)
	var cards: Dictionary = result.get("asset_cards", {}).duplicate(true)
	for group in result.get("groups", []):
		for id in group.get("cards", {}):
			# An embedded definition belongs to this saved deck, including its image URL.
			# Do not replace it with another session's cache or a coincident local path.
			if cards.has(id) and cards[id] is Dictionary and not cards[id].is_empty(): continue
			var row = SupabaseService.card_cache.get(id, {})
			if FileAccess.file_exists(str(id)):
				var parsed = JSON.parse_string(FileAccess.get_file_as_string(str(id)))
				if parsed is Dictionary:
					row = parsed.duplicate(true)
					row["id"] = id
					row["image_url"] = row.get("image_path", "")
			if not row.is_empty(): cards[id] = row.duplicate(true)
	result["asset_cards"] = cards
	return result

static func hydrate(value):
	if value is Dictionary:
		var cards = value.get("asset_cards", {})
		if cards is Dictionary:
			for id in cards:
				if cards[id] is Dictionary: SupabaseService.card_cache[id] = cards[id].duplicate(true)
		for key in value:
			if key != "asset_cards": hydrate(value[key])
	elif value is Array:
		for item in value: hydrate(item)

static func prepare(value, share: bool = false) -> Dictionary:
	var state = {"ok": true, "images": {}, "revision": AccountSession.revision}
	var result = await _prepare_value(value, state, share)
	if state.revision != AccountSession.revision: state.ok = false
	return {"ok": state.ok, "value": result}

static func _prepare_value(value, state: Dictionary, share: bool):
	if value is Array:
		var result: Array = []
		for item in value: result.append(await _prepare_value(item, state, share))
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value:
			if key in ["_local_path", "db_id", "owner_id", "created_at"]: continue
			if key in ["image_path", "image_url"] and value[key] is String:
				result[key] = await _prepare_image(value[key], state, share)
			else:
				result[key] = await _prepare_value(value[key], state, share)
		return result
	return value

static func _prepare_image(path: String, state: Dictionary, share: bool) -> String:
	if path.is_empty(): return path
	if state.images.has(path): return state.images[path]
	var output = path
	if not path.begins_with("http"):
		if not FileAccess.file_exists(path):
			state.ok = false
			return ""
		var result = await SupabaseService.upload_image_async(path.get_file(), FileAccess.get_file_as_bytes(path))
		if not result.ok:
			state.ok = false
			return ""
		output = result.url
	if share and output.begins_with(SupabaseService.SUPABASE_URL + "/storage/v1/object/authenticated/"):
		var signed = await SupabaseService.sign_image(output)
		if signed.is_empty(): state.ok = false
		output = signed
	state.images[path] = output
	return output
