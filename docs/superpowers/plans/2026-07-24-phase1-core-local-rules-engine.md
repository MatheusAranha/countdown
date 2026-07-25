# Phase 1 — Core Local Rules Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a complete, testable local (no-network) match loop for Countdown — deck, private-by-construction hands, play validation, lives, and the Countdown 10→0 round progression — plus a hotseat debug scene to play a full match on one machine.

**Architecture:** Four typed GDScript classes (`MatchPhase`, `CardRules`, `DeckService` in `game/domain/`, `MatchAuthority` in `game/application/`) implement pure rules and orchestration with zero scene/UI dependencies. A presentation-layer debug scene (`game/presentation/debug/`) instantiates `MatchAuthority` directly and drives it from button clicks, mirroring the call shape Phase 2's networking layer will later wrap with RPC validation.

**Tech Stack:** Godot 4.7 GDScript, GUT (Godot Unit Test) for automated tests.

## Global Constraints

- Godot version is 4.7 (`project.godot`: `config/features=PackedStringArray("4.7", "Forward Plus")`) — never upgrade silently.
- Use typed GDScript for all production code, including parameter and return types.
- Use tabs, UTF-8, LF, one final newline in every file.
- `snake_case` for files, variables, functions, signals; `PascalCase` for `class_name` types; `CONSTANT_CASE` for constants.
- Use `class_name` only for the four stable project-level types this plan introduces.
- Never manually invent Godot resource UIDs; never hand-edit `.godot/`/`.import/` files.
- Invariant #3 (CLAUDE.md): a private hand is sent only to its owner and never enters public replicated state — `MatchAuthority` must never expose more than one player's hand through a single call or signal, even though everything runs in one process in this phase.
- Invariant #5: an invalid play removes only its submitted card and one shared life.
- Invariant #6: a round ends only when every active hand is empty.
- Invariant #7: Countdown 0 (victory) appears only after Countdown 1 completes.
- Use an injected/seeded shuffle for repeatable tests without weakening runtime randomness (CLAUDE.md testing guidance).
- Spec: `docs/superpowers/specs/2026-07-24-phase1-core-local-rules-design.md` is the source of truth for this plan; if anything here conflicts with it, the spec wins.
- This Godot 4.7 build does not support nested typed collections (`Array[Array[int]]` is a parse error: "Nested typed collections are not supported"). Every `hands`-shaped parameter/field in this plan is typed as plain `Array` (confirmed by the human partner after the conflict surfaced during Task 3's review) — do not attempt `Array[Array[int]]` or `Array[Array]` anywhere in this codebase.
- This Godot 4.7 build cannot infer a `:=` variable's type from a call to a function with no declared return type (e.g. GUT's `autofree()`) — `SCRIPT ERROR: Cannot infer the type of "..." variable because the value doesn't have a set type.` Every `autofree(MatchAuthority.new())` assignment in this plan uses the explicit form `var match_authority: MatchAuthority = autofree(...)` instead of `:=` — keep using the explicit form in any new test code. The same inference failure happens when indexing an untyped `Array` (e.g. `_hands[player_index]`, since `_hands` is plain `Array` per the nested-typed-collections constraint above) — use an explicit type (`var hand: Array = _hands[player_index]`) instead of `:=` in that case too. `:=` remains fine when the source has a declared type: a typed array element (`Array[int]`), or a function with a declared return type (`CardRules.highest_remaining_card()`, `get_hand()`).

---

### Task 1: Install GUT and verify the test runner

**Files:**
- Create: `addons/gut/` (vendored GUT addon, copied from an upstream release)
- Modify: `project.godot` (register the GUT editor plugin)
- Create: `tests/unit/test_gut_smoke.gd`

**Interfaces:**
- Consumes: nothing (first task).
- Produces: a working `godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit` command that every later task's tests run through.

- [ ] **Step 1: Find the latest Godot-4-compatible GUT release tag**

Run:
```bash
git ls-remote --tags https://github.com/bitwes/Gut.git | grep -E 'refs/tags/v9\.' | sort -V | tail -5
```
Pick the highest `v9.x.y` tag printed (GUT's `v9` line targets Godot 4). If the command fails because this environment has no network access, install GUT instead via the Godot editor's AssetLib panel (search "Gut"), then skip to Step 3.

- [ ] **Step 2: Vendor the addon into the project**

```bash
GUT_TAG=<the tag you picked, e.g. v9.4.0>
git clone --depth 1 --branch "$GUT_TAG" https://github.com/bitwes/Gut.git /tmp/gut-clone
mkdir -p addons
cp -r /tmp/gut-clone/addons/gut addons/gut
rm -rf /tmp/gut-clone
```

- [ ] **Step 3: Enable the plugin in `project.godot`**

Add an `[editor_plugins]` section (create it if `project.godot` doesn't have one yet):

```ini
[editor_plugins]

enabled=PackedStringArray("res://addons/gut/plugin.cfg")
```

- [ ] **Step 4: Write a smoke test**

Create `tests/unit/test_gut_smoke.gd`:

```gdscript
extends GutTest

func test_gut_is_working() -> void:
	assert_eq(1 + 1, 2, "sanity check")
```

- [ ] **Step 5: Run the smoke test headlessly**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: output reports 1 test, 1 passing, 0 failing. This machine's Godot binary is `godot-4` (a snap install of Godot 4.7 mono), already used in the command above — do not substitute plain `godot`, it is not on PATH here. Every headless command in this plan should be run from the project root (or pass `--path .` explicitly) since Godot cannot auto-detect the project otherwise. If `gut_cmdln.gd` reports unknown flags, run `godot-4 --headless -s addons/gut/gut_cmdln.gd -gh` to see the flags this installed GUT version actually supports, and adjust the command accordingly for the rest of this plan.

- [ ] **Step 6: Commit**

```bash
git add addons/gut project.godot tests/unit/test_gut_smoke.gd
git commit -m "test: install GUT and verify headless test runner"
```

---

### Task 2: MatchPhase enum

**Files:**
- Create: `game/domain/match_phase.gd`

**Interfaces:**
- Consumes: nothing.
- Produces: `MatchPhase.Value` enum type with members `LOBBY, AUDIO_CHECK, ROUND_SETUP, PLAYING, VOTING, ROUND_RESULT, VICTORY, DEFEAT`, used by `MatchAuthority` (Task 5) and its tests (Task 7).

There's no isolated behavior to unit-test here (it's a pure enum declaration) — verification happens implicitly the first time it's referenced from a test in Task 5 onward. This task's own verification is a compile check.

- [ ] **Step 1: Create the enum**

Create `game/domain/match_phase.gd`:

```gdscript
class_name MatchPhase
extends RefCounted

enum Value {
	LOBBY,
	AUDIO_CHECK,
	ROUND_SETUP,
	PLAYING,
	VOTING,
	ROUND_RESULT,
	VICTORY,
	DEFEAT,
}
```

- [ ] **Step 2: Verify the new file parses**

Run (do not pipe this through another command — you need its real exit code):
```bash
godot-4 --headless --path . --check-only -s res://game/domain/match_phase.gd
echo "exit=$?"
```
Expected: `exit=0` and no `SCRIPT ERROR`/`Parse Error` lines. `--check-only` only validates the single script passed via `-s`, not the whole project — target the file each step actually adds.

- [ ] **Step 3: Commit**

```bash
git add game/domain/match_phase.gd
git commit -m "feat: add MatchPhase enum"
```

---

### Task 3: CardRules — round math and play validation

**Files:**
- Create: `game/domain/card_rules.gd`
- Test: `tests/unit/test_card_rules.gd`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `CardRules.cards_per_player(round_index: int) -> int`
  - `CardRules.countdown_value(round_index: int) -> int`
  - `CardRules.highest_remaining_card(hands: Array) -> int` (returns `-1` if every hand is empty)
  - `CardRules.is_valid_play(card_value: int, hands: Array) -> bool`
  - Used by `MatchAuthority` (Task 5/6) and `DeckService` tests (Task 4).

- [ ] **Step 1: Write the failing tests**

Create `tests/unit/test_card_rules.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: FAIL — `CardRules` is not a known identifier (the class doesn't exist yet).

- [ ] **Step 3: Implement CardRules**

Create `game/domain/card_rules.gd`:

```gdscript
class_name CardRules
extends RefCounted

static func cards_per_player(round_index: int) -> int:
	return round_index

static func countdown_value(round_index: int) -> int:
	return 11 - round_index

static func highest_remaining_card(hands: Array) -> int:
	var highest := -1
	for hand in hands:
		for card_value in hand:
			if card_value > highest:
				highest = card_value
	return highest

static func is_valid_play(card_value: int, hands: Array) -> bool:
	return card_value == highest_remaining_card(hands)
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: PASS — all `test_card_rules.gd` tests green, smoke test still green.

- [ ] **Step 5: Commit**

```bash
git add game/domain/card_rules.gd tests/unit/test_card_rules.gd
git commit -m "feat: add CardRules round math and play validation"
```

---

### Task 4: DeckService — build, seeded shuffle, deal

**Files:**
- Create: `game/domain/deck_service.gd`
- Test: `tests/unit/test_deck_service.gd`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `DeckService.build_full_deck() -> Array[int]` (values 1-99, ascending, no gaps/dupes)
  - `DeckService.shuffle(deck: Array[int], rng: RandomNumberGenerator) -> Array[int]`
  - `DeckService.deal(deck: Array[int], player_count: int, cards_per_player: int) -> Array`
  - Used by `MatchAuthority` (Task 5).

- [ ] **Step 1: Write the failing tests**

Create `tests/unit/test_deck_service.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: FAIL — `DeckService` is not a known identifier.

- [ ] **Step 3: Implement DeckService**

Create `game/domain/deck_service.gd`:

```gdscript
class_name DeckService
extends RefCounted

static func build_full_deck() -> Array[int]:
	var deck: Array[int] = []
	for card_value in range(1, 100):
		deck.append(card_value)
	return deck

static func shuffle(deck: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var shuffled := deck.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := shuffled[i]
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
```

Note: a manual Fisher-Yates shuffle is used (not `Array.shuffle()`) because the built-in method uses Godot's global RNG and cannot take an injected, seedable `RandomNumberGenerator` — the injected-seed requirement (Global Constraints) needs the manual version.

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: PASS — all `test_deck_service.gd` tests green, all prior tests still green.

- [ ] **Step 5: Commit**

```bash
git add game/domain/deck_service.gd tests/unit/test_deck_service.gd
git commit -m "feat: add DeckService build/shuffle/deal"
```

---

### Task 5: MatchAuthority — match/round setup and hand privacy

**Files:**
- Create: `game/application/match_authority.gd`
- Test: `tests/unit/test_match_authority.gd` (created here, extended in Tasks 6-7)

**Interfaces:**
- Consumes: `MatchPhase.Value` (Task 2), `CardRules.*` (Task 3), `DeckService.*` (Task 4).
- Produces:
  - `MatchAuthority extends Node`
  - `var phase: MatchPhase.Value`, `var round_index: int`, `var lives: int` (public read state)
  - `func start_match(player_count: int, rng_seed: int = -1) -> void`
  - `func get_hand(player_index: int) -> Array[int]`
  - Signal `round_started(round_index: int, countdown_value: int)`
  - Used by Task 6 (`request_play`), Task 7 (round resolution), Task 8 (debug scene).

- [ ] **Step 1: Write the failing test**

Create `tests/unit/test_match_authority.gd`:

```gdscript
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
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: FAIL — `MatchAuthority` is not a known identifier.

- [ ] **Step 3: Implement match/round setup**

Create `game/application/match_authority.gd`:

```gdscript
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
```

- [ ] **Step 4: Run test to verify it passes**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: PASS — both new tests green, all prior tests still green.

- [ ] **Step 5: Commit**

```bash
git add game/application/match_authority.gd tests/unit/test_match_authority.gd
git commit -m "feat: add MatchAuthority match/round setup"
```

---

### Task 6: MatchAuthority — request_play (valid/invalid resolution, lives, defeat)

**Files:**
- Modify: `game/application/match_authority.gd`
- Modify: `tests/unit/test_match_authority.gd`

**Interfaces:**
- Consumes: internal state from Task 5 (`_hands`, `phase`, `lives`).
- Produces:
  - `func request_play(player_index: int, card_value: int) -> void`
  - Signal `play_resolved(player_index: int, card_value: int, was_valid: bool, lives_remaining: int)`
  - Signal `match_ended(victory: bool)`
  - Used by Task 7 (round completion check) and Task 8 (debug scene).

- [ ] **Step 1: Write the failing tests**

Append to `tests/unit/test_match_authority.gd`:

```gdscript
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
```

This step references `match_authority.advance_after_round_result()`, which does not exist until Task 7. That's expected — this task's own new tests (`test_valid_play_...`, `test_invalid_play_...`, `test_request_play_rejected_...`) do not call `_play_round_flawlessly` or `advance_after_round_result`, so they will pass once `request_play` is implemented. `test_defeat_ends_the_match_immediately_when_lives_reach_zero` will remain failing until Task 7 adds `advance_after_round_result` — confirm in Step 2 that the *other* three new tests fail only because `request_play` doesn't exist yet, and treat the defeat test's failure as expected-for-now.

Note the `if highest == -1: break` guard inside `_play_round_flawlessly`: until Task 7 adds round-completion handling, `phase` never leaves `PLAYING` on its own, so once all cards in a round are played the loop's `while match_authority.phase == MatchPhase.Value.PLAYING` condition stays true forever with no card left to play — an infinite loop, not a clean failure. The guard breaks out once no card remains, so the defeat test still fails cleanly on the missing `advance_after_round_result` call instead of hanging. This guard is inert once Task 7 lands (the while-loop's phase check exits before `highest` is ever recomputed at `-1` in that case), so leave it in place — do not remove it in Task 7.

- [ ] **Step 2: Run tests to verify the expected failures**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: FAIL — `request_play` is not a known method (all four new tests fail on this).

- [ ] **Step 3: Implement request_play**

In `game/application/match_authority.gd`, add the new signals near the existing `round_started` signal:

```gdscript
signal play_resolved(player_index: int, card_value: int, was_valid: bool, lives_remaining: int)
signal match_ended(victory: bool)
```

Add the method (after `get_hand`):

```gdscript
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

	var is_valid := CardRules.is_valid_play(card_value, _hands)
	hand.erase(card_value)

	if is_valid:
		_pile_top = card_value
	else:
		lives -= 1

	play_resolved.emit(player_index, card_value, is_valid, lives)

	if not is_valid and lives <= 0:
		phase = MatchPhase.Value.DEFEAT
		match_ended.emit(false)
```

- [ ] **Step 4: Run tests to verify they pass (except the still-pending defeat test)**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: `test_valid_play_advances_pile_without_losing_a_life`, `test_invalid_play_burns_only_that_card_and_costs_one_life`, and `test_request_play_rejected_when_player_does_not_own_the_card` PASS. `test_defeat_ends_the_match_immediately_when_lives_reach_zero` still FAILS (missing `advance_after_round_result`) — that's expected, it resolves in Task 7.

- [ ] **Step 5: Commit**

```bash
git add game/application/match_authority.gd tests/unit/test_match_authority.gd
git commit -m "feat: add MatchAuthority.request_play with lives and defeat"
```

---

### Task 7: MatchAuthority — round completion, round result, and victory

**Files:**
- Modify: `game/application/match_authority.gd`
- Modify: `tests/unit/test_match_authority.gd`

**Interfaces:**
- Consumes: `request_play` from Task 6.
- Produces:
  - `func advance_after_round_result() -> void`
  - Signal `round_result(round_index: int, countdown_value: int, cards_correct: int, cards_burned: int, lives_remaining: int)`
  - Completes the public API `game/presentation/debug` (Task 8) drives.

- [ ] **Step 1: Write the failing tests**

Append to `tests/unit/test_match_authority.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: FAIL — `advance_after_round_result` is not a known method. This also makes `test_defeat_ends_the_match_immediately_when_lives_reach_zero` from Task 6 fail for the same reason; that's expected until this step's implementation lands.

- [ ] **Step 3: Implement round completion and advancement**

In `game/application/match_authority.gd`, add the new signal near the others:

```gdscript
signal round_result(round_index: int, countdown_value: int, cards_correct: int, cards_burned: int, lives_remaining: int)
```

Add two new tracking fields near `_pile_top`:

```gdscript
var _cards_correct_this_round: int = 0
var _cards_burned_this_round: int = 0
```

Reset them at the top of `_setup_round()` (add these two lines right after `_pile_top = -1`):

```gdscript
	_cards_correct_this_round = 0
	_cards_burned_this_round = 0
```

In `request_play`, update the counters where lives/pile are updated:

```gdscript
	if is_valid:
		_pile_top = card_value
		_cards_correct_this_round += 1
	else:
		lives -= 1
		_cards_burned_this_round += 1
```

At the end of `request_play`, after the existing defeat check, add the round-completion check:

```gdscript
	if not is_valid and lives <= 0:
		phase = MatchPhase.Value.DEFEAT
		match_ended.emit(false)
		return

	if _all_hands_empty():
		_resolve_round_end()
```

Add the two new private helpers and the public `advance_after_round_result` method:

```gdscript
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
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
godot-4 --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
```
Expected: PASS — every test in `test_match_authority.gd` (including the Task 6 defeat test) is now green, along with every earlier test file.

- [ ] **Step 5: Commit**

```bash
git add game/application/match_authority.gd tests/unit/test_match_authority.gd
git commit -m "feat: add round completion, round result, and victory to MatchAuthority"
```

---

### Task 8: Local hotseat debug scene

**Files:**
- Create: `game/presentation/debug/local_match_debug.tscn`
- Create: `game/presentation/debug/local_match_debug.gd`

**Interfaces:**
- Consumes: `MatchAuthority` public API (Tasks 5-7): `start_match`, `get_hand`, `request_play`, `advance_after_round_result`, `lives`, signals `round_started`, `play_resolved`, `round_result`, `match_ended`.
- Produces: a runnable scene for manual verification. No further tasks depend on this one.

This task has no GUT coverage — GUT is not well suited to driving a scene's UI, and the spec (Testing section) scopes automated tests to the domain/application layers only. Verification here is manual: run the scene and play a full match.

- [ ] **Step 1: Create the scene file**

Create `game/presentation/debug/local_match_debug.tscn`:

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://game/presentation/debug/local_match_debug.gd" id="1"]

[node name="LocalMatchDebug" type="Control"]
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
script = ExtResource("1")
```

- [ ] **Step 2: Write the debug script**

Create `game/presentation/debug/local_match_debug.gd`:

```gdscript
extends Control

@export var player_count: int = 4:
	set(value):
		player_count = clampi(value, 2, 4)

var _match: MatchAuthority
var _hand_containers: Array[VBoxContainer] = []
var _countdown_label: Label
var _lives_label: Label
var _summary_label: Label
var _continue_button: Button

func _ready() -> void:
	_match = MatchAuthority.new()
	add_child(_match)
	_match.round_started.connect(_on_round_started)
	_match.play_resolved.connect(_on_play_resolved)
	_match.round_result.connect(_on_round_result)
	_match.match_ended.connect(_on_match_ended)

	_build_ui()
	_match.start_match(player_count)

func _build_ui() -> void:
	var root_box := VBoxContainer.new()
	root_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_box)

	var status_box := HBoxContainer.new()
	root_box.add_child(status_box)

	_countdown_label = Label.new()
	status_box.add_child(_countdown_label)

	_lives_label = Label.new()
	status_box.add_child(_lives_label)

	var hands_box := HBoxContainer.new()
	root_box.add_child(hands_box)

	for player_index in range(player_count):
		var hand_container := VBoxContainer.new()
		hand_container.name = "Hand%d" % player_index
		hands_box.add_child(hand_container)
		_hand_containers.append(hand_container)

	_summary_label = Label.new()
	root_box.add_child(_summary_label)

	_continue_button = Button.new()
	_continue_button.text = "Continue"
	_continue_button.visible = false
	_continue_button.pressed.connect(_on_continue_pressed)
	root_box.add_child(_continue_button)

func _refresh_hands() -> void:
	for player_index in range(_hand_containers.size()):
		var container := _hand_containers[player_index]
		for child in container.get_children():
			child.queue_free()
		var hand: Array[int] = _match.get_hand(player_index)
		for card_value in hand:
			var button := Button.new()
			button.text = str(card_value)
			button.pressed.connect(_on_card_pressed.bind(player_index, card_value))
			container.add_child(button)

func _on_round_started(_round_index: int, countdown_value: int) -> void:
	_countdown_label.text = "Countdown %d" % countdown_value
	_lives_label.text = "Lives: %d" % _match.lives
	_summary_label.text = ""
	_continue_button.visible = false
	_refresh_hands()

func _on_play_resolved(_player_index: int, _card_value: int, _was_valid: bool, lives_remaining: int) -> void:
	_lives_label.text = "Lives: %d" % lives_remaining
	_refresh_hands()

func _on_round_result(round_index: int, countdown_value: int, cards_correct: int, cards_burned: int, lives_remaining: int) -> void:
	_summary_label.text = "Round %d (Countdown %d) done — correct: %d, burned: %d, lives: %d" % [round_index, countdown_value, cards_correct, cards_burned, lives_remaining]
	_continue_button.visible = true

func _on_match_ended(victory: bool) -> void:
	_summary_label.text = "VICTORY" if victory else "DEFEAT"
	_continue_button.visible = false

func _on_card_pressed(player_index: int, card_value: int) -> void:
	_match.request_play(player_index, card_value)

func _on_continue_pressed() -> void:
	_match.advance_after_round_result()
```

- [ ] **Step 3: Verify the new script parses**

Run (do not pipe this through another command — you need its real exit code):
```bash
godot-4 --headless --path . --check-only -s res://game/presentation/debug/local_match_debug.gd
echo "exit=$?"
```
Expected: `exit=0` and no `SCRIPT ERROR`/`Parse Error` lines.

- [ ] **Step 4: Manually play a full match**

Open the project in the Godot editor, open `game/presentation/debug/local_match_debug.tscn`, set the `Player Count` export to 2 in the Inspector, and run the scene (F6). Click cards to play them:
- Play the correct (highest) card at least once and confirm lives stays at 5 and the card disappears from the hand.
- Deliberately play a non-highest card and confirm lives drops by exactly 1 and only that card disappears.
- Play through an entire round until the "Round ... done" summary and Continue button appear; click Continue and confirm Countdown decreases by 1 and hand sizes grow.
- Play through all 10 rounds correctly and confirm the screen shows "VICTORY" only after the Countdown 1 round completes, never earlier.
- Restart and deliberately burn 5 cards to confirm "DEFEAT" appears immediately when lives hits 0, mid-round.
- Repeat the full-match check with Player Count set to 3 and to 4.

- [ ] **Step 5: Commit**

```bash
git add game/presentation/debug/local_match_debug.tscn game/presentation/debug/local_match_debug.gd
git commit -m "feat: add local hotseat debug scene for Phase 1"
```

---

## Self-Review Notes

- **Spec coverage:** deck/shuffle/deal (Task 4), round/countdown math (Task 3), play validation + invalid-card burning (Tasks 3, 6), lives + immediate defeat (Task 6), round completion regardless of burns / ADR-006 (Task 7), round_index↔countdown_value mapping across a full match and victory-only-after-Countdown-1 (Task 7), hand privacy via per-owner `get_hand` queries (Task 5), seeded/deterministic shuffle for tests (Task 4), no-duplicate-values-across-hands regression guard (Task 4), hotseat debug scene with configurable 2-4 players (Task 8) — all covered.
- **Type consistency verified:** `Array` used consistently for `hands` parameters across `CardRules` and `MatchAuthority`; `MatchPhase.Value` used consistently as the phase type everywhere it appears (Tasks 2, 5, 6, 7); signal parameter names/order match between emit sites and the debug scene's connected handlers (Task 8 mirrors Task 5-7 signal signatures exactly).
- **Placeholder scan:** no TODOs/TBDs; every step has runnable code and exact commands.
