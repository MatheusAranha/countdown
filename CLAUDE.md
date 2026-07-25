# CLAUDE.md

## Purpose and source of truth

Build a stable Godot game jam project with clear, maintainable code. Apply Clean Architecture pragmatically: protect gameplay rules and multiplayer invariants without adding enterprise abstractions that do not help the jam.

Read the latest GDD and accepted ADRs before changing rules or architecture. They are the source of truth. If this file conflicts with an accepted ADR, follow the ADR and update this file.

## Game context

- Cooperative 2D card game for 2–4 players.
- The deck has unique cards from 1 to 99; the team plays all dealt cards in descending order without saying any number.
- The group starts with 5 shared lives.
- A wrong play burns only the submitted card, removes 1 life, and leaves all other cards in their owners' hands.
- There are 10 rounds. Internally, `round_index` is 1–10 and cards per player equal `round_index`.
- The UI presents progression as `Countdown 10` to `Countdown 0`.
- During an active round, `countdown_value = 11 - round_index`.
- `Countdown 0` is victory, not another playable round. There is no mandatory timer.
- English and Brazilian Portuguese are supported; one language is selected per lobby.
- All seats reuse the same character art in the jam version.

## Non-negotiable invariants

Do not change these without explicit approval and an ADR update.

1. The host is authoritative for every match-critical decision.
2. Clients send intentions and never commit play, vote, life, phase, or result state.
3. A private hand is sent only to its owner and never enters public replicated state.
4. The host serializes and validates play requests against the latest state.
5. An invalid play removes only its submitted card and one shared life.
6. A round ends only when every active hand is empty.
7. `Countdown 0` appears only with victory.
8. STT runs locally on each player's outgoing microphone audio.
9. Raw audio and full transcripts are not sent to the host for STT.
10. STT detections and manual callouts open a vote; they never penalize directly.
11. Yes wins with at least half of active players: `required_yes = ceil(active_players / 2.0)`.
12. The game remains playable with STT disabled through manual callout and voting.
13. Seats are canonical and are never compacted differently per client.
14. Look direction is sent as a semantic absolute target, never raw mouse coordinates.

## Canonical table seats

The host owns `peer_id -> seat_id`.

```text
SOUTH = 0, WEST = 1, NORTH = 2, EAST = 3
Fill order: SOUTH, NORTH, WEST, EAST
delta = (target_seat - observer_seat + 4) mod 4
0 = self, 1 = left, 2 = front, 3 = right
```

- With 2 players, host and guest are opposite.
- With 3, the host sees the first guest in front and the second on the left.
- Empty seats remain logically empty.
- If A sees B on the left, B sees A on the right. Opposite players see each other in front.

## Architecture

Use four lightweight boundaries:

- **Domain:** deterministic card rules, round/countdown math, lives, votes, phases, seat relationships, and legal transitions. No scenes, UI, plugins, or global state.
- **Application:** `MatchAuthority`, play handling, voting, seat resolution, and match orchestration.
- **Infrastructure:** small project-owned adapters for GD-Sync/networking, VOIP, local STT, configuration, and platform APIs.
- **Presentation:** scenes, input, UI, animation, audio, and visual effects. It renders committed state and emits intentions; it does not decide rule outcomes.

Dependency direction:

```text
Presentation -> Application -> Domain
Infrastructure -> Application/Domain ports
Domain -> nothing project-specific
```

Prefer typed `RefCounted` objects for pure rules and Nodes for Godot lifecycle or RPC integration. Add an interface only when it isolates an external system, enables a meaningful test, or prevents rule duplication.

Suggested structure:

```text
res://game/{domain,application,infrastructure,presentation}/
res://shared/{config,localization,utilities}/
res://assets/{art,audio,fonts}/
res://tests/{unit,integration}/
```

Adapt existing code instead of reorganizing working files without a clear benefit. Avoid dumping grounds such as `helpers/`, `misc/`, or a large `managers/` folder.

## Godot and GDScript standards

- Respect the Godot version configured by the repository; never upgrade it silently.
- Follow the official GDScript style guide and existing repository conventions.
- Use typed GDScript for production code, including parameters and return types.
- Use tabs, UTF-8, LF, and one final newline.
- Use `snake_case` for files, variables, functions, and signals; `PascalCase` for named classes; `CONSTANT_CASE` for constants.
- Use `class_name` for stable project-level types, not every small script.
- Prefer guard clauses, focused functions, explicit enums, and named constants.
- Do not use `Dictionary` as an unvalidated universal model. Validate network payloads at the boundary and convert them to typed data.
- Comments explain why or a constraint, not what the code already states.
- Use `##` documentation comments for public reusable APIs.
- Remove dead code instead of commenting it out.
- Never edit generated `.godot/`, `.import/`, cache files, or manually invent UIDs.
- Keep `.tscn` and `.tres` edits minimal and inspect their diffs.

## Scene and dependency rules

- A scene represents one cohesive component, object, screen, or subsystem.
- Use parent-child relationships only when the child shares the parent's lifecycle.
- Prefer composition over deep scene/script inheritance.
- Keep scene scripts focused on wiring, lifecycle, input, and presentation.
- Move deterministic rules out of Nodes.
- Call owned children directly; use signals across branches or from child to parent.
- Avoid global event buses, absolute node paths, and SceneTree-wide dependency lookup.
- Prefer typed exports, `%UniqueName`, and typed `@onready` references.
- Autoload only a true cross-scene singleton such as configuration, localization, or a persistent network-session facade.
- The active match state belongs to `MatchAuthority`, not an arbitrary global.

## Match state machine

```text
Lobby -> AudioCheck -> RoundSetup -> Playing
Playing -> Voting -> Playing
Playing -> RoundResult -> RoundSetup | Victory | Defeat
```

Only the host commits transitions. Centralize legal transitions, reject commands in an invalid phase, and block plays during setup, voting, and result resolution. UI visibility is never the source of truth for the phase.

## Multiplayer rules

The host owns deck/shuffle/deal, seats, hands, phase, round/countdown, piles, lives, votes, and final results.

Every host request handler validates sender, canonical seat, phase, ownership, request/event ID, duplication, and legality before mutation.

- Use reliable delivery for deals, plays, votes, lives, phases, and results.
- Keep VOIP and high-frequency presentation data outside reliable gameplay flow.
- Use request IDs so retries cannot apply an action or penalty twice.
- Queue near-simultaneous plays on the host and revalidate each against current state.
- Send each hand through an owner-targeted message only.
- Public state may expose hand counts, never private card values.
- If the host disconnects, end the MVP match and return clients to the lobby.
- Do not mix two replication frameworks in one gameplay flow without an ADR.

## VOIP, STT, privacy, and look targets

- Capture the local microphone once when possible and feed both outgoing VOIP and local STT.
- Never decode all remote VOIP streams for centralized STT.
- Load only the language model selected by the lobby.
- Store EN/PT number-word lexicons as versioned data; normalize and deduplicate STT candidates.
- Automatic detection and manual callout use the same host-owned voting flow.
- STT failure degrades to manual callout with actionable UI feedback.
- Never persist raw audio or full transcripts, or log private hands, transcripts, credentials, or sensitive payloads.
- Do not add or replace VOIP/STT dependencies without approval. Verify installed API versions instead of guessing method names.
- Look intents are `LOOK_OWN_HAND`, `LOOK_TABLE`, or `LOOK_PLAYER(seat_id)`.
- Convert cursor zones to an absolute `seat_id` before sending. Receivers resolve their own perspective.
- Send a look update only after a stable target change, using the GDD's 100–150 ms stabilization window.

## UI, art, and localization

- UI reads committed state and emits intentions. Animation timing never decides rules.
- All occupied seats reuse the same front/side character kit.
- Mirror side art only when it cannot invert text, numbers, or asymmetric props.
- Identity comes from nameplates, seat position, and voice indicators.
- Generate card values as high-contrast text, not 99 separate textures.
- Do not hardcode player-facing strings. Use localization keys from the start.
- Test both languages and do not communicate status through color alone.

## Testing and validation

Use the repository's existing framework; do not add one without approval. Use an injected or seeded shuffle for repeatable tests without weakening runtime randomness.

Prioritize deterministic tests for ordering, invalid-card burning, lives, round completion, round/countdown mapping, victory, 2/3/4-player vote thresholds, duplicate events, seat perspectives, phase transitions, and simultaneous plays.

Integration checks must cover 2, 3, and 4 clients; private hands; public-state privacy; consistent seats; simultaneous plays; manual/STT vote parity; EN/PT lobbies; host disconnect; and STT-disabled play.

## Working method and definition of done

Before coding, inspect `project.godot`, addons, relevant GDD/ADRs, nearby code, and tests. State undefined product assumptions and implement the smallest coherent change. Preserve unrelated user changes and avoid speculative refactors.

Before finishing:

1. Run repository formatting, parser, tests, and export checks that are available.
2. Verify the affected Godot and 2/3/4-player flows.
3. Inspect warnings and relevant scene/resource diffs.
4. Confirm no private cards, transcripts, secrets, or generated files entered the diff.
5. Report behavior, files, validation, and remaining risks.

A change is done only when it matches the GDD/ADRs, keeps rules out of UI/network adapters, preserves host authority and hand privacy, resolves seats consistently, keeps STT optional, supports EN/PT, and passes relevant checks.

## Ask before proceeding

Ask before changing a core rule, invariant, authority model, private-hand transport, seat math, fallback, dependency, Godot version, host strategy, or broad project structure. Also ask before destructive or difficult-to-reverse changes.

For small reversible implementation details, follow existing conventions and choose the simplest solution.

## Official references

- https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html
- https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/static_typing.html
- https://docs.godotengine.org/en/stable/tutorials/best_practices/scene_organization.html
- https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html
