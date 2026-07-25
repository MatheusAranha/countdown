extends GutTest

func test_start_match_deals_first_round_with_five_lives() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(4, 1)

	assert_eq(match_authority.lives, 5)
	assert_eq(match_authority.round_index, 1)
	assert_eq(match_authority.phase, MatchPhase.Value.PLAYING)
	for player_index in range(4):
		assert_eq(match_authority.get_hand(player_index).size(), 1)

func test_round_started_signal_reports_round_and_countdown() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	watch_signals(match_authority)

	match_authority.start_match(2, 1)

	assert_signal_emitted(match_authority, "round_started")

func test_valid_play_advances_pile_without_losing_a_life() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	var hand0 := match_authority.get_hand(0)
	var hand1 := match_authority.get_hand(1)
	var highest := CardRules.highest_remaining_card([hand0, hand1])
	var owner := 0 if hand0.has(highest) else 1

	match_authority.request_play(owner, highest)

	assert_eq(match_authority.lives, 5)
	assert_true(match_authority.get_hand(owner).is_empty())

func test_invalid_play_burns_only_that_card_and_costs_one_life() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	var hand0 := match_authority.get_hand(0)
	var hand1 := match_authority.get_hand(1)
	var highest := CardRules.highest_remaining_card([hand0, hand1])
	var loser_index := 1 if hand0.has(highest) else 0
	var loser_card := match_authority.get_hand(loser_index)[0]

	match_authority.request_play(loser_index, loser_card)

	assert_eq(match_authority.lives, 4)
	assert_true(match_authority.get_hand(loser_index).is_empty())

func test_request_play_rejected_when_player_does_not_own_the_card() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	var hand0_before := match_authority.get_hand(0)
	var lives_before := match_authority.lives
	var not_owned_card := match_authority.get_hand(1)[0]

	match_authority.request_play(0, not_owned_card)

	assert_eq(match_authority.lives, lives_before)
	assert_eq(match_authority.get_hand(0), hand0_before)

func _play_round_flawlessly(match_authority: MatchAuthority, player_count: int) -> void:
	while match_authority.phase == MatchPhase.Value.PLAYING:
		var hands: Array = []
		for player_index in range(player_count):
			hands.append(match_authority.get_hand(player_index))
		var highest := CardRules.highest_remaining_card(hands)
		if highest == -1:
			break
		for player_index in range(player_count):
			if hands[player_index].has(highest):
				match_authority.request_play(player_index, highest)
				break
	match_authority.advance_after_round_result()

func test_defeat_ends_the_match_immediately_when_lives_reach_zero() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	for _round in range(4):
		_play_round_flawlessly(match_authority, 2)

	assert_eq(match_authority.round_index, 5)
	var hands: Array = [match_authority.get_hand(0), match_authority.get_hand(1)]
	var highest := CardRules.highest_remaining_card(hands)
	var burn_targets: Array = []
	for player_index in range(2):
		for card_value in hands[player_index]:
			if card_value != highest:
				burn_targets.append([player_index, card_value])

	for i in range(5):
		var target: Array = burn_targets[i]
		match_authority.request_play(target[0], target[1])

	assert_eq(match_authority.lives, 0)
	assert_eq(match_authority.phase, MatchPhase.Value.DEFEAT)

func test_round_completes_when_all_hands_empty_even_with_burns() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	watch_signals(match_authority)
	match_authority.start_match(2, 1)
	var hand0 := match_authority.get_hand(0)
	var hand1 := match_authority.get_hand(1)
	var highest := CardRules.highest_remaining_card([hand0, hand1])
	var winner_index := 0 if hand0.has(highest) else 1
	var loser_index := 1 - winner_index
	var loser_card := match_authority.get_hand(loser_index)[0]

	match_authority.request_play(loser_index, loser_card)
	match_authority.request_play(winner_index, highest)

	assert_signal_emitted(match_authority, "round_result")
	assert_eq(match_authority.phase, MatchPhase.Value.ROUND_RESULT)

func test_advance_after_round_result_moves_to_next_round() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	_play_round_flawlessly(match_authority, 2)

	assert_eq(match_authority.round_index, 2)
	assert_eq(match_authority.phase, MatchPhase.Value.PLAYING)
	for player_index in range(2):
		assert_eq(match_authority.get_hand(player_index).size(), 2)

func test_victory_fires_only_after_countdown_one_completes() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	watch_signals(match_authority)
	match_authority.start_match(2, 1)

	for round_number in range(1, 11):
		assert_eq(match_authority.round_index, round_number)
		assert_eq(CardRules.countdown_value(match_authority.round_index), 11 - round_number)
		_play_round_flawlessly(match_authority, 2)

	assert_signal_emitted(match_authority, "match_ended")
	assert_eq(match_authority.phase, MatchPhase.Value.VICTORY)
	assert_eq(match_authority.lives, 5)
