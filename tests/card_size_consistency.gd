extends SceneTree

func _initialize():
	var failures = 0
	for source in ["res://scripts/MainTabletop.gd", "res://scripts/FieldCreator.gd"]:
		var table = load(source).new()
		var field = Control.new()
		var zone = Control.new()
		zone.size = Vector2(150, 210)
		var card = Control.new()
		card.set_meta("card_data", {"stats": {"card_width": 80, "card_height": 120}})
		var deck = Control.new()
		table._apply_card_size(deck, field, zone)
		table._apply_card_size(card, field, null)
		if card.size != deck.size or card.size != zone.size: failures += 1
		table._apply_card_size(card, field, zone)
		if card.size != zone.size: failures += 1
		# Returning to the table must not shrink the card again.
		table._apply_card_size(card, field, null)
		if card.size != Vector2(150, 210): failures += 1
		field.set_meta("card_custom_width", 200)
		field.set_meta("card_custom_height", 280)
		table._apply_card_size(card, field, null)
		table._apply_card_size(deck, field, null)
		if card.size != deck.size or card.size != Vector2(200, 280): failures += 1
		card.free()
		deck.free()
		zone.free()
		field.free()
		table.free()
	print("CARD_SIZE_CONSISTENCY failures=", failures)
	quit(1 if failures else 0)
