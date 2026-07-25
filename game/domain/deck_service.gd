class_name DeckService
extends RefCounted

static func build_full_deck() -> Array[int]:
	var deck: Array[int] = []
	for card_value in range(1, 100):
		deck.append(card_value)
	return deck

static func shuffle(deck: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var shuffled: Array[int] = deck.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp: int = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = temp
	return shuffled

static func deal(deck: Array[int], player_count: int, cards_per_player: int) -> Array:
	var hands: Array = []
	var cursor := 0
	for _player_slot in range(player_count):
		var hand: Array[int] = []
		for _card_slot in range(cards_per_player):
			hand.append(deck[cursor])
			cursor += 1
		hands.append(hand)
	return hands
