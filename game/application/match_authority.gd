class_name MatchAuthority
extends Node

signal round_started(round_index: int, countdown_value: int)
signal play_resolved(player_index: int, card_value: int, was_valid: bool, lives_remaining: int)
signal round_result(round_index: int, countdown_value: int, cards_correct: int, cards_burned: int, lives_remaining: int)
signal match_ended(victory: bool)

var phase: MatchPhase.Value = MatchPhase.Value.LOBBY
var round_index: int = 0
var lives: int = 0

var _player_count: int = 0
var _hands: Array = []
var _pile_top: int = -1
var _cards_correct_this_round: int = 0
var _cards_burned_this_round: int = 0
var _rng: RandomNumberGenerator

## Starts a new match for player_count players, dealing round 1 and moving to PLAYING.
## Pass a non-negative rng_seed for deterministic shuffles (tests, host authority); omit for a random match.
func start_match(player_count: int, rng_seed: int = -1) -> void:
	_player_count = player_count
	lives = 5
	round_index = 1
	_rng = RandomNumberGenerator.new()
	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	phase = MatchPhase.Value.ROUND_SETUP
	_setup_round()

## Returns a copy of the current hand for player_index. Callers must not mutate authority state through it.
func get_hand(player_index: int) -> Array[int]:
	return _hands[player_index].duplicate()

## Resolves a play request for player_index's card_value against the current pile.
## A valid play advances the pile; an invalid play burns only the submitted card and costs one life.
## Emits play_resolved always, and match_ended(false) if the loss drops lives to zero.
func request_play(player_index: int, card_value: int) -> void:
	if phase != MatchPhase.Value.PLAYING:
		push_warning("request_play rejected: not in PLAYING phase")
		return
	if player_index < 0 or player_index >= _hands.size():
		push_warning("request_play rejected: invalid player_index %d" % player_index)
		return
	var hand: Array = _hands[player_index]
	if not hand.has(card_value):
		push_warning("request_play rejected: player %d does not hold card %d" % [player_index, card_value])
		return

	# Validate before erasing: is_valid_play checks card_value against the highest card
	# still visible across _hands, so the submitted card must still be in hand when this runs.
	# Erasing first would make every play look invalid whenever any other card remains anywhere.
	var is_valid := CardRules.is_valid_play(card_value, _hands)
	hand.erase(card_value)

	if is_valid:
		_pile_top = card_value
		_cards_correct_this_round += 1
	else:
		lives -= 1
		_cards_burned_this_round += 1

	play_resolved.emit(player_index, card_value, is_valid, lives)

	if not is_valid and lives <= 0:
		phase = MatchPhase.Value.DEFEAT
		match_ended.emit(false)
		return

	if _all_hands_empty():
		_resolve_round_end()

## Advances the match out of ROUND_RESULT: deals the next round, or declares
## victory when round 10 has just been completed. No-op outside ROUND_RESULT.
func advance_after_round_result() -> void:
	if phase != MatchPhase.Value.ROUND_RESULT:
		push_warning("advance_after_round_result rejected: not in ROUND_RESULT phase")
		return
	if round_index == 10:
		phase = MatchPhase.Value.VICTORY
		match_ended.emit(true)
		return
	round_index += 1
	phase = MatchPhase.Value.ROUND_SETUP
	_setup_round()

func _all_hands_empty() -> bool:
	for hand in _hands:
		if not hand.is_empty():
			return false
	return true

func _resolve_round_end() -> void:
	phase = MatchPhase.Value.ROUND_RESULT
	round_result.emit(round_index, CardRules.countdown_value(round_index), _cards_correct_this_round, _cards_burned_this_round, lives)

func _setup_round() -> void:
	var deck := DeckService.build_full_deck()
	deck = DeckService.shuffle(deck, _rng)
	var per_player := CardRules.cards_per_player(round_index)
	_hands = DeckService.deal(deck, _player_count, per_player)
	_pile_top = -1
	_cards_correct_this_round = 0
	_cards_burned_this_round = 0
	phase = MatchPhase.Value.PLAYING
	round_started.emit(round_index, CardRules.countdown_value(round_index))
