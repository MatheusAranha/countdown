extends GutTest

func test_cards_per_player_matches_round_index() -> void:
	assert_eq(CardRules.cards_per_player(1), 1)
	assert_eq(CardRules.cards_per_player(5), 5)
	assert_eq(CardRules.cards_per_player(10), 10)

func test_countdown_value_counts_down_from_ten() -> void:
	assert_eq(CardRules.countdown_value(1), 10)
	assert_eq(CardRules.countdown_value(5), 6)
	assert_eq(CardRules.countdown_value(10), 1)

func test_highest_remaining_card_scans_all_hands() -> void:
	var hands: Array = [[3, 7], [12, 1], [5]]
	assert_eq(CardRules.highest_remaining_card(hands), 12)

func test_highest_remaining_card_with_empty_hands_returns_negative_one() -> void:
	var hands: Array = [[], []]
	assert_eq(CardRules.highest_remaining_card(hands), -1)

func test_is_valid_play_true_for_highest_card() -> void:
	var hands: Array = [[3, 7], [12, 1], [5]]
	assert_true(CardRules.is_valid_play(12, hands))

func test_is_valid_play_false_for_non_highest_card() -> void:
	var hands: Array = [[3, 7], [12, 1], [5]]
	assert_false(CardRules.is_valid_play(7, hands))

func test_is_valid_play_true_when_multiple_hands_share_the_top_value() -> void:
	var hands: Array = [[12], [12]]
	assert_true(CardRules.is_valid_play(12, hands))
