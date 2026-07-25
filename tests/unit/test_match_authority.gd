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
