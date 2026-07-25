extends GutTest

func test_build_full_deck_has_99_unique_sequential_cards() -> void:
	var deck := DeckService.build_full_deck()
	assert_eq(deck.size(), 99)
	assert_eq(deck[0], 1)
	assert_eq(deck[98], 99)
	var unique := {}
	for card_value in deck:
		unique[card_value] = true
	assert_eq(unique.size(), 99, "deck must contain no duplicates")

func test_shuffle_is_deterministic_for_a_given_seed() -> void:
	var deck := DeckService.build_full_deck()
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 1234
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 1234
	var shuffled_a := DeckService.shuffle(deck, rng_a)
	var shuffled_b := DeckService.shuffle(deck, rng_b)
	assert_eq(shuffled_a, shuffled_b)

func test_shuffle_preserves_all_cards() -> void:
	var deck := DeckService.build_full_deck()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var shuffled := DeckService.shuffle(deck, rng)
	assert_eq(shuffled.size(), deck.size())
	for card_value in deck:
		assert_true(shuffled.has(card_value))

func test_deal_gives_each_player_the_right_card_count() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var deck := DeckService.shuffle(DeckService.build_full_deck(), rng)
	var hands := DeckService.deal(deck, 3, 4)
	assert_eq(hands.size(), 3)
	for hand in hands:
		assert_eq(hand.size(), 4)

func test_deal_never_repeats_a_value_across_hands_for_two_players() -> void:
	_assert_no_duplicate_values_across_hands(2, 10)

func test_deal_never_repeats_a_value_across_hands_for_three_players() -> void:
	_assert_no_duplicate_values_across_hands(3, 10)

func test_deal_never_repeats_a_value_across_hands_for_four_players() -> void:
	_assert_no_duplicate_values_across_hands(4, 10)

func _assert_no_duplicate_values_across_hands(player_count: int, cards_per_player: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var deck := DeckService.shuffle(DeckService.build_full_deck(), rng)
	var hands := DeckService.deal(deck, player_count, cards_per_player)
	var seen := {}
	for hand in hands:
		for card_value in hand:
			assert_false(seen.has(card_value), "card %d dealt to more than one hand" % card_value)
			seen[card_value] = true
