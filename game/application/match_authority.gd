class_name MatchAuthority
extends Node

signal round_started(round_index: int, countdown_value: int)

var phase: MatchPhase.Value = MatchPhase.Value.LOBBY
var round_index: int = 0
var lives: int = 0

var _player_count: int = 0
var _hands: Array = []
var _pile_top: int = -1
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

func _setup_round() -> void:
	var deck := DeckService.build_full_deck()
	deck = DeckService.shuffle(deck, _rng)
	var per_player := CardRules.cards_per_player(round_index)
	_hands = DeckService.deal(deck, _player_count, per_player)
	_pile_top = -1
	phase = MatchPhase.Value.PLAYING
	round_started.emit(round_index, CardRules.countdown_value(round_index))
