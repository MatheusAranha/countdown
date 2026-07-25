class_name DeckService
extends RefCounted

## Returns a new deck containing all card values 1–99 in ascending order with no gaps or duplicates.
static func build_full_deck() -> Array[int]:
	var deck: Array[int] = []
	for card_value in range(1, 100):
		deck.append(card_value)
	return deck

## Performs a Fisher-Yates shuffle on a copy of the deck using an injected, seeded RandomNumberGenerator.
## The input deck is never modified. Pass a seeded RNG for deterministic shuffles (required for testing and host authority).
static func shuffle(deck: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var shuffled: Array[int] = deck.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp: int = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = temp
	return shuffled

## Distributes cards sequentially from deck to players in round-robin fashion.
## Returns an array of hands; each hand is an Array[int] with exactly cards_per_player cards.
## Assumes deck contains at least player_count × cards_per_player cards.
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
