# PulseArena: 3-minute demo script

**Goal:** the judges see one action on one phone change every screen within a second,
and see that it only works because the room plays together.

## Before you go on stage (15 minutes before)

- [ ] Laptop on the projector, Chrome full screen (F11) at `https://PROJECT-ID.serverpod.space/`
- [ ] Two phones on **mobile data** (venue Wi-Fi can be slow), screens on, brightness up,
      reactions tested
- [ ] Gnani key set on Cloud (`serverpod cloud password set gnaniApiKey`), narration tested once
- [ ] Laptop mic allowed in Chrome (site settings) and tested with one voice question
- [ ] Volume up, laptop audio on the hall speakers
- [ ] Two teammates ready to join on their phones. Ask judges to join too: more phones means more wow
- [ ] **Do not** create the room in advance: creating it live takes 2 seconds and the code is fresh
- [ ] Backup: if voice fails, tap the 💬+ button on the stage and type the question (same result)

## The script

| Time | On screen | You say |
|---|---|---|
| **0:00–0:20** | Home screen | "At every event, the audience sits on their phones, alone. PulseArena turns all those phones into **one** live game. No app install, no sign-up." |
| **0:20–0:45** | Host → **Live demo deck** → lobby with QR | "I open a room. Scan this." Phones (and judges) join, and bubbles pop up live. "Each phone joined through a Serverpod streaming connection. The room lives in PostgreSQL, so a late joiner or a refreshed phone gets the current state at once." |
| **0:45–1:15** | Round 1 (poll) → round 2 (quiz) | Press Space. Narration reads the question (Gnani TTS). "Watch the bars." Votes fill live on every screen. Quiz: "Faster answers score more." When the last phone answers, **the reveal fires everywhere together**. "The correct answer never left the server until now: it's a server-only field." |
| **1:15–1:45** | **Tug of war** | "This one only works if the room plays together." 3-2-1, everyone taps, the rope moves on the projector and on every phone. "Taps are batched on the phone and summed on the server, about 8 updates a second to every screen." The winner gets 400 points each. |
| **1:45–2:25** | 🎙 mic → speak in Hindi or Punjabi | Say: *"पंजाब की राजधानी क्या है? विकल्प चंडीगढ़, अमृतसर या लुधियाना। सही जवाब चंडीगढ़"* → the editor shows the transcript, options and correct answer → **Play next** → Space. "I just asked the room a question by voice, in Hindi. Gnani transcribed it on our server, the key never touched the app, and it's on every phone." |
| **2:25–2:45** | Leaderboard → Final results podium | Reactions flying. "Streaks, live leaderboard, podium." |
| **2:45–3:00** | Podium | "Serverpod streams, PostgreSQL rooms, deployed on Serverpod Cloud, live right now at this URL. Classrooms, fests, conferences: any room becomes one experience. Thank you." |

## If something goes wrong

- **A phone shows "Reconnecting":** it recovers by itself. Keep talking.
- **Voice is slow:** say "while Gnani thinks…" and continue. If it fails, tap the 💬+
  button, type the question and press **Play next**. The live effect is the same.
- **The host refreshes the page by accident:** Home → "Back to your room ABCD" restores it.
- **Need to skip ahead:** ⋮ menu → "Skip to final results".

## Talking points for judges' questions

- **Why Serverpod?** One language end to end. The generated client gives typed calls and
  typed streams. Streaming methods, server events, PostgreSQL models with relations, and
  Cloud deploy in one stack.
- **Scale:** one WebSocket per device. Taps are batched (4 per second per phone) and the
  server sends tug totals at most about 8 times a second, so 200 players is fine. For several
  server instances, Serverpod's Redis-backed messages make the channels global with no code
  change (`MessageScope.auto`).
- **Fairness and cheating:** the answer stays on the server, one answer per player is
  enforced by a unique index, timing is measured on the server, and tap batches are capped.
- **Privacy:** anonymous, no location, data deleted after the game.
- **Accessibility:** answers use a letter and a color, never color alone. Screen reader
  labels, and reduced motion is respected.
