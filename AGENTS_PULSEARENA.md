# About this app (append to the project's AGENTS.md)

PulseArena is a live, multi-phone party game for one room (LightHouse × Serverpod,
track "Here, Together"). The host runs the "stage" on a big screen; players join from
their phones with a 4-letter code or QR. The game is quizzes, polls, a tug of war and emoji
reactions, plus host voice questions through Gnani.

- Server game logic lives in `lib/src/arena/arena_hub.dart` (per-room lock, timers,
  scoring, presence, tug ticker). Validation and limits are in `lib/src/arena/rules.dart`.
- Endpoints: `stage` (host, token-checked), `player` (player token), `arena` (snapshot +
  `watch` stream), `voice` (Gnani STT/TTS; key in passwords as `gnaniApiKey`).
- Every state change ends with a snapshot broadcast on channel `pulse-arena/<CODE>`.
- `correctIndex` and the token hashes are `scope=serverOnly`. Never expose them through a
  view model while a question is open.
- Flutter: Riverpod `Notifier`s in `lib/providers/`, screens in `lib/features/`. The UI
  library import goes through `lib/core/ui.dart`.
- No secrets in code. No sign-in: players are anonymous by design.
