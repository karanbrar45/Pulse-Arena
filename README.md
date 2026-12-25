# PulseArena

**One room. Every phone. One heartbeat.**

LightHouse × Serverpod hackathon · Track **01 — Here, Together**

PulseArena turns everyone in a room into one live game. The host puts the stage on a
projector; people scan a QR code and their phones join instantly, in the browser, with no
install and no sign-up. Every vote, answer and emoji appears on every screen within a
fraction of a second. The tug of war only works when the whole room plays: two teams
hammer their phones and one rope moves on every screen. The host can also ask the room
a new question **by voice, in English, Hindi, Punjabi or another Indian language**. Gnani
turns the speech into a question, and the stage reads it aloud.

| | |
|---|---|
| **Users** | Event hosts, teachers, club leads, hackathon MCs, and the audience in the room |
| **Join** | QR code or 4-letter code, anonymous nickname + emoji |
| **Live** | Serverpod streaming methods over one WebSocket per device |
| **Data** | PostgreSQL: rooms, players, rounds, answers (deleted after the game) |
| **Voice** | Gnani speech-to-text (Prisma) and text-to-speech (Timbre), called from the server |
| **Deploy** | Serverpod Cloud: API + database + hosted Flutter web app |

---

## What you can demo

1. **Join in 5 seconds.** Scan the QR code on the stage and pick a nickname and an emoji.
   You land on a team, and your bubble pops up on the big screen.
2. **Live quiz and polls.** The question opens on every phone at once, with a synced
   countdown. Answer bars fill live during polls. The moment the last person answers, the
   reveal fires on every screen together. Faster answers score more, and streaks earn bonuses.
3. **Tug of war.** Team Red against Team Blue. 3-2-1, then everyone taps. The rope on the
   stage and on every phone moves about 8 times a second. The winning team gets 400 points each.
4. **Voice host (Gnani).** The host taps the mic and says: *"पंजाब की राजधानी क्या है?
   विकल्प चंडीगढ़, अमृतसर या लुधियाना। सही जवाब चंडीगढ़"*. It becomes a quiz with the
   correct answer marked, playing next. With narration on, the stage reads every question
   aloud in the room's language.
5. **Emoji reactions** float up over the stage with the sender's name, at any time.

Plus: late joiners and refreshed phones get the current state at once, phones reconnect
automatically, the host can remove a player, and rooms delete themselves after the game.

---

## Architecture

```
 Big screen (Flutter web)            Phones (Flutter web or Android)
        │  client.stage.*                   │  client.player.*
        │  client.voice.*                   │
        └───────────── client.arena.watch(code)  ◄── live stream (WebSocket)
                              │
                  Serverpod 4 server ─────────────────────────────────┐
                  StageEndpoint   PlayerEndpoint   ArenaEndpoint       │
                  VoiceEndpoint ──► Gnani STT/TTS (key on server only) │
                              │                                        │
                          ArenaHub (game engine)                       │
                  • per-room lock: one state change at a time          │
                  • round timers: auto-reveal when time is up          │
                  • tug ticker: pushes totals every 120 ms             │
                  • presence: who is online                            │
                              │ session.messages.postMessage(channel)  │
                              ▼                                        │
                  PostgreSQL: arena_room ─┬─ arena_player ─┐           │
                                          └─ arena_round ──┴─ arena_answer
```

**Request flow:** Flutter app → generated client → server endpoint → ArenaHub → PostgreSQL,
then `postMessage` on the room's channel → every open `watch` stream → every screen.

### How Serverpod is used (not just as storage)

| Serverpod feature | Used for |
|---|---|
| **Streaming methods** (`Stream<ArenaEvent> watch(...)`) | One live stream per device. The first event is always a full snapshot, so late joiners and reconnecting phones are in sync at once |
| **Server events** (`session.messages`) | Each room is a channel. Answers, reactions, tug totals and phase changes go to every screen |
| **PostgreSQL models** with relations, cascade deletes and unique indexes | Rooms, players, rounds, answers. A unique (round, player) index enforces one answer each; deleting a room removes everything |
| **`scope=serverOnly` fields** | The correct answer and the token hashes never leave the server, so a phone cannot read the answer early |
| **Transactions** | Scoring a whole round and changing the phase happen atomically |
| **Passwords** (`session.passwords['gnaniApiKey']`) | The Gnani key stays on the server, set on Cloud with `serverpod cloud password set` |
| **`Serverpod.instance.withSession`** | Timers close rounds on the server, even if the host does nothing |
| **Serializable exceptions** (`ArenaException`) | Friendly errors shown as-is in the app |
| **Serverpod Cloud** | API, managed PostgreSQL and the hosted Flutter web app that the QR code points to |

### Data model

| Table | Key fields |
|---|---|
| `arena_room` | `code` (unique), `phase`, `currentRound`, `roundStartedAt/EndsAt`, `language`, `tugRed/Blue`, `hostTokenHash` (server only) |
| `arena_player` | `roomId` → room (cascade), `nickname`, `avatar`, `team`, `score`, `streak`, `lastPoints`, `tokenHash` (server only) |
| `arena_round` | `roomId` → room (cascade), `orderIndex` (unique per room), `kind` (quiz/poll/tug), `prompt`, `options`, `correctIndex` (server only), `timeLimitSeconds` |
| `arena_answer` | `roundId` → round (cascade), `playerId` → player (cascade), `choiceIndex`, `msTaken`, `points` (unique per round and player) |

### Endpoints

| Endpoint | Methods |
|---|---|
| `stage` (host) | `createRoom`, `createRoomFromDeck`, `verify`, `addRound`, `advance`, `endGame`, `closeRoom`, `kick` |
| `player` | `join`, `rejoin`, `answer`, `tap`, `react` |
| `arena` | `snapshot`, `watch` (stream) |
| `voice` | `isEnabled`, `draftRound` (Gnani STT → round), `speak` (Gnani TTS) |

### Game flow (server state machine)

```
lobby ─► question ─► reveal ─► leaderboard ─► next question … ─► ended
              (poll: reveal ─► next round)
         tug ─► tugResult ─► leaderboard
```
A round closes when the host presses Next, when the timer runs out (server timer), or as
soon as every online player has answered.

### Security and privacy

- **Authorization on the server, on every call.** Host actions need the host token. Player
  actions need the player's token. Only SHA-256 hashes are stored, and they are compared in
  constant time.
- **No accounts, no personal data.** Only a nickname and an emoji. No location, no email.
  Rooms are deleted 30 minutes after the game ends (abandoned rooms after 6 hours), or at
  once with "Close room".
- **Input is validated** on the server: lengths, option counts, time limits, allowed
  emojis and avatars, at most 200 players and 30 rounds.
- **Rate limits:** tap batches are capped (which stops auto-clickers), reactions are
  throttled, and voice calls are limited per room.
- **No secrets in code or Git.** The Gnani key lives in `config/passwords.yaml` (ignored by
  Git) or in Serverpod Cloud passwords.
- **The answer is hidden during a quiz.** Live counts are only sent for polls.
- **Mic permission** is asked only when the host taps the mic, with an explanation shown first.

---

## Set up (App Studio, about 10 minutes)

1. Install **Serverpod App Studio**, create a project named **`pulse_arena`** (any name
   works, the installer adapts) and wait until the preview runs.
2. Copy PulseArena into it:
   - macOS / Linux: `./install.sh /path/to/pulse_arena`
   - Windows: `powershell -ExecutionPolicy Bypass -File .\install.ps1 C:\path\to\pulse_arena`

   The installer copies the server code (models, endpoints, game engine, tests) and the
   Flutter app, adds the packages to both `pubspec.yaml` files, and adds the Android mic
   permission. Your generated `main.dart` is kept as `main.dart.appstudio.bak`.
3. In your coding agent inside the project, say:
   > Run pub get in the server and Flutter packages, run serverpod generate, then create
   > and apply the database migration. Do not edit generated code.
4. **Voice (optional, recommended):** get a key at <https://app.gnani.ai/voice> and add it to
   `pulse_arena_server/config/passwords.yaml`:
   ```yaml
   development:
     gnaniApiKey: 'YOUR_GNANI_KEY'
   ```
   Restart the server. Without a key the app works fully and the mic button is hidden.
5. Open the app → **Host on the big screen** → **Live demo deck**. Open the join link on
   another device (or a second browser window) and play.

**Command line instead of App Studio:** `serverpod create pulse_arena`, run the installer,
then in `pulse_arena_server`: `dart pub get && serverpod generate && serverpod create-migration`,
and `serverpod start`.

### Run the tests

```bash
cd pulse_arena_server
dart test
```
The unit tests cover scoring, validation and the English/Hindi/Punjabi voice parser. The
integration tests drive a full room: teams, duplicate nicknames, host authorization, a poll
auto-closing, quiz scoring with the answer hidden until the reveal, a voice-style "play
next" round, the live stream's first snapshot, and closing a room.

---

## Deploy to Serverpod Cloud (mandatory)

Run from the project root (or use App Studio's deploy button):

```bash
serverpod cloud auth login
serverpod cloud launch                    # pick a project ID, keep the database enabled
serverpod cloud password set gnaniApiKey  # paste the Gnani key when asked
serverpod cloud deploy
```
If the upload times out, add `--timeout 600s` to the launch command.

- Web app (the QR code points here): `https://PROJECT-ID.serverpod.space/`
- API: `https://PROJECT-ID.api.serverpod.space/`

For an Android build, set `apiUrl` in `pulse_arena_flutter/assets/config.json` to the API
link and rebuild. The hosted web app picks up the right address by itself.

**Live check before submitting:** open the web link in a private window on your laptop,
host the demo deck, join from your phone on mobile data, and play one quiz and the tug of
war. Make sure `config/passwords.yaml` is not committed.

---

## Project structure

```
pulse_arena_server/
  lib/src/models/          .spy.yaml models (tables, view models, events, exception)
  lib/src/endpoints/       stage, player, arena (stream), voice
  lib/src/arena/           arena_hub.dart  game engine (locks, timers, scoring, presence)
                           rules.dart      limits, validation, scoring
                           decks.dart      ready-made decks
                           gnani_client.dart  Gnani STT + TTS over HTTPS
                           voice_parser.dart  speech → quiz/poll (EN/HI/PA)
  test/unit/, test/integration/
pulse_arena_flutter/lib/
  core/        client, theme, constants, server clock, session store, audio
  providers/   arena_controller (live stream + reconnect), host_controller, player_controller
  features/    home, join, player, host (setup, stage, round editor, voice sheet)
  widgets/     option tile, countdown, tug rope, reactions, leaderboard, podium
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `column does not exist` / table missing | Ask your agent to create and apply the database migration |
| Mic button missing | No `gnaniApiKey` password on this server. Add it and restart or redeploy |
| "The voice service said no (401)" | Wrong Gnani key. Set it again with `serverpod cloud password set gnaniApiKey` |
| Mic blocked in the browser | Microphones only work on `https://` or `localhost`. Allow the mic in the site settings |
| Phones on the local network can't connect | Use the Cloud URL for the demo. Locally, run the app with `--dart-define=SERVER_URL=http://YOUR_LAPTOP_IP:8080/` |
| Agent tries to install Flutter | Tell it the project runs in App Studio |
| `material_ui` import errors | Change `lib/core/ui.dart` to `export 'package:flutter/material.dart';` |

## What's next

Saved decks per host, AI-generated rounds from a topic, a spectator display mode, team
names chosen by the room, and a "Pulse map" of reaction intensity over the session.

---

Built with Flutter, Riverpod, Serverpod 4 and PostgreSQL. Voice by Gnani.
