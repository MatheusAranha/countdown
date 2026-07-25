class_name CardRules
extends RefCounted

static func cards_per_player(round_index: int) -> int:
	return round_index

static func countdown_value(round_index: int) -> int:
	return 11 - round_index

static func highest_remaining_card(hands: Array) -> int:
	var highest := -1
	for hand in hands:
		for card_value in hand:
			if card_value > highest:
				highest = card_value
	return highest

static func is_valid_play(card_value: int, hands: Array) -> bool:
	return card_value == highest_remaining_card(hands)
