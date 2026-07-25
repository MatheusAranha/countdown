# Phase 1 — Core Local Rules Engine

Status: Approved
Date: 2026-07-24
Source of truth: `Countdown_Mini_GDD_ADR_v0.5.docx` (§2, §5.2 Phase 1, §6, ADR-006), `CLAUDE.md`

## Purpose

Deliver a complete, playable-on-one-machine match loop with no networking, VOIP, STT,
or art: shuffle/deal, private-by-construction hands, play validation, lives, and the
round/countdown progression from Countdown 10 to Countdown 0. This is the GDD's Phase 1
("Core local") exit criterion: "Partida completa em uma máquina."

This is the first of six phases defined in the GDD (§5.2). Networking (Phase 2), voice
(Phase 3), STT (Phase 4), art (Phase 5), and polish (Phase 6) are explicitly out of
scope here and will each get their own spec.

## Deliverable

1. Domain + application GDScript classes implementing deck, hand, round/countdown math,
   play validation, lives, and the match phase state machine (the subset reachable
   without networking or voice).
2. A minimal local hotseat debug scene: launched with a configurable player count
   (2-4), showing each simulated hand, letting the user click a card to request a play,
   and displaying round summaries and the final victory/defeat result. This is a debug
   tool, not the final game UI — no art, animation, or localization is required.
3. GUT unit tests covering deck integrity, round/countdown math, play validation
   (including invalid-card burning), lives, round completion, and victory/defeat
   transitions for 2, 3, and 4 players.

## Architecture

```text
res://game/domain/
  card_rules.gd     # class_name CardRules — static: cards_per_player(), countdown_value(),
                     #   highest_remaining_card(), is_valid_play()
  match_phase.gd     # class_name MatchPhase — enum: LOBBY, AUDIO_CHECK, ROUND_SETUP,
                     #   PLAYING, VOTING, ROUND_RESULT, VICTORY, DEFEAT
  deck_service.gd     # class_name DeckService — build_full_deck(), shuffle(rng),
                     #   deal(deck, player_count, cards_per_player)

res://game/application/
  match_authority.gd  # class_name MatchAuthority extends Node

res://game/presentation/debug/
  local_match_debug.tscn  # hotseat scene: 2-4 hand panels, play controls, round summary
  local_match_debug.gd

res://tests/unit/
  test_card_rules.gd
  test_deck_service.gd
  test_match_authority.gd
```

### Key decisions

- **Cards are plain `int`** (1-99). A card's value is its identity; a wrapper class
  would add ceremony without benefit. Hands are `Array[int]`.
- **`MatchPhase` includes every phase from the GDD's state machine** (`LOBBY`,
  `AUDIO_CHECK`, `VOTING`, ...) even though Phase 1 only reaches
  `ROUND_SETUP → PLAYING → ROUND_RESULT → {ROUND_SETUP | VICTORY | DEFEAT}`. This avoids
  a breaking enum change when Phase 2/3 add lobby and voting phases.
- **`MatchAuthority` extends `Node`, not `RefCounted`.** It holds no scene-tree behavior
  yet, but Phase 2 adds `@rpc` methods to this same class for host authority. Starting
  as a `Node` avoids a base-class migration later.
- **Hand privacy is respected structurally even though everything is local.**
  `MatchAuthority` never broadcasts all hands together in one signal or method call.
  Presentation queries `get_hand(player_index) -> Array[int]` per hand panel, one call
  per owner. This costs nothing now and means Phase 2's "owner-targeted message only"
  rule (invariant #3) doesn't require touching this API shape.
- **`DeckService.shuffle(rng: RandomNumberGenerator)` takes an injected RNG.** Production
  code seeds it randomly at match start; tests pass a fixed seed for determinism, per
  CLAUDE.md's testing guidance. `MatchAuthority` creates a single `RandomNumberGenerator`
  in `start_match()` and reuses that same instance for every round's shuffle — it is not
  recreated or reseeded per round — so a seeded match produces a fully deterministic
  sequence of hands across all 10 rounds.
- **No duplicate values across hands is structural, not validated.**
  `DeckService.deal()` shuffles the full 99-card deck once and pops cards off
  sequentially into each hand in turn — it never draws independently per hand — so no
  value can appear in two hands in the same round. A test asserts this explicitly as a
  regression guard for 2, 3, and 4 players.
- **Simultaneous-play queuing is out of scope for Phase 1.** The GDD's "fila serial no
  host" (ADR context, §8 risks) only matters once concurrent network requests exist.
  Hotseat clicks are inherently sequential.

## Data flow (one round)

1. `MatchAuthority.start_match(player_count, rng_seed := -1)` sets lives=5,
   round_index=1, phase=ROUND_SETUP, then calls `_setup_round()`.
2. `_setup_round()`: build+shuffle the deck, deal `CardRules.cards_per_player(round_index)`
   cards to each active player, clear the pile, set phase=PLAYING, emit
   `round_started(round_index, countdown_value)`.
3. Presentation calls `request_play(player_index, card_value)` per click.
4. `MatchAuthority` validates phase == PLAYING and that `card_value` is in that player's
   hand, then checks `CardRules.is_valid_play(card_value, hands)`:
   - **Valid**: remove from hand, set pile top to `card_value`, emit
     `play_resolved(player_index, card_value, true, lives)`.
   - **Invalid**: remove (burn) the card from hand, decrement lives, emit
     `play_resolved(player_index, card_value, false, lives)`. If lives reach 0, set
     phase=DEFEAT and emit `match_ended(false)` immediately — the match does not wait
     for hands to empty.
5. If all active hands are empty (regardless of any burns, per ADR-006), set
   phase=ROUND_RESULT and emit
   `round_result(round_index, countdown_value, cards_correct, cards_burned, lives)`.
6. The debug scene displays the summary with a "Continue" control that calls
   `advance_after_round_result()`:
   - If `round_index == 10`, set phase=VICTORY and emit `match_ended(true)`.
   - Otherwise increment `round_index`, set phase=ROUND_SETUP, and call
     `_setup_round()` again.

## Error handling

All rejections are guard clauses; nothing throws.

- `request_play` no-ops (with `push_warning`) when phase != PLAYING, `player_index` is
  out of range, or the card is not present in that player's hand. This mirrors the
  ownership/phase checks the future host will perform on every request (invariant #4).
- A life loss is checked for defeat immediately, before checking round completion, so a
  match can end mid-round rather than waiting for hands to empty.

## Testing

Framework: GUT (Godot Unit Test), added as a project addon dependency for this phase.

- `test_card_rules.gd` — `cards_per_player()`/`countdown_value()` match the GDD's
  2/3/4-player table (§2.2) exactly; `is_valid_play()` against various hand
  configurations, including ties at the top and an empty-hands edge case.
- `test_deck_service.gd` — a full deck is exactly 1-99 with no gaps or duplicates; a
  seeded shuffle is deterministic across runs; dealt hands never share a value, for 2,
  3, and 4 players.
- `test_match_authority.gd` — a valid play advances the pile; an invalid play burns only
  that card and costs exactly one life (ADR-006); a round completes only when all hands
  are empty even with burned cards; round_index/countdown_value mapping holds across a
  full 10-round match; victory fires only after Countdown 1 completes; defeat fires
  immediately at 0 lives, even mid-round.

## Out of scope (explicitly deferred)

- Networking, seats, host/client separation, RPCs (Phase 2).
- VOIP, manual Callout, voting (Phase 3).
- STT (Phase 4).
- Art, animation, localization strings (Phase 5/6). The debug scene uses placeholder
  Godot UI controls only.
- Simultaneous/concurrent play requests (becomes relevant with real networking in
  Phase 2).
