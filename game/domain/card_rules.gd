class_name CardRules
extends RefCounted

## Returns the number of cards dealt to each player for round_index (round_index and cards_per_player are equal by design).
static func cards_per_player(round_index: int) -> int:
	return round_index

## Converts internal round_index (1–10) to the UI-facing countdown value (Countdown 10 down to Countdown 0).
static func countdown_value(round_index: int) -> int:
	return 11 - round_index

## Scans every hand and returns the highest card value still held by any player.
## Returns -1 as a sentinel meaning no cards remain in any hand.
static func highest_remaining_card(hands: Array) -> int:
	var highest := -1
	for hand in hands:
		for card_value in hand:
			if card_value > highest:
				highest = card_value
	return highest

## A play is valid only if card_value equals the highest card remaining across ALL hands,
## not just the pile's last-played card. This is deliberately a global-knowledge check: since the
## deck plays out strictly descending with no numbers spoken aloud, "next" always means the
## overall highest survivor, so there is no pile-relative comparison anywhere in this function.
static func is_valid_play(card_value: int, hands: Array) -> bool:
	return card_value == highest_remaining_card(hands)
