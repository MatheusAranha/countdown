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
	_play_round_flawlessly(match_authority, 2)
	assert_eq(match_authority.round_index, 2)

	# Round 2 deals 2 cards per hand, so a burn is distinguishable from wiping the whole hand.
	var hand0 := match_authority.get_hand(0)
	var hand1 := match_authority.get_hand(1)
	var highest := CardRules.highest_remaining_card([hand0, hand1])
	var burner_index := 0 if hand0.has(highest) else 1
	var other_index := 1 - burner_index
	var burner_hand_before := match_authority.get_hand(burner_index)
	var other_hand_before := match_authority.get_hand(other_index)
	var lives_before := match_authority.lives
	var burn_card := -1
	for card_value in burner_hand_before:
		if card_value != highest:
			burn_card = card_value
			break

	match_authority.request_play(burner_index, burn_card)

	assert_eq(match_authority.lives, lives_before - 1)
	var burner_hand_after := match_authority.get_hand(burner_index)
	assert_eq(burner_hand_after.size(), burner_hand_before.size() - 1)
	assert_false(burner_hand_after.has(burn_card), "the burned card should be gone")
	for card_value in burner_hand_before:
		if card_value != burn_card:
			assert_true(burner_hand_after.has(card_value), "other cards in the burner's hand must survive")
	assert_eq(match_authority.get_hand(other_index), other_hand_before, "other players' hands must be untouched")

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

## Like _play_round_flawlessly, but stops at ROUND_RESULT instead of advancing past it,
## so callers can exercise phase guards that only apply between rounds.
func _finish_round_without_advancing(match_authority: MatchAuthority, player_count: int) -> void:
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

func test_round_completes_only_when_every_active_hand_is_empty() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	_play_round_flawlessly(match_authority, 2)
	assert_eq(match_authority.round_index, 2)
	watch_signals(match_authority)

	# Round 2 deals 2 cards per hand: empty player 0's hand while player 1 still holds cards.
	# Validity does not matter here (burns still erase the card), so play both of player 0's cards.
	for card_value in match_authority.get_hand(0).duplicate():
		match_authority.request_play(0, card_value)

	assert_true(match_authority.get_hand(0).is_empty())
	assert_false(match_authority.get_hand(1).is_empty(), "player 1 must still hold cards")
	assert_eq(match_authority.phase, MatchPhase.Value.PLAYING, "one empty hand must not end the round")
	assert_signal_not_emitted(match_authority, "round_result")

	# Now empty player 1's hand too; only then should the round end.
	for card_value in match_authority.get_hand(1).duplicate():
		match_authority.request_play(1, card_value)

	assert_true(match_authority.get_hand(1).is_empty())
	assert_eq(match_authority.phase, MatchPhase.Value.ROUND_RESULT)
	assert_signal_emitted(match_authority, "round_result")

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

func test_request_play_rejected_when_phase_is_not_playing() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	_finish_round_without_advancing(match_authority, 2)
	assert_eq(match_authority.phase, MatchPhase.Value.ROUND_RESULT)

	var lives_before := match_authority.lives
	var hand_before := match_authority.get_hand(0)

	# All hands are empty once ROUND_RESULT is reached (invariant #6), but the card value
	# itself still looks like a plausible play; the phase guard alone must reject it.
	match_authority.request_play(0, 1)

	assert_eq(match_authority.lives, lives_before)
	assert_eq(match_authority.get_hand(0), hand_before)

func test_advance_after_round_result_rejected_when_phase_is_playing() -> void:
	var match_authority: MatchAuthority = autofree(MatchAuthority.new())
	match_authority.start_match(2, 1)
	assert_eq(match_authority.phase, MatchPhase.Value.PLAYING)
	var phase_before := match_authority.phase
	var round_index_before := match_authority.round_index

	match_authority.advance_after_round_result()

	assert_eq(match_authority.phase, phase_before)
	assert_eq(match_authority.round_index, round_index_before)
