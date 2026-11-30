extends Node

var checks: Array = []
var credentials: Array = []
var result_path = ""
var created: Dictionary = {"cards": [], "decks": [], "fields": [], "images": []}

func check(label: String, passed: bool):
	checks.append({"test": label, "passed": passed})
	if not passed: push_error("ACCOUNT_LIBRARY: " + label)

func _ready(): call_deferred("run")

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("qa-credentials="):
			credentials = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("qa-credentials=")))
		if arg.begins_with("qa-output="): result_path = arg.trim_prefix("qa-output=")
	if credentials.size() != 2:
		push_error("Supply the two explicitly authorized temporary QA accounts")
		get_tree().quit(1)
		return
	var a = credentials[0]
	var b = credentials[1]
	var rejected = await AccountSession.sign_in(a.email, "wrong-password")
	check("wrong password rejected", not rejected.ok and not AccountSession.signed_in())
	var login = await AccountSession.sign_in(a.email, a.password)
	check("account A password login", login.ok and AccountSession.user_id() == a.id)
	if not login.ok:
		await finish()
		return
	var image = Image.create(80, 120, false, Image.FORMAT_RGB8)
	image.fill(Color.DODGER_BLUE)
	var upload = await SupabaseService.upload_image_async("QA_20261130_A.png", image.save_png_to_buffer())
	check("private image upload", upload.ok and upload.url.contains("/authenticated/private-card-images/" + a.id + "/"))
	if not upload.ok:
		await finish()
		return
	created.images.append(upload.url.trim_prefix(SupabaseService.SUPABASE_URL + "/storage/v1/object/authenticated/private-card-images/"))
	var body = {"name": "QA_20261130_A", "image_url": upload.url, "card_type": "custom", "stats": {"card_width": 80, "card_height": 120}}
	var inserted = await SupabaseService.request_async("/rest/v1/cards", HTTPClient.METHOD_POST, body)
	check("owner assigned to new card", inserted.status == 201 and inserted.data is Array and inserted.data[0].owner_id == a.id)
	if inserted.status != 201 or not inserted.data is Array:
		await finish()
		return
	var card = inserted.data[0]
	created.cards.append(card.id)
	SupabaseService.card_cache[card.id] = card
	var deck = preload("res://scripts/AssetBundle.gd").pack_deck({"groups": [{"cards": {card.id: 10}}]})
	check("deck embeds referenced card metadata", deck.asset_cards[card.id].stats.card_width == 80)
	var saved_deck = await SupabaseService.request_async("/rest/v1/decks", HTTPClient.METHOD_POST, {"name": "QA_20261130_deck", "cards_data": deck})
	check("owned deck saved", saved_deck.status == 201 and saved_deck.data is Array)
	if saved_deck.data is Array and not saved_deck.data.is_empty(): created.decks.append(saved_deck.data[0].id)
	var field_body = {"name": "QA_20261130_field", "canvas_settings": {"size_x": 1200, "size_y": 800}, "components_layout": [{"category": "deck", "deck_data": deck, "position_x": 100, "position_y": 100}]}
	var saved_field = await SupabaseService.request_async("/rest/v1/fields", HTTPClient.METHOD_POST, field_body)
	check("owned field saved", saved_field.status == 201 and saved_field.data is Array)
	if saved_field.data is Array and not saved_field.data.is_empty(): created.fields.append(saved_field.data[0].id)
	var owner_image = await fetch_image(upload.url, true)
	check("owner reads private image", owner_image == 200)
	var shared = await preload("res://scripts/AssetBundle.gd").prepare(deck, true)
	check("room sharing creates expiring image URL", shared.ok and shared.value.asset_cards[card.id].image_url.contains("/object/sign/"))
	AccountSession.expires_at = 0
	await AccountSession.ensure_fresh()
	check("session refresh retains identity", AccountSession.signed_in() and AccountSession.user_id() == a.id and AccountSession.expires_at > Time.get_unix_time_from_system())
	await AccountSession.sign_out()
	check("logout clears private caches", not AccountSession.signed_in() and SupabaseService.card_cache.is_empty() and SupabaseService.texture_cache.is_empty())
	check("signed-out direct image rejected", await fetch_image(upload.url, false) != 200)
	for resource in ["cards", "decks", "fields"]:
		for id in created[resource]:
			var anonymous = await SupabaseService.request_async("/rest/v1/" + resource + "?id=eq." + id, HTTPClient.METHOD_GET)
			check("signed-out " + resource + " read denied", anonymous.status == 200 and anonymous.data == [])
	login = await AccountSession.sign_in(b.email, b.password)
	check("account B password login", login.ok and AccountSession.user_id() == b.id)
	for resource in ["cards", "decks", "fields"]:
		for id in created[resource]:
			var other = await SupabaseService.request_async("/rest/v1/" + resource + "?id=eq." + id, HTTPClient.METHOD_GET)
			check("other account " + resource + " read denied", other.status == 200 and other.data == [])
			var edit = await SupabaseService.request_async("/rest/v1/" + resource + "?id=eq." + id, HTTPClient.METHOD_PATCH, {"name": "QA_20261130_FORBIDDEN"})
			check("other account " + resource + " edit denied", edit.status == 404)
	check("other account direct image rejected", await fetch_image(upload.url, true) != 200)
	check("explicitly shared room image readable", await fetch_image(shared.value.asset_cards[card.id].image_url, false) == 200)
	await AccountSession.sign_out()
	login = await AccountSession.sign_in(a.email, a.password)
	check("same account re-login", login.ok)
	var restored = await SupabaseService.request_async("/rest/v1/cards?id=eq." + card.id, HTTPClient.METHOD_GET)
	check("card restored without unauthorized changes", restored.status == 200 and restored.data.size() == 1 and restored.data[0].name == body.name and restored.data[0].image_url == body.image_url and restored.data[0].stats.card_width == 80 and restored.data[0].stats.card_height == 120)
	var password_update = await AccountSession.update_password(a.password + "QA")
	check("authenticated password update", password_update.ok)
	await AccountSession.sign_out()
	login = await AccountSession.sign_in(a.email, a.password + "QA")
	check("new password authenticates", login.ok)
	password_update = await AccountSession.update_password(a.password)
	check("restore temporary QA password", password_update.ok)
	await finish()

func fetch_image(url: String, authenticated: bool) -> int:
	var http = HTTPRequest.new()
	http.timeout = 15
	http.accept_gzip = false
	add_child(http)
	var headers = SupabaseService._get_auth_headers(false) if authenticated else PackedStringArray(["apikey: " + SupabaseService.SUPABASE_KEY])
	var error = http.request(url, headers)
	if error != OK:
		http.queue_free()
		return 0
	var result = await http.request_completed
	http.queue_free()
	return int(result[1])

func finish():
	if AccountSession.user_id() != str(credentials[0].id):
		await AccountSession.sign_out()
		await AccountSession.sign_in(credentials[0].email, credentials[0].password)
	for resource in ["fields", "decks", "cards"]:
		for id in created[resource]:
			var removed = await SupabaseService.request_async("/rest/v1/" + resource + "?id=eq." + id, HTTPClient.METHOD_DELETE)
			check("cleanup " + resource, removed.status in [200, 204])
	if not created.images.is_empty():
		var removed = await SupabaseService.request_async("/storage/v1/object/private-card-images", HTTPClient.METHOD_DELETE, {"prefixes": created.images})
		check("cleanup private images", removed.status == 200)
	await AccountSession.sign_out()
	if not result_path.is_empty():
		var file = FileAccess.open(result_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(checks, "\t"))
	var passed = checks.filter(func(item): return item.passed).size()
	print("ACCOUNT_LIBRARY_RESULT ", passed, "/", checks.size())
	get_tree().quit(0 if passed == checks.size() else 1)
