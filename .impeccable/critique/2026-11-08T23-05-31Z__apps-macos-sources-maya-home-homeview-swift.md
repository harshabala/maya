---
target: Home
total_score: 27
max_score: 40
na_heuristics: 
p0_count: 0
p1_count: 2
target_identity: "file:/Users/harshabalakrishnan/worktrees/maya/path-to-10/apps/macos/Sources/Maya/Home/HomeView.swift"
target_fingerprint: "sha256:44ed04882fa33f06eff5a412853da6a7c5b63d4ca9010095bf68da831671c4b0"
target_path: /Users/harshabalakrishnan/worktrees/maya/path-to-10/apps/macos/Sources/Maya/Home/HomeView.swift
timestamp: 2026-11-08T23-05-31Z
slug: apps-macos-sources-maya-home-homeview-swift
---
# Critique: Home (HomeView.swift)

Method: design review only (detector not applicable, native platform)

| # | Heuristic | Score | Key issue |
|---|---|---|---|
| 1 | Visibility of system status | 3 | Source and listen-only always visible; shown in four places at once |
| 2 | Match system / real world | 2 | "later phase", "core", "Session 6ef9cedc", "Session recorded" after a replay |
| 3 | User control and freedom | 3 | Nothing destructive; palette dismisses with Esc |
| 4 | Consistency and standards | 3 | Two different Ask placeholder replies |
| 5 | Error prevention | 3 | Recording honestly disabled; replay values labelled "Recorded" invite misreading |
| 6 | Recognition rather than recall | 2 | Unconfirmed-controller ring explained only in a tooltip; names truncate |
| 7 | Flexibility and efficiency | 3 | Cmd-K palette, inspector on every value |
| 8 | Aesthetic and minimalist design | 3 | Strong first viewport; replay status x4, "Recorded" x4 |
| 9 | Error recovery | 3 | Core offline: plain words plus Try again; "core" is jargon |
| 10 | Help and documentation | 2 | Subtitles help; no contextual help beyond tooltips |
| Total | | 27/40 | Acceptable |

## Priority issues
1. [P1] Replay values carry the provenance "Recorded" (RX 1,000 Hz, Bitrate 500 kbps from a synthetic fixture). Reads as a capture from the car; PRODUCT.md says the bitrate is assumed and fixtures are not evidence. Fix: provenance "From replay" for fixture sources; bitrate "Declared by the recording". clarify / harden.
2. [P1] Ask Maya is a live-looking input that can't answer, open by default in a full column, with "later phase" jargon and two different replies. Fix: open on Inspector by default; Ask says what it needs ("Needs Claude and Gemini keys") once. clarify.
3. [P2] Same status in four places (toolbar pill, sidebar card, Vehicle capsule, status bar); the name Maya four times. distill.
4. [P2] Vehicle identity and page actions sit below the fold inside the Vehicle header; Load replay, the primary action, is mid-page. layout.
5. [P2] Activity says "Session recorded / Session 6ef9cedc" after loading a replay, twice for two replays. clarify.

## Minor
- Greeting says "Good evening" from 00:00 to 04:59.
- "Automatic transmi..." and "Information electr..." truncate at 1280 pt.
- Bus trace axis "Last frame" sits past the lane end.
